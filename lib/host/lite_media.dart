import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_compress/video_compress.dart';

import 'api_client.dart';
import 'lite_data.dart';
import 'media_cache.dart';

/// Lite upload + companions (corrections 1, 10, 11).
///
/// Every video upload encodes the exact 200kbps rendition on
/// the phone (168kbps video + 32kbps mono audio, native
/// middleschools/lite_media channel) and sends it as the
/// low200 companion in the SAME multipart request as the
/// main file and its poster, with meta_duration and the
/// measured low200_bitrate. The backend only stores it as
/// low200 when the rate proves out (240kbps ceiling for
/// container overhead); a rendition that measures over the
/// ceiling is sent honestly as legacy low, never relabelled.
/// Animated GIF/WebP uploads send a still companion (first
/// frame, at most 540px JPEG) so Data Saver students see a
/// still picture instead of downloading the animation.
///
/// Backfill: old own/official media whose /api/media/meta
/// says needsBackfill gets its companions generated on this
/// device, but only from a file already on the phone (the
/// disk cache or an explicit owner pick). A huge original is
/// never downloaded on mobile data just to backfill it; with
/// no local file the item is simply left for a later visit
/// when the media is already cached, or for the PWA owner
/// flow. Honest limit: the Worker cannot transcode old
/// arbitrary video, so legacy media stays original-only
/// until an owner device backfills it.
class LiteUpload {
  final String key;
  final String? posterKey;
  final String url;
  final String mime;
  final int sizeBytes;
  const LiteUpload(this.key, this.posterKey,
      {this.url = '', this.mime = '', this.sizeBytes = 0});
}

/// Largest video this app uploads: post/chat caps are about
/// 6MB and avatar/cover about 5MB server-side.
const int kLiteVideoUploadCapBytes = 6 * 1024 * 1024;

/// The 200kbps contract: 168kbps video + 32kbps audio.
const int kLow200VideoBitsPerSecond = 168000;
const int kLow200AudioBitsPerSecond = 32000;
const int kLow200TotalBitsPerSecond =
    kLow200VideoBitsPerSecond + kLow200AudioBitsPerSecond;

/// Backend proof ceiling: container overhead may push a true
/// 200kbps encode a little over, never to legacy rates.
const int kLow200ProofCeilingBitsPerSecond = 240000;

/// Measured total bitrate of a finished file. Zero when the
/// duration is unknown, so an unknown rate is never claimed.
int measuredBitrate(int bytes, double durationSeconds) {
  if (bytes <= 0 || durationSeconds <= 0) return 0;
  return (bytes * 8 / durationSeconds).round();
}

/// True only when a rendition proves it is the 200kbps one.
bool provesLow200(int bytes, double durationSeconds) {
  final rate = measuredBitrate(bytes, durationSeconds);
  return rate > 0 && rate <= kLow200ProofCeilingBitsPerSecond;
}

/// Companion field for a measured rendition: low200 only
/// when proven, otherwise the honest legacy low.
String lowCompanionField(int bytes, double durationSeconds) =>
    provesLow200(bytes, durationSeconds) ? 'low200' : 'low';

bool isAnimatedImageMime(String mime) =>
    mime == 'image/gif' || mime == 'image/webp';

const _liteChannel = MethodChannel('middleschools/lite_media');

class _Encoded {
  final String path;
  final double durationSeconds;
  final int width;
  final int height;
  const _Encoded(this.path, this.durationSeconds, this.width, this.height);
}

