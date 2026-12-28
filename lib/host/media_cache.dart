import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'api_client.dart';
import 'lite_data.dart';

/// Lite media disk cache: download each clip ONCE per device,
/// then play it from file forever after (zero data on re-scroll,
/// re-open and app restart). ExoPlayer has no disk cache, so
/// streaming re-downloaded every avatar/post video on every
/// scroll - the data burn and the starved black videos.
///
/// Rules that keep it Lite:
/// - Deduplicated while in flight: a feed full of the same
///   avatar, or the same post promoted and organic, shares one
///   download. A finished/failed attempt leaves the map at once
///   so a later visible retry is never served a stale failure.
/// - At most [kMediaDownloadConcurrency] downloads at a time, so
///   avatars cannot starve the one audible video.
/// - Oversize is aborted, never drained: the old code downloaded
///   a too-large clip in full just to throw it away, then the
///   player streamed it again (double data).
/// - A stalled stream times out instead of hanging the avatar
///   on its loading tint forever.
/// - Bytes are validated (content type + container magic) before
///   caching, so a 401 HTML page or a truncated file can never
///   poison the cache into a permanent black box.
const int kLoopingVideoCacheCapBytes = 3 * 1024 * 1024;
const int kAudibleVideoCacheCapBytes = 16 * 1024 * 1024;
const int kMediaCacheTotalCapBytes = 64 * 1024 * 1024;
const int kMediaDownloadConcurrency = 2;

bool videoCacheableSize(int? contentLength, int capBytes) =>
    contentLength == null || contentLength <= capBytes;

bool loopingVideoCacheable(int? contentLength) =>
    videoCacheableSize(contentLength, kLoopingVideoCacheCapBytes);

String mediaCacheKey(String url) {
  final clean = url.split('?').first.split('#').first;
  var h1 = 0x811c9dc5, h2 = 0x01000193;
  for (final u in clean.codeUnits) {
    h1 = ((h1 ^ u) * 0x01000193) & 0xffffffff;
    h2 = ((h2 + u) * 31) & 0xffffffff;
  }
  final ext = clean.split('.').last.toLowerCase();
  final safeExt = RegExp(r'^(mp4|webm|mov)$').hasMatch(ext) ? ext : 'mp4';
  return '${h1.toRadixString(16)}${h2.toRadixString(16)}'
      '-${clean.length}.$safeExt';
}

/// Container sniff: MP4/MOV carry an ftyp box at bytes 4-8,
/// WebM starts with the EBML magic. Anything else (HTML error
/// page, JSON, empty) is not a video and must not be cached.
bool looksLikeVideoBytes(List<int> head) {
  if (head.length >= 8 &&
      head[4] == 0x66 && // f
      head[5] == 0x74 && // t
      head[6] == 0x79 && // y
      head[7] == 0x70) {
    // p
    return true;
  }
  if (head.length >= 4 &&
      head[0] == 0x1a &&
      head[1] == 0x45 &&
      head[2] == 0xdf &&
      head[3] == 0xa3) {
    return true;
  }
  return false;
}

bool videoContentTypeOk(String? contentType) {
  if (contentType == null || contentType.isEmpty) return true;
  final type = contentType.split(';').first.trim().toLowerCase();
  return type.startsWith('video/') ||
      type == 'application/octet-stream';
}

class MsMediaCache {
  static final Map<String, Future<File?>> _inFlight = {};
  static int _activeDownloads = 0;
  static final List<Completer<void>> _downloadQueue = [];

  static Future<void> _acquireDownloadSlot() async {
    if (_activeDownloads < kMediaDownloadConcurrency) {
      _activeDownloads++;
      return;
    }
    final waiter = Completer<void>();
    _downloadQueue.add(waiter);
    await waiter.future;
    _activeDownloads++;
  }

  static void _releaseDownloadSlot() {
    _activeDownloads--;
    if (_downloadQueue.isNotEmpty &&
        _activeDownloads < kMediaDownloadConcurrency) {
      _downloadQueue.removeAt(0).complete();
    }
  }

  /// Cached file for [url], downloading once if needed. Returns
  /// null when too large or the download fails (caller streams
  /// with Range instead, still autoplay, still unmuted).
  static Future<File?> videoFile(String url,
      {int capBytes = kAudibleVideoCacheCapBytes,
      bool cachedOnly = false}) {
    final key = mediaCacheKey(url);
    if (cachedOnly) {
      // Stream-first audible surfaces only ask "already on
      // disk?". That lookup must not register in the in-flight
      // map: a looping avatar asking for the same clip a moment
      // later would join the lookup, get null, and stream
      // instead of downloading once into the cache.
      return _fetch(url, key, capBytes, cachedOnly: true)
          .catchError((_) => null);
    }
    final existing = _inFlight[key];
    if (existing != null) return existing;
    final future = () async {
      try {
        return await _fetch(url, key, capBytes, cachedOnly: cachedOnly);
      } catch (_) {
        return null;
      } finally {
        _inFlight.remove(key);
      }
    }();
    _inFlight[key] = future;
    return future;
  }

