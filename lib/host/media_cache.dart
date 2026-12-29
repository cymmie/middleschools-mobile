import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'api_client.dart';
import 'lite_data.dart';

/// Lite media disk cache: download each photo, sticker,
/// chat file, voice note and clip ONCE per device, then
/// serve it from file forever after (zero data on
/// re-scroll, re-open and app restart). Every surface
/// checks the disk before any download. ExoPlayer and
/// Image.network have no shared disk cache, so streaming
/// and network images re-downloaded the same media on
/// every scroll - the data burn and the starved black
/// videos.
///
/// Rules that keep it Lite:
/// - Deduplicated while in flight: a feed full of the same
///   avatar, or the same post promoted and organic, shares
///   one download. A finished/failed attempt leaves the
///   map at once so a later visible retry is never served
///   a stale failure.
/// - At most [kMediaDownloadConcurrency] downloads at a
///   time, so a wall of avatars cannot starve the one
///   audible video.
/// - Oversize is aborted, never drained: downloading a
///   too-large file in full just to throw it away, then
///   streaming it again, is double data.
/// - A stalled stream times out instead of hanging a
///   surface on its loading tint forever.
/// - Bytes are validated (content type + container magic
///   where the kind has one) before caching, so a 401
///   HTML page or a truncated file can never poison the
///   cache into a permanent black box.
/// - One bounded directory for every kind, LRU pruned to
///   [kMediaCacheTotalCapBytes], measured and cleared by
///   Storage and Data.
const int kLoopingVideoCacheCapBytes = 3 * 1024 * 1024;
const int kAudibleVideoCacheCapBytes = 16 * 1024 * 1024;
const int kPhotoCacheCapBytes = 10 * 1024 * 1024;
const int kStickerCacheCapBytes = 2 * 1024 * 1024;
const int kVoiceCacheCapBytes = 4 * 1024 * 1024;
const int kChatFileCacheCapBytes = 8 * 1024 * 1024;
const int kMediaCacheTotalCapBytes = 64 * 1024 * 1024;
const int kMediaDownloadConcurrency = 4;

/// What is being cached, which sets its size cap and how
/// its bytes are validated. Encrypted legacy chat media
/// caches the ciphertext exactly as downloaded; plaintext
/// is never written to the disk cache.
enum MsCacheKind { video, photo, sticker, voice, file, encrypted }

int msCacheCapBytes(MsCacheKind kind) => switch (kind) {
      MsCacheKind.video => kAudibleVideoCacheCapBytes,
      MsCacheKind.photo => kPhotoCacheCapBytes,
      MsCacheKind.sticker => kStickerCacheCapBytes,
      MsCacheKind.voice => kVoiceCacheCapBytes,
      MsCacheKind.file => kChatFileCacheCapBytes,
      MsCacheKind.encrypted => kChatFileCacheCapBytes,
    };

String _fallbackExt(MsCacheKind kind) => switch (kind) {
      MsCacheKind.video => 'mp4',
      MsCacheKind.photo => 'jpg',
      MsCacheKind.sticker => 'webp',
      MsCacheKind.voice => 'm4a',
      MsCacheKind.file => 'bin',
      MsCacheKind.encrypted => 'bin',
    };

bool videoCacheableSize(int? contentLength, int capBytes) =>
    contentLength == null || contentLength <= capBytes;

bool loopingVideoCacheable(int? contentLength) =>
    videoCacheableSize(contentLength, kLoopingVideoCacheCapBytes);

