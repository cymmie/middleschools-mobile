import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'api_client.dart';
import 'cache_sync.dart';
import 'lite_data.dart';
import 'expo_icons.dart';
import 'media_cache.dart';
import 'network.dart';
import 'theme.dart';

/// Disk-cache-once picture (items 8, 10, 12). Every photo,
/// sticker, avatar, banner, advert, poster and chat picture
/// goes through here: the one canonical URL is checked against
/// the disk cache before any download, downloaded once into
/// MsMediaCache, then rendered from file forever after, so a
/// re-scroll, re-open or app restart costs zero data. Decode
/// stays capped (cacheWidth) so a full-size stored photo never
/// decodes full-size into memory at a small surface.
///
/// Animated GIF/WebP:
/// - Premium stickers and ordinary animated pictures keep
///   animating exactly as before (no resize still-frame).
/// - Profile/banner/advert surfaces pass [shrinkAnimated] with
///   a small [animatedDecodeWidth]: the animation still plays
///   with Data Saver OFF, decoded way down through the image
///   codec at that width instead of the stored size.
/// - Those same surfaces pass [stillWhenDataSaver]: with Data
///   Saver ON only the still first frame shows, decoded at the
///   shrink width, from the same cached-once file.
class MsCachedImage extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;

  /// Decode cap for a still picture at this surface.
  final int? decodeWidth;

  /// Decode cap for an animated picture on a shrink surface.
  final int? animatedDecodeWidth;
  final bool shrinkAnimated;
  final bool stillWhenDataSaver;
  final bool gaplessPlayback;

  /// Disk-cache kind (cap and validation): photo by
  /// default, sticker for the Premium animated set.
  final MsCacheKind cacheKind;

  /// Received chat media: honour the student's
  /// auto-download choice (problem 12). When the current
  /// network is not allowed, an uncached picture shows a
  /// tap-to-download placeholder instead of downloading
  /// by itself; a cached picture always shows at zero
  /// data, and the tap always downloads.
  final bool autoDownloadGate;
  /// Feed media: reserve the picture's own remembered
  /// aspect while loading/error instead of a fixed tall
  /// frame. A fixed 4/5 placeholder collapsing to the
  /// real aspect on every scroll-back (offscreen cards
  /// are disposed and recreated) trapped the feed in a
  /// loop at any post in Home, School and Class.
  final bool reserveAspect;
  final Widget Function()? loadingBuilder;
  final Widget Function()? errorBuilder;

  const MsCachedImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.decodeWidth,
    this.animatedDecodeWidth,
    this.shrinkAnimated = false,
    this.stillWhenDataSaver = false,
    this.gaplessPlayback = false,
    this.cacheKind = MsCacheKind.photo,
    this.autoDownloadGate = false,
    this.reserveAspect = false,
    this.loadingBuilder,
    this.errorBuilder,
  });

  @override
  State<MsCachedImage> createState() => _MsCachedImageState();
}

bool _isAnimatedUrl(String url) {
  final u = url.split('?').first.split('#').first;
  return RegExp(r'\.(gif|webp)$', caseSensitive: false).hasMatch(u);
}

/// Remembered intrinsic aspect per canonical picture URL,
/// learned once the picture first decodes. Scrolling back
/// recreates the card; its placeholder then reserves the
/// exact final height, so loading-to-loaded cannot move
/// the scroll position. Session memory only, no data cost.
final _msKnownImageAspects = <String, double>{};
bool _msAspectsRestoreStarted = false;
bool _msAspectsSaveQueued = false;
double? msKnownImageAspect(String url) {
  _msRestoreImageAspectsOnce();
  return _msKnownImageAspects[url.split('?').first];
}
void _msRestoreImageAspectsOnce() {
  if (_msAspectsRestoreStarted) return;
  _msAspectsRestoreStarted = true;
  () async {
    try {
      final raw = await LocalCache.get('image_aspects');
      if (raw is Map) {
        raw.forEach((k, v) {
          final a = (v as num?)?.toDouble();
          if (a != null && a > 0.2 && a < 5) {
            _msKnownImageAspects['$k'] = a;
          }
        });
      }
    } catch (_) {}
  }();
}
void msRememberImageAspect(String url, double aspect) {
  if (aspect > 0.2 && aspect < 5) {
    _msKnownImageAspects[url.split('?').first] = aspect;
    while (_msKnownImageAspects.length > 300) {
      _msKnownImageAspects.remove(_msKnownImageAspects.keys.first);
    }
    if (_msAspectsSaveQueued) return;
    _msAspectsSaveQueued = true;
    scheduleMicrotask(() async {
      _msAspectsSaveQueued = false;
      try { await LocalCache.put('image_aspects', _msKnownImageAspects); }
      catch (_) {}
    });
  }
}

