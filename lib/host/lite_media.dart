import 'dart:io';
import 'package:video_compress/video_compress.dart';
import 'api_client.dart';

/// Lite upload (Zenas 2026-12-28): videos are compressed on the
/// phone to low quality (about 700kbps class) with a small poster
/// frame before upload, so students on mobile data never download
/// a camera-original file. Every video upload path uses this:
/// post, story, chat, Assistant, avatar and cover. The poster is
/// only uploaded where a surface shows it (post/story); chat,
/// Assistant and avatar/cover pass poster:false so no extra file
/// is uploaded for nothing. If compression fails and the original
/// is already small it uploads as-is; a large uncompressed
/// original is refused on the phone instead of burning student
/// data on an upload the server cap would reject anyway.
class LiteUpload {
  final String key; final String? posterKey;
  final String url; final String mime; final int sizeBytes;
  const LiteUpload(this.key, this.posterKey,
      {this.url = '', this.mime = '', this.sizeBytes = 0});
}

/// Largest video this app uploads: post/chat caps are about 6MB
/// and avatar/cover about 5MB server-side.
const int kLiteVideoUploadCapBytes = 6 * 1024 * 1024;

Future<LiteUpload> uploadLiteMedia(String path, String kind, String mime,
    {bool poster = true}) async {
  var uploadPath = path;
  var uploadMime = mime;
  String? posterPath;
  if (mime.startsWith('video')) {
    if (poster) {
      try {
        final thumb = await VideoCompress.getFileThumbnail(path,
            quality: 45, position: 500);
        posterPath = thumb.path;
      } catch (_) {}
    }
    try {
      final info = await VideoCompress.compressVideo(path,
          quality: VideoQuality.LowQuality, frameRate: 24,
          deleteOrigin: false, includeAudio: true);
      final out = info?.path;
      if (out != null && out.isNotEmpty) {
        final original = await File(path).length();
        final compressed = await File(out).length();
        // MP4 (H.264) plays on every student phone; MOV/HEVC and
        // WebM/VP9 originals error out black on many Android
        // decoders. Prefer the compressed MP4 for those even when
        // it is not smaller (server size cap still applies).
        final originalMayNotDecode =
            mime == 'video/quicktime' || mime == 'video/webm';
        if (compressed > 0 &&
            (compressed < original || originalMayNotDecode)) {
          uploadPath = out; uploadMime = 'video/mp4';
        }
      }
    } catch (_) {}
    final uploadBytes = await File(uploadPath).length();
    if (uploadBytes > kLiteVideoUploadCapBytes) {
      throw Exception(
          'That video is too big to upload (about 6MB max after '
          'compression). Try a shorter video.');
    }
  }
  if (mime.startsWith('image') &&
      mime != 'image/gif' && mime != 'image/webp' &&
      await File(uploadPath).length() > kLiteVideoUploadCapBytes) {
    // Static pictures are picker-compressed on every surface;
    // anything still this large is refused on the phone instead
    // of burning upload data the server would reject. Animated
    // GIF/WebP keep their own 5MB Premium profile cap.
    throw Exception(
        'That picture is too big to upload (about 6MB max). '
        'Choose a smaller picture.');
  }
  final up = await ApiClient.instance.uploadMedia(uploadPath, kind, uploadMime);
  String? posterKey;
  if (posterPath != null) {
    try {
      final posterUp = await ApiClient.instance
          .uploadMedia(posterPath, 'poster', 'image/jpeg');
      posterKey = '${posterUp['key']}';
    } catch (_) {}
  }
  final key = '${up['key'] ?? ''}';
  var url = '${up['url'] ?? ''}';
  if (url.isEmpty && key.isNotEmpty) url = '/media/$key';
  return LiteUpload(key, posterKey,
      url: url,
      mime: uploadMime,
      sizeBytes: await File(uploadPath).length());
}
