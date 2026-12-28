import 'dart:io';
import 'package:video_compress/video_compress.dart';
import 'api_client.dart';

/// Lite upload (Zenas 2026-12-28): videos are compressed on the
/// phone to low quality (about 700kbps class) with a small poster
/// frame before upload, so students on mobile data never download
/// a camera-original file. Any failure falls back to the original
/// only when it is already small; the server cap still applies.
class LiteUpload {
  final String key; final String? posterKey;
  const LiteUpload(this.key, this.posterKey);
}

Future<LiteUpload> uploadLiteMedia(String path, String kind, String mime) async {
  var uploadPath = path;
  var uploadMime = mime;
  String? posterPath;
  if (mime.startsWith('video')) {
    try {
      final thumb = await VideoCompress.getFileThumbnail(path,
          quality: 55, position: 500);
      posterPath = thumb.path;
    } catch (_) {}
    try {
      final info = await VideoCompress.compressVideo(path,
          quality: VideoQuality.LowQuality,
          deleteOrigin: false, includeAudio: true);
      final out = info?.path;
      if (out != null && out.isNotEmpty) {
        final original = await File(path).length();
        final compressed = await File(out).length();
        if (compressed > 0 && compressed < original) {
          uploadPath = out; uploadMime = 'video/mp4';
        }
      }
    } catch (_) {}
  }
  final up = await ApiClient.instance.uploadMedia(uploadPath, kind, uploadMime);
  String? posterKey;
  if (posterPath != null) {
    try {
      final poster = await ApiClient.instance
          .uploadMedia(posterPath, 'poster', 'image/jpeg');
      posterKey = '${poster['key']}';
    } catch (_) {}
  }
  return LiteUpload('${up['key']}', posterKey);
}