/// Encode the low200 rendition. Native exact-bitrate encode
/// first; the video_compress plugin (360p class, 24fps, no
/// bitrate control) is only a fallback, and its output is
/// measured before anyone calls it low200. When the caller
/// already ran VideoCompress for the main file it passes
/// [allowPluginFallback] false, so a native failure never
/// re-runs the exact same plugin encode a second time
/// (problem 6); the caller reuses and measures the output
/// it already has instead.
Future<_Encoded?> _encodeLow200(String path,
    {bool allowPluginFallback = true}) async {
  try {
    final r = await _liteChannel
        .invokeMapMethod<String, dynamic>('encodeLow200', {'path': path});
    final out = '${r?['path'] ?? ''}';
    if (out.isNotEmpty && await File(out).exists()) {
      return _Encoded(
        out,
        ((r?['durationMs'] as num?)?.toDouble() ?? 0) / 1000,
        (r?['width'] as num?)?.toInt() ?? 0,
        (r?['height'] as num?)?.toInt() ?? 0,
      );
    }
  } catch (_) {}
  if (!allowPluginFallback) return null;
  try {
    final info = await VideoCompress.compressVideo(path,
        quality: VideoQuality.LowQuality,
        frameRate: 24,
        deleteOrigin: false,
        includeAudio: true);
    final out = info?.path;
    if (out != null && out.isNotEmpty) {
      return _Encoded(out, (info?.duration ?? 0) / 1000,
          info?.width ?? 0, info?.height ?? 0);
    }
  } catch (_) {}
  return null;
}

/// Still first frame for an animated picture, native JPEG.
/// Null when the platform cannot decode it; the upload then
/// simply has no still companion yet.
Future<({String path, int width, int height})?> _stillFrame(
    String path) async {
  try {
    final r = await _liteChannel
        .invokeMapMethod<String, dynamic>('stillFrame', {'path': path});
    final out = '${r?['path'] ?? ''}';
    if (out.isEmpty || !await File(out).exists()) return null;
    return (
      path: out,
      width: (r?['width'] as num?)?.toInt() ?? 0,
      height: (r?['height'] as num?)?.toInt() ?? 0,
    );
  } catch (_) {
    return null;
  }
}

