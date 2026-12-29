import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'api_client.dart';
import 'lite_data.dart';
import 'media_cache.dart';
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

class _MsCachedImageState extends State<MsCachedImage> {
  Future<File?>? _future;
  String _loadedFor = '';

  @override
  void initState() {
    super.initState();
    // Data Saver toggled in Settings swaps still and
    // animated on return, never a stale mode.
    AppSettings.instance.addListener(_onSettings);
  }

  @override
  void dispose() {
    AppSettings.instance.removeListener(_onSettings);
    super.dispose();
  }

  void _onSettings() {
    if (mounted) setState(() {});
  }

  String get _canonical =>
      msCanonicalPhotoUrl(ApiClient.instance.mediaUrl(widget.url));

  void _ensureLoaded() {
    final url = _canonical;
    if (_future != null && _loadedFor == url) return;
    _loadedFor = url;
    // Check disk before download: MsMediaCache returns the
    // cached file with no network at all when it is present,
    // and deduplicates concurrent asks for the same picture.
    _future = url.isEmpty
        ? Future<File?>.value(null)
        : MsMediaCache.fileFor(url, kind: widget.cacheKind);
  }

  @override
  void didUpdateWidget(MsCachedImage old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _ensureLoaded();
  }

  Widget _fallback(bool failed) {
    final custom = failed ? widget.errorBuilder : widget.loadingBuilder;
    if (custom != null) return custom();
    return SizedBox(width: widget.width, height: widget.height);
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
        if (file == null) {
          return _fallback(snap.connectionState == ConnectionState.done);
        }
        if (animated && widget.stillWhenDataSaver && saver) {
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
