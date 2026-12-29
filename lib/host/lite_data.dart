import 'package:flutter/services.dart';
import 'api_client.dart';

/// Lite data layer: one canonical photo URL everywhere,
/// lowest-rendition video URLs and an honest session data
/// meter (MB per 10 minutes by category).
///
/// Item 12: until the server really resizes photos, variant
/// query parameters (msw/msq/msf/w and the old
/// v=avatar/thumb/feed/full labels) only made the same photo
/// download again under a new URL at every surface, because
/// the worker reads only the pathname for /media/. They are
/// gone. Every photo surface now asks for the one canonical
/// URL, checks the disk cache first (MsMediaCache) and keeps
/// a decode cap (cacheWidth) so memory stays Lite even
/// though the stored file is the original. When the backend
/// serves real resized variants, this is the one place that
/// learns about them again.

bool _isOwnMedia(String url) =>
    url.startsWith(ApiClient.base) &&
    (Uri.tryParse(url)?.path.startsWith('/media/') ?? false);

bool _hasUnsafeQuery(Uri uri) => uri.queryParameters.keys.any((k) {
      final key = k.toLowerCase();
      return key.contains('sign') ||
          key.contains('token') ||
          key.contains('expires');
    });

/// Query keys that only ever described a client-side
/// variant wish, never a different stored object.
const Set<String> kPhotoVariantQueryKeys = {
  'msw', 'msq', 'msf', 'msv', 'w', 'v',
};

/// The one photo URL used at every surface for [url]: our
/// own unsigned media loses every variant/cache-bust
/// parameter, so avatar, feed, chat, story, banner, advert
/// and fullscreen all share one disk-cache entry and one
/// download. External and signed URLs are untouched so
/// their signatures stay valid, and a replaced avatar or
/// cover still arrives under a new storage key, so no
/// cache-bust parameter is needed to see it.
String msCanonicalPhotoUrl(String url) {
  if (url.isEmpty || !_isOwnMedia(url)) return url;
  final uri = Uri.tryParse(url);
  if (uri == null || _hasUnsafeQuery(uri)) return url;
  final kept = <String, String>{
    for (final e in uri.queryParameters.entries)
      if (!kPhotoVariantQueryKeys.contains(e.key.toLowerCase()) ||
          // A video poster/still/animated companion is a
          // different stored picture, not a photo-size wish:
          // stripping it turned the preview back into the
          // video file and the picture never showed.
          ((e.key.toLowerCase() == 'v' ||
                  e.key.toLowerCase() == 'msv') &&
              const {'poster', 'still', 'anim', 'animated'}
                  .contains(e.value.toLowerCase())))
        e.key: e.value,
  };
  // Uri.replace cannot drop the query entirely, so the
  // canonical URL is rebuilt without it.
  return Uri(
    scheme: uri.scheme,
    userInfo: uri.userInfo,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: uri.path,
    queryParameters: kept.isEmpty ? null : kept,
    fragment: uri.fragment.isEmpty ? null : uri.fragment,
  ).toString();
}

/// Server-resized photo variant (official picture fix).
/// The backend now really shrinks photos (backfilled
/// companions), so surfaces ask for the exact bucket
/// instead of the huge original: avatar 96, thumb 320,
/// feed 720, full 1280. Data Saver steps one bucket
/// smaller. Animated profile/cover/advert/post surfaces
/// ask for the compressed shrunk animated companion
/// (?v=anim, capped 768KB) with Data Saver OFF and the
/// still companion (?v=still) with it ON, never the
/// multi-MB original. External/signed/site-asset URLs
/// and video posters stay untouched.
String msPhotoBucketForWidth(int? decodeWidth) {
  final w = decodeWidth ?? 720;
  if (w <= 160) return 'avatar';
  if (w <= 400) return 'thumb';
  if (w <= 900) return 'feed';
  return 'full';
}

