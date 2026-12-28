import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'api_client.dart';

/// Lite media disk cache (Zenas 2026-12-28: every video black,
/// video avatar gone, data burning). Root cause: ExoPlayer has no
/// disk cache, so every MsLoopingVideo avatar/cover instance
/// re-downloaded the whole clip, in parallel, on every rebuild and
/// scroll - starving the post video until it timed out black.
/// Looping clips now download ONCE per device (deduplicated while
/// in flight, capped) and play from file forever after.
const int kLoopingVideoCacheCapBytes = 8 * 1024 * 1024;

bool loopingVideoCacheable(int? contentLength) =>
    contentLength == null || contentLength <= kLoopingVideoCacheCapBytes;

String mediaCacheKey(String url) {
  final clean = url.split('?').first;
  var h1 = 0x811c9dc5, h2 = 0x01000193;
  for (final u in clean.codeUnits) {
    h1 = ((h1 ^ u) * 0x01000193) & 0xffffffff;
    h2 = ((h2 + u) * 31) & 0xffffffff;
  }
  final ext = clean.split('.').last.toLowerCase();
  final safeExt = RegExp(r'^(mp4|webm|mov)$').hasMatch(ext) ? ext : 'mp4';
  return '${h1.toRadixString(16)}${h2.toRadixString(16)}.$safeExt';
}

class MsMediaCache {
  static final Map<String, Future<File?>> _inFlight = {};

  /// Cached file for [url], downloading once if needed. Returns
  /// null when too large or the download fails (caller streams).
  static Future<File?> loopingVideoFile(String url) {
    final key = mediaCacheKey(url);
    return _inFlight.putIfAbsent(key, () async {
      try {
        return await _fetch(url, key);
      } catch (_) {
        return null;
      } finally {
        // Keep the completed future briefly so a feed full of the
        // same avatar shares one result, then allow a later retry.
        Future.delayed(const Duration(minutes: 2),
            () => _inFlight.remove(key));
      }
    });
  }

  static Future<File?> _fetch(String url, String key) async {
    final dir = await getApplicationSupportDirectory();
    final cacheDir = Directory('${dir.path}/ms-media-cache');
    if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
    final file = File('${cacheDir.path}/$key');
    if (await file.exists() && await file.length() > 0) return file;
    final req = http.Request('GET', Uri.parse(url));
    final headers = ApiClient.instance.mediaHeadersFor(url);
    if (headers != null) req.headers.addAll(headers);
    final res = await req.send().timeout(const Duration(seconds: 60));
    if (res.statusCode != 200 ||
        !loopingVideoCacheable(res.contentLength)) {
      await res.stream.drain<void>().catchError((_) {});
      return null;
    }
    final tmp = File('${file.path}.part');
    final sink = tmp.openWrite();
    var total = 0;
    try {
      await for (final chunk in res.stream) {
        total += chunk.length;
        if (total > kLoopingVideoCacheCapBytes) {
          await sink.close();
          await tmp.delete().catchError((_) => tmp);
          return null;
        }
        sink.add(chunk);
      }
      await sink.close();
    } catch (_) {
      await sink.close().catchError((_) {});
      await tmp.delete().catchError((_) => tmp);
      rethrow;
    }
    if (total == 0) {
      await tmp.delete().catchError((_) => tmp);
      return null;
    }
    return tmp.rename(file.path);
  }

  static Future<void> evict(String url) async {
    try {
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}/ms-media-cache/${mediaCacheKey(url)}');
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
