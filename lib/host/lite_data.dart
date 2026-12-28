import 'api_client.dart';

/// Lite data layer (v0.3.33): exact-size image variant URLs,
/// lowest-rendition video URLs and an honest session data meter
/// (MB per 10 minutes by category). Variant parameters use ms-
/// prefixed names so they never collide with the cache-bust v=
/// hash or any signed-URL parameter. The current worker reads
/// only the pathname for /media/, so these URLs are a safe
/// no-op today and become real savings the day the backend
/// serves variants/renditions; no client change will be needed.

const List<int> kImageVariantBuckets = [96, 192, 360, 540, 720, 1080];

int imageVariantBucket(int width) {
  for (final b in kImageVariantBuckets) {
    if (width <= b) return b;
  }
  return kImageVariantBuckets.last;
}

bool _isOwnMedia(String url) =>
    url.startsWith(ApiClient.base) &&
    (Uri.tryParse(url)?.path.startsWith('/media/') ?? false);

bool _hasUnsafeQuery(Uri uri) => uri.queryParameters.keys.any((k) {
      final key = k.toLowerCase();
      return key.contains('sign') ||
          key.contains('token') ||
          key.contains('expires');
    });

/// Exact-size static image variant. Animated media (GIF/WebP/
/// HEIC) and video are returned untouched: resizing them would
/// flatten the Premium animation. External and signed URLs are
/// untouched so their signatures stay valid.
String msImageVariantUrl(String url,
    {required int width, bool dataSaver = false}) {
  if (url.isEmpty || !_isOwnMedia(url)) return url;
  final uri = Uri.tryParse(url);
  if (uri == null || _hasUnsafeQuery(uri)) return url;
  final path = uri.path.toLowerCase();
  final isStatic = path.endsWith('.jpg') ||
      path.endsWith('.jpeg') ||
      path.endsWith('.png');
  if (!isStatic) return url;
  final bucket = imageVariantBucket(width);
  return uri.replace(queryParameters: {
    ...uri.queryParameters,
    'v': bucket <= 96
        ? 'avatar'
        : bucket <= 360
            ? 'thumb'
            : bucket <= 720
                ? 'feed'
                : 'full',
    'w': '$bucket',
    'msw': '$bucket',
    'msq': dataSaver ? '55' : '72',
    'msf': 'webp',
  }).toString();
}

/// Lowest playable rendition first. Data Saver asks for the
/// 360p class, normal mobile autoplay the 480p class, and only
/// an explicit fullscreen view asks for 720p (still 360p under
/// Data Saver). Autoplay itself is never gated by this.
String msVideoVariantUrl(String url,
    {bool dataSaver = false, bool fullscreen = false}) {
  if (url.isEmpty || !_isOwnMedia(url)) return url;
  final uri = Uri.tryParse(url);
  if (uri == null || _hasUnsafeQuery(uri)) return url;
  final path = uri.path.toLowerCase();
  final isVideo = path.endsWith('.mp4') ||
      path.endsWith('.webm') ||
      path.endsWith('.mov');
  if (!isVideo) return url;
  final rendition =
      dataSaver ? '360' : (fullscreen ? '720' : '480');
  return uri.replace(queryParameters: {
    ...uri.queryParameters,
    if (rendition != '720') 'v': 'low',
    'msv': rendition,
  }).toString();
}

/// Session data meter: real bytes this app moved, by category,
/// so MB per 10 minutes is measured, never claimed. API and
/// upload bytes are counted in ApiClient, media-cache downloads
/// in MsMediaCache. Streamed video bytes are counted by the
/// player only where the platform reports them, so the meter
/// labels itself a floor, not the carrier bill.
class MsDataMeter {
  MsDataMeter._();
  static final MsDataMeter instance = MsDataMeter._();

  final DateTime startedAt = DateTime.now();
  final Map<String, int> _down = {};
  final Map<String, int> _up = {};

  void record(String category, {int down = 0, int up = 0}) {
    if (down > 0) _down[category] = (_down[category] ?? 0) + down;
    if (up > 0) _up[category] = (_up[category] ?? 0) + up;
  }

  int get totalDown => _down.values.fold(0, (a, b) => a + b);
  int get totalUp => _up.values.fold(0, (a, b) => a + b);
  int get totalBytes => totalDown + totalUp;

  Map<String, int> get downByCategory => Map.unmodifiable(_down);
  Map<String, int> get upByCategory => Map.unmodifiable(_up);

  /// Measured MB per 10 minutes at the current session rate.
  /// Zero until at least 30 seconds have passed, so a cold-start
  /// burst never reads as a scary or flattering rate.
  double mbPer10Minutes([DateTime? now]) {
    final seconds =
        (now ?? DateTime.now()).difference(startedAt).inSeconds;
    if (seconds < 30) return 0;
    final mb = totalBytes / (1024 * 1024);
    return mb * 600 / seconds;
  }

  Map<String, dynamic> snapshot([DateTime? now]) => {
        'startedAt': startedAt.toIso8601String(),
        'seconds':
            (now ?? DateTime.now()).difference(startedAt).inSeconds,
        'downByCategory': downByCategory,
        'upByCategory': upByCategory,
        'totalBytes': totalBytes,
        'mbPer10Minutes': mbPer10Minutes(now),
      };

  void debugReset() {
    _down.clear();
    _up.clear();
  }
}

/// Pure rate math shared by the meter and tool/measure-data.mjs
/// tests: MB per 10 minutes for [bytes] moved in [seconds].
double mbPer10MinutesFor(int bytes, int seconds) =>
    seconds <= 0 ? 0 : (bytes / (1024 * 1024)) * 600 / seconds;