class _MsCachedImageState extends State<MsCachedImage> {
  Future<File?>? _future;
  String _loadedFor = '';
  int _attempt = 0;
  Timer? _retryTimer;
  bool _tapDownload = false;
  String _jpegCheckedFor = '';
  bool _fileIsJpeg = false;
  String _aspectLearnedFor = '';

  void _learnAspect(File file) {
    final key = _canonical;
    if (_aspectLearnedFor == key ||
        msKnownImageAspect(key) != null) {
      _aspectLearnedFor = key;
      return;
    }
    _aspectLearnedFor = key;
    final stream = FileImage(file).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      stream.removeListener(listener);
      if (info.image.height > 0) {
        msRememberImageAspect(
            key, info.image.width / info.image.height);
      }
    }, onError: (_, __) => stream.removeListener(listener));
    stream.addListener(listener);
  }

  bool get _gated =>
      widget.autoDownloadGate &&
      !_tapDownload &&
      !MsNetwork.instance.autoDownloadAllowed;

  /// A failed picture is never permanent (official
  /// profile/cover/post fix): retry a few times with
  /// backoff, so one slow-network failure cannot leave
  /// initials / broken-image / could-not-load on screen
  /// until the app is restarted.
  static const int maxAttempts = 4;
  static const List<Duration> retryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  @override
  void initState() {
    super.initState();
    // Data Saver toggled in Settings swaps still and
    // animated on return, never a stale mode.
    AppSettings.instance.addListener(_onSettings);
    MsNetwork.instance.addListener(_onNetwork);
    if (widget.autoDownloadGate) MsNetwork.instance.refresh();
  }

  void _onNetwork() {
    if (!widget.autoDownloadGate || !mounted) return;
    _attempt = 0;
    _loadedFor = '';
    setState(() {});
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    AppSettings.instance.removeListener(_onSettings);
    MsNetwork.instance.removeListener(_onNetwork);
    super.dispose();
  }

  void _onSettings() {
    // Data Saver toggle changes still/animated and the
    // bucket: reload under the new variant, attempts reset.
    _attempt = 0;
    _loadedFor = '';
    if (mounted) setState(() {});
  }

  String get _canonical =>
      msCanonicalPhotoUrl(ApiClient.instance.mediaUrl(widget.url));

  String get _variantUrl => msPhotoVariantUrl(_canonical,
      decodeWidth: widget.decodeWidth,
      dataSaver: AppSettings.instance.dataSaver,
      shrinkAnimated: widget.shrinkAnimated,
      stillWhenDataSaver: widget.stillWhenDataSaver);

  void _ensureLoaded() {
    final url = _variantUrl;
    if (_future != null && _loadedFor == url) return;
    _loadedFor = url;
    // Check disk before download: MsMediaCache returns the
    // cached file with no network at all when it is present,
    // and deduplicates concurrent asks for the same picture.
    // The download is the server-shrunk variant (avatar /
    // feed / still / compressed animated companion), never
    // the huge original that timed out on slow data.
    final future = url.isEmpty
        ? Future<File?>.value(null)
        : _gated
            // Auto-download gate: disk only, no network.
            ? MsMediaCache.cachedFile(url, kind: widget.cacheKind)
            : MsMediaCache.fileFor(url, kind: widget.cacheKind);
    _future = future;
    future.then((file) {
      // Learn the aspect even when the card was scrolled past
      // and disposed before the picture arrived: otherwise the
      // next scroll-back reserves the wrong 4/5 frame again
      // and the feed loops (2027-01-01).
      if (file != null && widget.reserveAspect) _learnAspect(file);
      if (file != null || !mounted || _loadedFor != url) return;
      // Gated by the auto-download choice, or permanently
      // gone (401/403/404 remembered by MsMediaCache):
      // never retry on a timer or on the next scroll.
      if (_gated) return;
      if (MsMediaCache.isPermanentlyMissing(url,
          kind: widget.cacheKind)) {
        return;
      }
      if (_attempt >= maxAttempts - 1) return;
      final delay = retryDelays[
          _attempt.clamp(0, retryDelays.length - 1)];
      _retryTimer?.cancel();
      _retryTimer = Timer(delay, () {
        if (!mounted) return;
        _attempt++;
        _loadedFor = '';
        setState(() {});
      });
    });
  }

  @override
  void didUpdateWidget(MsCachedImage old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _tapDownload = false;
      _attempt = 0;
      _retryTimer?.cancel();
      _loadedFor = '';
      _ensureLoaded();
    }
  }

  Widget _fallback(bool failed) {
    if (widget.reserveAspect) {
      final aspect = msKnownImageAspect(_canonical) ?? 4 / 5;
      return AspectRatio(
        aspectRatio: aspect,
        child: failed && widget.errorBuilder != null
            ? widget.errorBuilder!()
            : Center(
                child: failed
                    ? const Icon(ExpoIcons.broken_image_outlined,
                        size: 34, color: MsColors.muted)
                    : const CircularProgressIndicator(
                        color: MsColors.black),
              ),
      );
    }
    final custom = failed ? widget.errorBuilder : widget.loadingBuilder;
    if (custom != null) return custom();
    return SizedBox(width: widget.width, height: widget.height);
  }

  /// Magic-byte JPEG check, cached per file path so build
  /// never re-reads the head on every frame.
  bool _isJpegFile(File file) {
    if (_jpegCheckedFor == file.path) return _fileIsJpeg;
    _jpegCheckedFor = file.path;
    _fileIsJpeg = false;
    try {
      final raf = file.openSync();
      try {
        final head = raf.readSync(3);
        _fileIsJpeg = head.length >= 3 &&
            head[0] == 0xff &&
            head[1] == 0xd8 &&
            head[2] == 0xff;
      } finally {
        raf.closeSync();
      }
    } catch (_) {}
    return _fileIsJpeg;
  }

  @override
  Widget build(BuildContext c) {
    _ensureLoaded();
    final url = _canonical;
    if (url.isEmpty) return _fallback(true);
    final animated = _isAnimatedUrl(url);
    final saver = AppSettings.instance.dataSaver;
    return FutureBuilder<File?>(
      future: _future,
      builder: (c, snap) {
        final file = snap.data;
        if (file != null && widget.reserveAspect) _learnAspect(file);
        if (file == null) {
          if (_gated &&
              snap.connectionState == ConnectionState.done) {
            return InkWell(
              onTap: () {
                _tapDownload = true;
                _attempt = 0;
                _loadedFor = '';
                setState(() {});
              },
              child: SizedBox(
                width: widget.width,
                height: widget.height,
                child: const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(ExpoIcons.download_outlined, size: 30),
                      SizedBox(height: 6),
                      Text('Tap to download',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            );
          }
          return _fallback(snap.connectionState == ConnectionState.done);
        }
        if (animated && widget.stillWhenDataSaver && saver) {
          // The still companion is a JPEG even though the
          // original URL ends in .gif/.webp: render it with
          // lightweight Image.file, not the animation codec.
          // Only a real animated file (still companion
          // missing server-side) keeps the codec first frame.
          if (_isJpegFile(file)) {
            return Image.file(
              file,
              width: widget.width,
              height: widget.height,
              fit: widget.fit,
              cacheWidth:
                  widget.animatedDecodeWidth ?? widget.decodeWidth,
              gaplessPlayback: widget.gaplessPlayback,
              errorBuilder: (_, __, ___) => _fallback(true),
            );
          }
          // Still picture under Data Saver: first frame only,
          // decoded at the shrink width, zero animation decode.
          return _MsCodecImage(
            key: ValueKey('still:$url'),
            file: file,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            targetWidth: widget.animatedDecodeWidth ?? widget.decodeWidth,
            animate: false,
            fallback: () => _fallback(true),
          );
        }
        if (animated && widget.shrinkAnimated) {
          // Animated, but shrunk way down: the codec decodes
          // every frame at the small target width, so the
          // Premium animation survives at Lite size.
          return _MsCodecImage(
            key: ValueKey('anim:$url'),
            file: file,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            targetWidth: widget.animatedDecodeWidth ?? widget.decodeWidth,
            animate: true,
            fallback: () => _fallback(true),
          );
        }
        return Image.file(
          file,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          // Animated pictures that are not on a shrink surface
          // (Premium stickers, chat/post pictures) decode
          // without a resize so the animation itself shows.
          cacheWidth: animated ? null : widget.decodeWidth,
          gaplessPlayback: widget.gaplessPlayback,
          errorBuilder: (_, __, ___) => _fallback(true),
        );
      },
    );
  }
}

/// Codec-decoded picture at a target width: either the still
/// first frame (Data Saver) or the full animation shrunk to
/// that width (Data Saver OFF on profile/banner/advert).
class _MsCodecImage extends StatefulWidget {
  final File file;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int? targetWidth;
  final bool animate;
  final Widget Function() fallback;
  const _MsCodecImage({
    super.key,
    required this.file,
    required this.fit,
    required this.animate,
    required this.fallback,
    this.width,
    this.height,
    this.targetWidth,
  });
  @override
  State<_MsCodecImage> createState() => _MsCodecImageState();
}

class _MsCodecImageState extends State<_MsCodecImage> {
  ui.Codec? _codec;
  ui.Image? _image;
  Timer? _timer;
  bool _failed = false;
  bool _tickersOn = true;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = TickerMode.of(context);
    if (on != _tickersOn) {
      _tickersOn = on;
      if (!on) {
        _timer?.cancel();
      } else if (widget.animate && _codec != null) {
        _scheduleNext(const Duration(milliseconds: 100));
      }
    }
  }

  @override
  void didUpdateWidget(_MsCodecImage old) {
    super.didUpdateWidget(old);
    if (old.file.path != widget.file.path ||
        old.animate != widget.animate ||
        old.targetWidth != widget.targetWidth) {
      _load();
    }
  }

  @override
  void dispose() {
    _gen++;
    _timer?.cancel();
    _codec?.dispose();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final gen = ++_gen;
    _timer?.cancel();
    try {
      final Uint8List bytes = await widget.file.readAsBytes();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: widget.targetWidth,
      );
      if (!mounted || gen != _gen) {
        codec.dispose();
        return;
      }
      _codec?.dispose();
      _codec = codec;
      await _nextFrame(gen);
    } catch (_) {
      if (mounted && gen == _gen) setState(() => _failed = true);
    }
  }

  Future<void> _nextFrame(int gen) async {
    final codec = _codec;
    if (codec == null) return;
    try {
      final frame = await codec.getNextFrame();
      if (!mounted || gen != _gen) {
        frame.image.dispose();
        return;
      }
      final old = _image;
      setState(() => _image = frame.image);
      old?.dispose();
      if (widget.animate && codec.frameCount > 1) {
        _scheduleNext(frame.duration);
      }
    } catch (_) {
      if (mounted && gen == _gen && _image == null) {
        setState(() => _failed = true);
      }
    }
  }

  void _scheduleNext(Duration after) {
    _timer?.cancel();
    if (!_tickersOn) return;
    final wait = after < const Duration(milliseconds: 20)
        ? const Duration(milliseconds: 100)
        : after;
    final gen = _gen;
    _timer = Timer(wait, () {
      if (mounted && gen == _gen) _nextFrame(gen);
    });
  }

  @override
  Widget build(BuildContext c) {
    if (_failed) return widget.fallback();
    final image = _image;
    if (image == null) {
      return SizedBox(width: widget.width, height: widget.height);
    }
    final width = widget.width;
    if (width != null && !width.isFinite) {
      // Full-width advert/banner: lay out at the finite
      // card width, height from the picture aspect.
      return LayoutBuilder(builder: (c, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : null;
        return RawImage(
          image: image,
          width: w,
          height: widget.height,
          fit: widget.fit,
        );
      });
    }
    return RawImage(
      image: image,
      width: width,
      height: widget.height,
      fit: widget.fit,
    );
  }
}