String msPhotoVariantUrl(String url,
    {int? decodeWidth,
    bool dataSaver = false,
    bool shrinkAnimated = false,
    bool stillWhenDataSaver = false}) {
  if (url.isEmpty || !_isOwnMedia(url)) return url;
  final uri = Uri.tryParse(url);
  if (uri == null || _hasUnsafeQuery(uri)) return url;
  final existing =
      (uri.queryParameters['v'] ?? '').toLowerCase();
  if (const {'poster', 'still', 'anim', 'animated'}
      .contains(existing)) {
    return url;
  }
  final path = uri.path.toLowerCase();
  final animatedExt =
      path.endsWith('.gif') || path.endsWith('.webp');
  final String variant;
  if (animatedExt && (shrinkAnimated || stillWhenDataSaver)) {
    variant = (dataSaver && stillWhenDataSaver) ? 'still' : 'anim';
  } else if (animatedExt && !shrinkAnimated) {
    // Ordinary animated picture / explicit viewer / sticker:
    // keep the animation itself, decode-capped on device.
    return url;
  } else {
    var bucket = msPhotoBucketForWidth(decodeWidth);
    if (dataSaver) {
      const order = ['avatar', 'thumb', 'feed', 'full'];
      final i = order.indexOf(bucket);
      if (i > 0) bucket = order[i - 1];
    }
    variant = bucket;
  }
  return uri.replace(queryParameters: {
    ...uri.queryParameters,
    'v': variant,
    if (dataSaver) 'mss': '1',
  }).toString();
}

/// Animated profile/banner/advert shrink caps (item 10):
/// with Data Saver OFF the animation still plays, but it
/// decodes way down at these widths instead of the full
/// stored size. With Data Saver ON those surfaces show a
/// still first frame (or, for a video loop with nothing
/// cached, the plain fallback) and download nothing new
/// for the animation.
const int kAnimatedAvatarDecodeWidth = 192;
const int kAnimatedBannerDecodeWidth = 360;
const int kAnimatedAdvertDecodeWidth = 360;

/// Voice notes record at 24kbps mono (item 8): about 3KB
/// per second, so a one minute note is roughly 180KB to
/// upload and for every listener to download once into
/// the disk cache.
const int kVoiceNoteBitRate = 24000;
const int kVoiceNoteSampleRate = 22050;
const int kVoiceNoteChannels = 1;

/// Lowest playable rendition first. Data Saver asks for the
/// 360p class, normal mobile autoplay the 480p class, and only
/// an explicit fullscreen view asks for 720p (still 360p under
/// Data Saver). The disk-cache key ignores the query, so a
/// clip saved under Data Saver is the same cache entry
/// rewatched later at zero data.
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

/// Session bytes from two Android TrafficStats UID counters.
/// Counters are cumulative since boot and reset on reboot, so a
/// current value below the baseline means the counter restarted:
/// everything counted since then is session traffic. Unsupported
/// (-1) on either side yields 0, never a negative total.
int trafficSessionBytes(int baseline, int current) {
  if (baseline < 0 || current < 0) return 0;
  return current >= baseline ? current - baseline : current;
}

/// Session data meter. The headline total is the real Android
/// TrafficStats UID counter (rx + tx for this app only, read
/// natively in MainActivity), so it includes photos, streamed
/// video, calls and raw chat sockets that no Dart code path can
/// see. A baseline is captured at startup and the session total
/// is the counter delta. The per-category Dart counts (API,
/// upload, media cache) stay as a breakdown floor and as the
/// fallback total where TrafficStats is unsupported.
class MsDataMeter {
  MsDataMeter._();
  static final MsDataMeter instance = MsDataMeter._();
  static const _channel = MethodChannel('middleschools/data');

  DateTime startedAt = DateTime.now();
  final Map<String, int> _down = {};
  final Map<String, int> _up = {};
  int? _baseRx;
  int? _baseTx;
  int? _lastRx;
  int? _lastTx;

  void record(String category, {int down = 0, int up = 0}) {
    if (down > 0) _down[category] = (_down[category] ?? 0) + down;
    if (up > 0) _up[category] = (_up[category] ?? 0) + up;
  }