Future<LiteUpload> uploadLiteMedia(String path, String kind, String mime,
    {bool poster = true, int? maxBytes}) async {
  // Every temporary file created here (poster, compressed
  // main, low200, still) is deleted in the finally below,
  // success or failure; the student's picked original at
  // [path] is never touched (problem 6).
  final tempPaths = <String>{};
  try {
    return await _uploadLiteMedia(path, kind, mime,
        poster: poster, maxBytes: maxBytes, tempPaths: tempPaths);
  } finally {
    for (final temp in tempPaths) {
      if (temp == path) continue;
      try {
        final f = File(temp);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }
}

Future<LiteUpload> _uploadLiteMedia(String path, String kind, String mime,
    {required bool poster,
    required int? maxBytes,
    required Set<String> tempPaths}) async {
  var uploadPath = path;
  var uploadMime = mime;
  String? posterPath;
  final fields = <String, String>{};
  final companions =
      <({String field, String path, String mime})>[];

  if (mime.startsWith('video')) {
    // Source metadata for meta_* and the bitrate proof.
    double duration = 0;
    try {
      final info = await VideoCompress.getMediaInfo(path);
      duration = (info.duration ?? 0) / 1000;
      if ((info.width ?? 0) > 0) fields['meta_width'] = '${info.width}';
      if ((info.height ?? 0) > 0) {
        fields['meta_height'] = '${info.height}';
      }
    } catch (_) {}
    if (poster) {
      try {
        final thumb = await VideoCompress.getFileThumbnail(path,
            quality: 45, position: 500);
        posterPath = thumb.path;
        tempPaths.add(thumb.path);
      } catch (_) {}
    }
    var pluginEncoded = false;
    _Encoded? compressedMain;
    // Main file: LowQuality 24fps MP4 as before, so the
    // upload itself stays Lite. MP4 (H.264) plays on every
    // student phone; MOV/HEVC and WebM/VP9 originals error
    // out black on many Android decoders, so the compressed
    // MP4 is preferred for those even when not smaller.
    try {
      final info = await VideoCompress.compressVideo(path,
          quality: VideoQuality.LowQuality,
          frameRate: 24,
          deleteOrigin: false,
          includeAudio: true);
      pluginEncoded = true;
      final out = info?.path;
      if (out != null && out.isNotEmpty) {
        tempPaths.add(out);
        compressedMain = _Encoded(out, (info?.duration ?? 0) / 1000,
            info?.width ?? 0, info?.height ?? 0);
        if (duration <= 0) duration = (info?.duration ?? 0) / 1000;
        final original = await File(path).length();
        final compressed = await File(out).length();
        final originalMayNotDecode =
            mime == 'video/quicktime' || mime == 'video/webm';
        if (compressed > 0 &&
            (compressed < original || originalMayNotDecode)) {
          uploadPath = out;
          uploadMime = 'video/mp4';
        }
      }
    } catch (_) {}
    final uploadBytes = await File(uploadPath).length();
    // Caller cap (chat: 5.9MB) is enforced here, after
    // compression and BEFORE any upload bytes move
    // (problem 4), never after a successful upload.
    final cap = maxBytes ?? kLiteVideoUploadCapBytes;
    if (uploadBytes > cap) {
      throw Exception(maxBytes != null
          ? 'That video is too big to send in chat (about 6MB max). '
              'Try a shorter video.'
          : 'That video is too big to upload (about 6MB max after '
              'compression). Try a shorter video.');
    }
    if (duration > 0) {
      fields['meta_duration'] = duration.toStringAsFixed(3);
    }
    // The low200 companion, encoded from the picked original
    // (not from the already-shrunk main file, so it is a
    // clean 168+32 encode). Sent only when smaller than the
    // main file, which is the backend rule; when the main
    // file already measures at the 200kbps rate there is
    // nothing smaller to add.
    var low = await _encodeLow200(path,
        allowPluginFallback: !pluginEncoded);
    if (low != null) tempPaths.add(low.path);
    if (low == null && compressedMain != null) {
      // Native encode failed and VideoCompress already ran
      // for the main file: reuse and measure that output
      // instead of encoding the same video twice. It is
      // only sent as a companion when it is genuinely
      // smaller than the main file (backend rule below);
      // when the main file itself already measures at the
      // 200kbps rate, no companion is needed at all.
      low = compressedMain;
    }
    if (low != null) {
      final lowBytes = await File(low.path).length();
      final lowDuration =
          low.durationSeconds > 0 ? low.durationSeconds : duration;
      if (lowBytes > 0 && lowBytes < uploadBytes) {
        final field = lowCompanionField(lowBytes, lowDuration);
        companions.add(
            (field: field, path: low.path, mime: 'video/mp4'));
        final rate = measuredBitrate(lowBytes, lowDuration);
        if (rate > 0) fields['${field}_bitrate'] = '$rate';
        if (low.width > 0) fields['${field}_width'] = '${low.width}';
        if (low.height > 0) {
          fields['${field}_height'] = '${low.height}';
        }
        if (duration <= 0 && lowDuration > 0) {
          fields['meta_duration'] = lowDuration.toStringAsFixed(3);
        }
      }
    }
    if (posterPath != null) {
      companions.add(
          (field: 'poster', path: posterPath, mime: 'image/jpeg'));
    }
  }

  if (isAnimatedImageMime(mime)) {
    // Animated profile/banner/post: animation preserved as
    // the main file, still companion for Data Saver.
    final still = await _stillFrame(path);
    if (still != null) {
      tempPaths.add(still.path);
      companions.add(
          (field: 'still', path: still.path, mime: 'image/jpeg'));
      if (still.width > 0) fields['still_width'] = '${still.width}';
      if (still.height > 0) fields['still_height'] = '${still.height}';
      fields['animated'] = '1';
    }
  }

  if (mime.startsWith('image') &&
      mime != 'image/gif' &&
      mime != 'image/webp' &&
      await File(uploadPath).length() > kLiteVideoUploadCapBytes) {
    // Static pictures are picker-compressed on every surface;
    // anything still this large is refused on the phone
    // instead of burning upload data the server would reject.
    // Animated GIF/WebP keep their own 5MB Premium cap.
    throw Exception(
        'That picture is too big to upload (about 6MB max). '
        'Choose a smaller picture.');
  }

  if (!mime.startsWith('video') && maxBytes != null &&
      await File(uploadPath).length() > maxBytes) {
    throw Exception(
        'That file is too big to send in chat (about 6MB max).');
  }

  final up = await ApiClient.instance.uploadMedia(
      uploadPath, kind, uploadMime,
      fields: fields, companions: companions);
  final key = '${up['key'] ?? ''}';
  var url = '${up['url'] ?? ''}';
  if (url.isEmpty && key.isNotEmpty) url = '/media/$key';
  var posterKey = '${up['posterKey'] ?? ''}';
  if (posterKey.isEmpty || posterKey == 'null') posterKey = '';
  if (posterKey.isEmpty && posterPath != null && poster) {
    // Companion poster was rejected or an older backend did
    // not store it: keep the old separate poster upload so
    // the post never loses its poster.
    try {
      final posterUp = await ApiClient.instance
          .uploadMedia(posterPath, 'poster', 'image/jpeg');
      posterKey = '${posterUp['key']}';
    } catch (_) {}
  }
  return LiteUpload(key, posterKey.isEmpty ? null : posterKey,
      url: url,
      mime: uploadMime,
      sizeBytes: await File(uploadPath).length());
}

/// Media key out of a /media/<key> URL, or '' when the URL is
/// not one of ours. Query (variant wishes) is dropped.
String liteMediaKeyFromUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return '';
  final path = uri.path;
  if (!path.startsWith('/media/')) return '';
  final key = path.substring('/media/'.length);
  if (key.isEmpty || key.contains('..') || key.contains('.lite-')) {
    return '';
  }
  return Uri.decodeComponent(key);
}

/// True when this student may backfill [key]: their own
/// uploads, or official media when they are an app admin
/// account (the backend enforces the same rule).
bool canBackfillKey(String key) {
  if (!key.startsWith('uploads/')) return false;
  final myId = ApiClient.instance.myId;
  if (myId.isNotEmpty && key.startsWith('uploads/$myId/')) return true;
  // Same admin/official truth as Premium (all six official
  // names plus role flags), never a second shorter list
  // that drifts from it (problem 8).
  return msIsAdminOrOfficial(ApiClient.instance.user);
}

/// Which companions a meta answer says are still missing.
List<String> liteMissingCompanions(Map<String, dynamic>? meta) {
  if (meta == null || meta['needsBackfill'] != true) return const [];
  final missing = meta['missing'];
  if (missing is! List) return const [];
  return [for (final m in missing) '$m'];
}

/// Opportunistic owner backfill. One key at a time, each key
/// tried at most once per session and remembered once done,
/// and only ever from a file already on this phone.
class MsLiteBackfill {
  static final Set<String> _tried = {};
  static bool _running = false;
  static const _donePrefsKey = 'ms_lite_backfill_done';

  /// Fire-and-forget check for one own/official media URL as
  /// a surface renders it. No local cached file means no
  /// network at all: the original is never downloaded just
  /// to backfill it.
  static void maybeBackfillUrl(String url) {
    final key = liteMediaKeyFromUrl(url);
    if (key.isEmpty || !canBackfillKey(key)) return;
    if (_tried.contains(key) || _running) return;
    _tried.add(key);
    unawaited(_run(key, null));
  }

  /// Explicit owner flow: the student picked (or just
  /// uploaded) this exact file, so generating companions
  /// from it costs no download.
  static Future<bool> backfillFromLocalFile(
      String key, String localPath) async {
    if (!canBackfillKey(key)) return false;
    if (_running) return false;
    _tried.add(key);
    return _run(key, localPath);
  }

  static Future<bool> _run(String key, String? localPath) async {
    if (_running) return false;
    _running = true;
    final tempPaths = <String>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      final done = prefs.getStringList(_donePrefsKey) ?? const [];
      if (done.contains(key)) return true;

      var filePath = localPath;
      if (filePath == null) {
        // Already-on-device only. Nothing cached, no
        // download. MsCachedImage caches photos under the
        // server variant keys (?v=full/feed/thumb/avatar,
        // ?v=anim for animated), not only the bare
        // canonical URL, so every matching cached key is
        // checked, largest first (problem 8).
        final url = ApiClient.instance.mediaUrl('/media/$key');
        final isVideo = RegExp(r'\.(mp4|webm|mov)$',
                caseSensitive: false)
            .hasMatch(key);
        final canonical = msCanonicalPhotoUrl(url);
        final candidates = <String>[
          canonical,
          if (!isVideo)
            for (final variant in const [
              'full', 'anim', 'feed', 'thumb', 'avatar',
            ])
              Uri.parse(canonical).replace(queryParameters: {
                ...Uri.parse(canonical).queryParameters,
                'v': variant,
              }).toString(),
        ];
        File? cached;
        for (final candidate in candidates) {
          cached = await MsMediaCache.cachedFile(candidate,
              kind: isVideo ? MsCacheKind.video : MsCacheKind.photo);
          if (cached != null) break;
        }
        if (cached == null) return false;
        filePath = cached.path;
      }
      if (!await File(filePath).exists()) return false;

      final meta = await ApiClient.instance.mediaMeta(key);
      final missing = liteMissingCompanions(meta);
      if (missing.isEmpty) {
        await _rememberDone(prefs, key);
        return true;
      }

      final fields = <String, String>{};
      final companions =
          <({String field, String path, String mime})>[];
      final localBytes = await File(filePath).length();
      fields['meta_bytes'] = '$localBytes';
      final isVideo =
          RegExp(r'\.(mp4|webm|mov)$', caseSensitive: false)
              .hasMatch(key);
      if (isVideo) {
        double duration = 0;
        try {
          final info = await VideoCompress.getMediaInfo(filePath);
          duration = (info.duration ?? 0) / 1000;
          if ((info.width ?? 0) > 0) {
            fields['meta_width'] = '${info.width}';
          }
          if ((info.height ?? 0) > 0) {
            fields['meta_height'] = '${info.height}';
          }
        } catch (_) {}
        if (duration > 0) {
          fields['meta_duration'] = duration.toStringAsFixed(3);
        }
        if (missing.contains('poster')) {
          try {
            final thumb = await VideoCompress.getFileThumbnail(
                filePath,
                quality: 45,
                position: 500);
            tempPaths.add(thumb.path);
            companions.add((field: 'poster',
                path: thumb.path, mime: 'image/jpeg'));
          } catch (_) {}
        }
        if (missing.contains('low200')) {
          final low = await _encodeLow200(filePath);
          if (low != null) tempPaths.add(low.path);
          if (low != null) {
            final lowBytes = await File(low.path).length();
            final lowDuration =
                low.durationSeconds > 0 ? low.durationSeconds : duration;
            // Backend rule: a companion must be smaller than
            // the original. meta_bytes above is the local
            // file size, which for a cached rendition can be
            // smaller than the stored original; declaring it
            // keeps the check honest on this device.
            if (lowBytes > 0 && lowBytes < localBytes) {
              final field = lowCompanionField(lowBytes, lowDuration);
              companions.add(
                  (field: field, path: low.path, mime: 'video/mp4'));
              final rate = measuredBitrate(lowBytes, lowDuration);
              if (rate > 0) fields['${field}_bitrate'] = '$rate';
              if (low.width > 0) {
                fields['${field}_width'] = '${low.width}';
              }
              if (low.height > 0) {
                fields['${field}_height'] = '${low.height}';
              }
            }
          }
        }
      } else if (missing.contains('still')) {
        final still = await _stillFrame(filePath);
        if (still != null) {
          tempPaths.add(still.path);
          companions.add(
              (field: 'still', path: still.path, mime: 'image/jpeg'));
          if (still.width > 0) {
            fields['still_width'] = '${still.width}';
          }
          if (still.height > 0) {
            fields['still_height'] = '${still.height}';
          }
          fields['animated'] = '1';
        }
      }
      // Static-image variant_* backfill needs an image
      // resizer the phone does not ship yet; those keys stay
      // honestly needsBackfill and keep serving the original
      // (decode-capped on device). Nothing fake is sent.
      if (companions.isEmpty) return false;
      await ApiClient.instance.uploadLiteCompanions(key,
          fields: fields, companions: companions);
      await _rememberDone(prefs, key);
      return true;
    } catch (_) {
      return false;
    } finally {
      // Generated companions are temporary (problem 6);
      // the cached source file is never in this set.
      for (final temp in tempPaths) {
        try {
          final f = File(temp);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      _running = false;
    }
  }

  static Future<void> _rememberDone(
      SharedPreferences prefs, String key) async {
    final done = <String>[...(prefs.getStringList(_donePrefsKey) ?? const [])];
    if (!done.contains(key)) done.add(key);
    await prefs.setStringList(
        _donePrefsKey, done.length > 200 ? done.sublist(done.length - 200) : done);
  }

  /// Test seam.
  static void debugReset() {
    _tried.clear();
    _running = false;
  }
}