/// Video picture preview (correction 11): the poster picture
/// shown before tap-to-play under Data Saver. Tries the
/// payload poster first, then the backend derived poster
/// companion (?v=poster) for legacy/chat/story/advert videos
/// whose payload poster is empty, each disk-cache-once at
/// its own cache entry. Only when every candidate fails
/// does [errorBuilder] show.
class MsVideoPoster extends StatefulWidget {
  final String videoUrl;
  final String posterUrl;
  final BoxFit fit;
  final int decodeWidth;
  final Widget Function()? errorBuilder;
  const MsVideoPoster({
    super.key,
    required this.videoUrl,
    this.posterUrl = '',
    this.fit = BoxFit.cover,
    this.decodeWidth = 720,
    this.errorBuilder,
  });
  @override
  State<MsVideoPoster> createState() => _MsVideoPosterState();
}

class _MsVideoPosterState extends State<MsVideoPoster> {
  int _candidate = 0;
  @override
  void didUpdateWidget(MsVideoPoster old) {
    super.didUpdateWidget(old);
    if (old.videoUrl != widget.videoUrl ||
        old.posterUrl != widget.posterUrl) {
      _candidate = 0;
    }
  }
  @override
  Widget build(BuildContext c) {
    final candidates = msVideoPosterCandidates(widget.videoUrl,
        posterUrl: widget.posterUrl);
    if (_candidate >= candidates.length) {
      return widget.errorBuilder?.call() ??
          const ColoredBox(color: Colors.black);
    }
    final url = candidates[_candidate];
    return MsCachedImage(
      key: ValueKey('poster:$url'),
      url: url,
      fit: widget.fit,
      decodeWidth: widget.decodeWidth,
      loadingBuilder: () => const ColoredBox(color: Colors.black),
      errorBuilder: () {
        // Advance to the derived companion after this frame;
        // never setState during build.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _candidate++);
        });
        return const ColoredBox(color: Colors.black);
      },
    );
  }
}