  /// True once Android returned real UID counters.
  bool get hasNativeTraffic => _baseRx != null && _lastRx != null;
  int get nativeDown => hasNativeTraffic
      ? trafficSessionBytes(_baseRx!, _lastRx!) : 0;
  int get nativeUp => hasNativeTraffic
      ? trafficSessionBytes(_baseTx!, _lastTx!) : 0;

  /// Read the UID counters. The first successful read is the
  /// session baseline (call it at startup, before traffic); later
  /// reads refresh the session total. Never throws: unsupported
  /// platforms keep the category-count fallback.
  Future<bool> sampleNativeTraffic() async {
    try {
      final r = await _channel
          .invokeMapMethod<String, dynamic>('uidTraffic');
      final rx = (r?['rx'] as num?)?.toInt() ?? -1;
      final tx = (r?['tx'] as num?)?.toInt() ?? -1;
      if (rx < 0 || tx < 0) return false;
      if (_baseRx == null) {
        _baseRx = rx;
        _baseTx = tx;
        startedAt = DateTime.now();
      }
      _lastRx = rx;
      _lastTx = tx;
      return true;
    } catch (_) {
      return false;
    }
  }

  int get categoryDown => _down.values.fold(0, (a, b) => a + b);
  int get categoryUp => _up.values.fold(0, (a, b) => a + b);
  int get totalDown => hasNativeTraffic ? nativeDown : categoryDown;
  int get totalUp => hasNativeTraffic ? nativeUp : categoryUp;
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
        'nativeTraffic': hasNativeTraffic,
        'nativeDown': nativeDown,
        'nativeUp': nativeUp,
        'totalBytes': totalBytes,
        'mbPer10Minutes': mbPer10Minutes(now),
      };

  void debugReset() {
    _down.clear();
    _up.clear();
    _baseRx = null;
    _baseTx = null;
    _lastRx = null;
    _lastTx = null;
  }

  /// Test seam: seed native counters without a platform channel.
  void debugSeedNative(int baseRx, int baseTx, int lastRx, int lastTx) {
    _baseRx = baseRx;
    _baseTx = baseTx;
    _lastRx = lastRx;
    _lastTx = lastTx;
  }
}

/// Pure rate math shared by the meter and tool/measure-data.mjs
/// tests: MB per 10 minutes for [bytes] moved in [seconds].
double mbPer10MinutesFor(int bytes, int seconds) =>
    seconds <= 0 ? 0 : (bytes / (1024 * 1024)) * 600 / seconds;


/// Picture preview for a video (correction 11). An explicit
/// poster from the payload wins; when the payload has none
/// (legacy posts, chat, stories and adverts whose poster_key
/// is null) the backend's derived poster companion is asked
/// for directly with ?v=poster, so Data Saver still shows
/// the picture preview plus tap-to-play instead of a plain
/// black box. External/signed videos keep only an explicit
/// poster: no companion can be derived for them.
String msVideoPosterUrl(String videoUrl, {String posterUrl = ''}) {
  final explicit = posterUrl.trim();
  if (explicit.isNotEmpty && explicit != 'null') {
    return ApiClient.instance.mediaUrl(explicit);
  }
  final resolved = ApiClient.instance.mediaUrl(videoUrl);
  if (resolved.isEmpty || !_isOwnMedia(resolved)) return '';
  final uri = Uri.tryParse(resolved);
  if (uri == null || _hasUnsafeQuery(uri)) return '';
  final path = uri.path.toLowerCase();
  final isVideo = path.endsWith('.mp4') ||
      path.endsWith('.webm') ||
      path.endsWith('.mov');
  if (!isVideo) return '';
  return uri.replace(queryParameters: {'v': 'poster'}).toString();
}

/// Every preview candidate in order: explicit poster first,
/// derived companion second, so a stale explicit poster
/// never hides a real preview.
List<String> msVideoPosterCandidates(String videoUrl,
    {String posterUrl = ''}) {
  final out = <String>[];
  final explicit = msVideoPosterUrl(videoUrl, posterUrl: posterUrl);
  if (explicit.isNotEmpty) out.add(explicit);
  final derived = msVideoPosterUrl(videoUrl);
  if (derived.isNotEmpty && !out.contains(derived)) out.add(derived);
  return out;
}