String mediaCacheKey(String url, {String fallbackExt = 'mp4'}) {
  final clean = url.split('?').first.split('#').first;
  // A poster/still/animated companion shares the video path
  // but is a different picture: it must never collide with
  // the clip's own disk entry (the collision deleted or
  // replaced one with the other and the preview vanished).
  final query = Uri.tryParse(url)?.queryParameters ?? const {};
  final variant = (query['v'] ?? query['msv'] ?? '').toLowerCase();
  final companion = const {
    'poster', 'still', 'anim', 'animated',
    'avatar', 'thumb', 'feed', 'full',
  }.contains(variant)
      ? '-$variant'
      : '';
  var h1 = 0x811c9dc5, h2 = 0x01000193;
  for (final u in clean.codeUnits) {
    h1 = ((h1 ^ u) * 0x01000193) & 0xffffffff;
    h2 = ((h2 + u) * 31) & 0xffffffff;
  }
  final ext = clean.split('.').last.toLowerCase();
  final safeExt = RegExp(
          r'^(mp4|webm|mov|jpg|jpeg|png|gif|webp|heic|heif|avif|bmp|m4a|mp3|ogg|wav|aac|pdf|txt|doc|docx|xls|xlsx|ppt|pptx|zip)$')
      .hasMatch(ext)
      ? ext
      : fallbackExt;
  final extOut = companion.isNotEmpty &&
          const {'mp4', 'webm', 'mov'}.contains(safeExt)
      ? 'jpg'
      : safeExt;
  return '${h1.toRadixString(16)}${h2.toRadixString(16)}'
      '-${clean.length}$companion.$extOut';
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

/// Photo/sticker sniff: JPEG, PNG, GIF, WebP and the
/// ISO-BMFF family (HEIC/HEIF/AVIF) only. An HTML error
/// page or JSON body is not a picture and must not cache.
bool looksLikeImageBytes(List<int> head) {
  bool starts(List<int> magic) =>
      head.length >= magic.length &&
      List.generate(magic.length, (i) => head[i] == magic[i])
          .every((e) => e);
  if (starts([0xff, 0xd8, 0xff])) return true; // JPEG
  if (starts([0x89, 0x50, 0x4e, 0x47])) return true; // PNG
  if (starts('GIF8'.codeUnits)) return true; // GIF
  if (head.length >= 12 &&
      starts('RIFF'.codeUnits) &&
      head[8] == 0x57 && // W
      head[9] == 0x45 && // E
      head[10] == 0x42 && // B
      head[11] == 0x50) {
    return true; // WebP
  }
  // HEIC/HEIF/AVIF carry an ftyp box like MP4.
  return looksLikeVideoBytes(head);
}

/// Voice sniff: M4A/MP4 ftyp, MP3 (ID3 or frame sync),
/// Ogg, WAV and raw AAC (ADTS) only.
bool looksLikeAudioBytes(List<int> head) {
  if (looksLikeVideoBytes(head)) return true; // m4a ftyp
  bool starts(List<int> magic) =>
      head.length >= magic.length &&
      List.generate(magic.length, (i) => head[i] == magic[i])
          .every((e) => e);
  if (starts('ID3'.codeUnits)) return true;
  if (starts('OggS'.codeUnits)) return true;
  if (starts('RIFF'.codeUnits)) return true; // WAV
  if (head.length >= 2 &&
      head[0] == 0xff &&
      (head[1] & 0xe0) == 0xe0) {
    return true; // MP3 / ADTS frame sync
  }
  return false;
}

bool msCacheBytesOk(MsCacheKind kind, List<int> head) =>
    switch (kind) {
      MsCacheKind.video => looksLikeVideoBytes(head),
      MsCacheKind.photo ||
      MsCacheKind.sticker =>
        looksLikeImageBytes(head),
      MsCacheKind.voice => looksLikeAudioBytes(head),
      // A chat file can be any type and encrypted legacy
      // media is ciphertext: any non-empty body that the
      // server returned with 200 is the real object.
      MsCacheKind.file || MsCacheKind.encrypted => head.isNotEmpty,
    };

bool msCacheContentTypeOk(MsCacheKind kind, String? contentType) {
  if (contentType == null || contentType.isEmpty) return true;
  final type = contentType.split(';').first.trim().toLowerCase();
  if (type == 'application/octet-stream') return true;
  return switch (kind) {
    MsCacheKind.video => type.startsWith('video/'),
    MsCacheKind.photo ||
    MsCacheKind.sticker =>
      type.startsWith('image/'),
    // Some servers label .m4a as video/mp4.
    MsCacheKind.voice =>
      type.startsWith('audio/') || type == 'video/mp4',
    MsCacheKind.file || MsCacheKind.encrypted => true,
  };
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

  /// Cached file for [url], downloading once if needed.
  /// The disk is always checked before any download.
  /// Returns null when too large or the download fails
  /// (the caller then streams or shows its fallback).
  /// [downloadUrl] may carry a rendition query (the
  /// compressed 360p class under Data Saver); the cache
  /// key always comes from the canonical [url], so the
  /// saved clip is the same entry at every surface.
  static Future<File?> fileFor(String url,
      {MsCacheKind kind = MsCacheKind.file,
      int? capBytes,
      bool cachedOnly = false,
      String? downloadUrl}) {
    final key = mediaCacheKey(url, fallbackExt: _fallbackExt(kind));
    final cap = capBytes ?? msCacheCapBytes(kind);
    if (cachedOnly) {
      // A check-only lookup must not register in the
      // in-flight map: a surface asking to download the
      // same media a moment later would join the lookup,
      // get null, and stream instead of downloading once
      // into the cache.
      return _fetch(downloadUrl ?? url, key, cap, kind,
              cachedOnly: true)
          .catchError((_) => null);
    }
    final existing = _inFlight[key];
    if (existing != null) return existing;
    final future = () async {
      try {
        return await _fetch(downloadUrl ?? url, key, cap, kind);
      } catch (_) {
        return null;
      } finally {
        _inFlight.remove(key);
      }
    }();
    _inFlight[key] = future;
    return future;
  }

  /// Check-before-download lookup: the cached file for
  /// [url] when it is already on disk, else null. Never
  /// touches the network.
  static Future<File?> cachedFile(String url,
          {MsCacheKind kind = MsCacheKind.file}) =>
      fileFor(url, kind: kind, cachedOnly: true);

  static Future<File?> videoFile(String url,
          {int capBytes = kAudibleVideoCacheCapBytes,
          bool cachedOnly = false,
          String? downloadUrl}) =>
      fileFor(url,
          kind: MsCacheKind.video,
          capBytes: capBytes,
          cachedOnly: cachedOnly,
          downloadUrl: downloadUrl);

  /// Looping avatar/banner/advert clip: the compressed
  /// 360p-class rendition is what gets saved (shrink way
  /// down), under the canonical cache key.
  static Future<File?> loopingVideoFile(String url) => videoFile(url,
      capBytes: kLoopingVideoCacheCapBytes,
      downloadUrl: msVideoVariantUrl(url, dataSaver: true));

  static Future<File?> photoFile(String url) =>
      fileFor(url, kind: MsCacheKind.photo);

  static Future<File?> stickerFile(String url) =>
      fileFor(url, kind: MsCacheKind.sticker);

  static Future<File?> voiceFile(String url) =>
      fileFor(url, kind: MsCacheKind.voice);

  static Future<File?> chatFile(String url) =>
      fileFor(url, kind: MsCacheKind.file);

  /// Legacy encrypted chat media: ciphertext cached once,
  /// decrypted from the archived keys on every open.
  static Future<File?> encryptedFile(String url) =>
      fileFor(url, kind: MsCacheKind.encrypted);

  static Future<Directory> _cacheDir() async {
    final dir = await getApplicationSupportDirectory();
    final cacheDir = Directory('${dir.path}/ms-media-cache');
    if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
    return cacheDir;
  }

  static Future<bool> _fileBytesOk(
      File file, MsCacheKind kind) async {
    try {
      final raf = await file.open();
      try {
        final head = await raf.read(16);
        return msCacheBytesOk(kind, head);
      } finally {
        await raf.close();
      }
    } catch (_) {
      return false;
    }
  }

  static Future<File?> _fetch(
      String url, String key, int capBytes, MsCacheKind kind,
      {bool cachedOnly = false}) async {
    final cacheDir = await _cacheDir();
    final file = File('${cacheDir.path}/$key');
    // Check the disk before any download, every time.
    if (await file.exists() && await file.length() > 0) {
      if (await _fileBytesOk(file, kind)) {
        // Touch for LRU pruning.
        try {
          await file.setLastModified(DateTime.now());
        } catch (_) {}
        return file;
      }
      await file.delete().catchError((_) => file);
    }
    // Check-only: an already-cached file was returned
    // above at zero data; anything else is the caller's
    // decision (poster plus tap under Data Saver, Range
    // stream with Data Saver OFF).
    if (cachedOnly) return null;
    await _acquireDownloadSlot();
    try {
      final req = http.Request('GET', Uri.parse(url));
      final headers = ApiClient.instance.mediaHeadersFor(url);
      if (headers != null) req.headers.addAll(headers);
      final res = await ApiClient.instance.sharedClient.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200 ||
          !msCacheContentTypeOk(kind, res.headers['content-type']) ||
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
      if (total == 0 || !msCacheBytesOk(kind, head)) {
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
      for (final ext in const ['mp4', 'jpg', 'webp', 'm4a', 'bin']) {
        final f = File(
            '${dir.path}/ms-media-cache/${mediaCacheKey(url, fallbackExt: ext)}');
        if (await f.exists()) await f.delete();
      }
    } catch (_) {}
  }
}