  static Future<File?> loopingVideoFile(String url) =>
      videoFile(url, capBytes: kLoopingVideoCacheCapBytes);

  static Future<Directory> _cacheDir() async {
    final dir = await getApplicationSupportDirectory();
    final cacheDir = Directory('${dir.path}/ms-media-cache');
    if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
    return cacheDir;
  }

  static Future<bool> _fileLooksLikeVideo(File file) async {
    try {
      final raf = await file.open();
      try {
        final head = await raf.read(16);
        return looksLikeVideoBytes(head);
      } finally {
        await raf.close();
      }
    } catch (_) {
      return false;
    }
  }

  static Future<File?> _fetch(String url, String key, int capBytes,
      {bool cachedOnly = false}) async {
    final cacheDir = await _cacheDir();
    final file = File('${cacheDir.path}/$key');
    if (await file.exists() && await file.length() > 0) {
      if (await _fileLooksLikeVideo(file)) {
        // Touch for LRU pruning.
        try {
          await file.setLastModified(DateTime.now());
        } catch (_) {}
        return file;
      }
      await file.delete().catchError((_) => file);
    }
    // Data Saver (explicit student choice): never download a
    // whole audible clip up front. An already-cached clip still
    // plays for zero data; otherwise the caller Range-streams,
    // so scrolling past early only spent the buffered part.
    // Autoplay itself is never gated.
    if (cachedOnly) return null;
    await _acquireDownloadSlot();
    try {
      final req = http.Request('GET', Uri.parse(url));
      final headers = ApiClient.instance.mediaHeadersFor(url);
      if (headers != null) req.headers.addAll(headers);
      final res = await req.send().timeout(const Duration(seconds: 30));
      if (res.statusCode != 200 ||
          !videoContentTypeOk(res.headers['content-type']) ||
          !videoCacheableSize(res.contentLength, capBytes)) {
        // Abort without draining: never download a clip just to
        // discard it. Cancelling the subscription closes the
        // connection; the caller streams with Range instead.
        final sub = res.stream.listen((_) {}, onError: (_) {});
        await sub.cancel().catchError((_) {});
        return null;
      }
      final tmp = File('${file.path}.part');
      final sink = tmp.openWrite();
      var total = 0;
      final head = <int>[];
      try {
        await for (final chunk
            in res.stream.timeout(const Duration(seconds: 25))) {
          total += chunk.length;
          if (total > capBytes) {
            // Break cancels the subscription (abort), it does
            // not drain the rest of the clip.
            await sink.close();
            await tmp.delete().catchError((_) => tmp);
            return null;
          }
          if (head.length < 16) {
            head.addAll(chunk.take(16 - head.length));
          }
          sink.add(chunk);
        }
        await sink.close();
      } catch (_) {
        await sink.close().catchError((_) {});
        await tmp.delete().catchError((_) => tmp);
        rethrow;
      }
      if (total == 0 || !looksLikeVideoBytes(head)) {
        await tmp.delete().catchError((_) => tmp);
        return null;
      }
      MsDataMeter.instance.record('media', down: total);
      final saved = await tmp.rename(file.path);
      unawaited(_prune(cacheDir, keep: saved.path));
      return saved;
    } finally {
      _releaseDownloadSlot();
    }
  }

  /// Keep the whole cache Lite: oldest clips go first once the
  /// total passes the cap. The just-saved clip is never pruned.
  static Future<void> _prune(Directory cacheDir,
      {required String keep}) async {
    try {
      final files = <File>[];
      var total = 0;
      await for (final e in cacheDir.list()) {
        if (e is File && e.path.endsWith('.part')) {
          // Stale partial from a killed download: never keep it.
          final s = await e.stat();
          if (DateTime.now().difference(s.modified).inHours >= 1) {
            await e.delete().catchError((_) => e);
          }
        } else if (e is File) {
          files.add(e);
          total += await e.length();
        }
      }
      if (total <= kMediaCacheTotalCapBytes) return;
      final stats = <(File, DateTime, int)>[];
      for (final f in files) {
        final s = await f.stat();
        stats.add((f, s.modified, s.size));
      }
      stats.sort((a, b) => a.$2.compareTo(b.$2));
      for (final (f, _, size) in stats) {
        if (total <= kMediaCacheTotalCapBytes) break;
        if (f.path == keep) continue;
        await f.delete().catchError((_) => f);
        total -= size;
      }
    } catch (_) {}
  }

  /// Real bytes in the bounded media cache, for Storage and
  /// Data. This is the directory downloads actually land in.
  static Future<int> totalBytes() async {
    var total = 0;
    try {
      final dir = await _cacheDir();
      await for (final e in dir.list()) {
        if (e is File) total += await e.length();
      }
    } catch (_) {}
    return total;
  }

  static Future<void> clearAll() async {
    try {
      final dir = await _cacheDir();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  static Future<void> evict(String url) async {
    try {
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}/ms-media-cache/${mediaCacheKey(url)}');
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
