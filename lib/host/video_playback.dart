import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'theme.dart';

/// Video playback rules (item 11): with Data Saver OFF every
/// video autoplays UNMUTED with no tap when it is properly in
/// view, on mobile data too, legacy no-poster included. With
/// Data Saver ON an audible video shows its poster (or a plain
/// play surface when a legacy upload has none) and waits for
/// the student's tap; that tap saves the compressed clip to
/// the disk cache, so a rewatch costs zero data. Lite is also
/// served by visible-only loading, one audible video at a
/// time and disposing offscreen controllers. Avatar/cover
/// loops are the muted exception, exactly like the PWA,
/// because a profile picture must not talk over the post
/// video; under Data Saver they show a still picture instead
/// of animating (item 10).

/// Fraction of [rect] (global coordinates) inside [viewport].
double visibleFractionOf(Rect rect, Rect viewport) {
  if (rect.width <= 0 || rect.height <= 0) return 0;
  final inter = rect.intersect(viewport);
  if (inter.width <= 0 || inter.height <= 0) return 0;
  return (inter.width * inter.height) / (rect.width * rect.height);
}

/// Fraction of the VIEWPORT covered by [rect] (global coordinates).
double viewportFractionOf(Rect rect, Rect viewport) {
  if (viewport.width <= 0 || viewport.height <= 0) return 0;
  final inter = rect.intersect(viewport);
  if (inter.width <= 0 || inter.height <= 0) return 0;
  return (inter.width * inter.height) /
      (viewport.width * viewport.height);
}

/// Audible video autoplays only at 60 percent visible. A tall
/// portrait video can be taller than the viewport, so 60 percent
/// of ITSELF is unreachable and it would never autoplay; covering
/// at least half the viewport also counts as properly in view.
const double kVideoAutoplayVisibility = 0.6;
const double kVideoAutoplayViewportShare = 0.5;
bool shouldAutoplayVideo(double fraction,
        [double viewportFraction = 0]) =>
    fraction >= kVideoAutoplayVisibility ||
    viewportFraction >= kVideoAutoplayViewportShare;

/// Looping avatar/cover: load and play only when at least half
/// of it is on screen (a cover also counts by viewport share).
bool shouldPlayLoopingVideo(double fraction,
        [double viewportFraction = 0]) =>
    fraction >= 0.5 || viewportFraction >= kVideoAutoplayViewportShare;

/// Autoplay rule: Data Saver OFF autoplays unmuted when
/// visible, poster or no poster. Data Saver ON never
/// autoplays an audible video: poster plus tap, then the
/// compressed clip is saved to disk for a zero-data
/// rewatch. Kept as named rules so tests pin them down.
bool videoAutoplayAllowed({required String posterUrl,
        required bool dataSaver}) =>
    !dataSaver;

/// True when an audible surface must wait for the tap
/// under Data Saver instead of loading anything.
bool videoTapToPlayRequired({required bool dataSaver}) =>
    dataSaver;

/// One audible video at a time across the whole app (feed post,
/// story, chat bubble, fullscreen). Claiming pauses the previous
/// owner; the previous owner's release cannot clear the new one.
class MsAudibleArbiter {
  static Object? _owner;
  static void Function()? _pauseOwner;

  static void claim(Object owner, void Function() pauseOwner) {
    final previousPause = _pauseOwner;
    final previousOwner = _owner;
    _owner = owner;
    _pauseOwner = pauseOwner;
    if (previousOwner != null && previousOwner != owner) {
      previousPause?.call();
    }
  }

  static void release(Object owner) {
    if (_owner == owner) {
      _owner = null;
      _pauseOwner = null;
    }
  }

  static bool isOwner(Object owner) => _owner == owner;
  static void debugReset() {
    _owner = null;
    _pauseOwner = null;
  }
}

/// Shared visibility tracking for every video surface: scroll
/// position, route covered by a pushed screen, hidden shell tab
/// (TickerMode off in the shell IndexedStack), app lifecycle
/// (minimise/lock/background) and metrics. The owning state
/// implements [vpEvaluate] and calls [vpInit]/[vpDeps]/
/// [vpDispose] from its own lifecycle methods, plus [vpSchedule]
/// from build so layout shifts (silent sync merging posts above)
/// re-evaluate even without a scroll.
mixin MsVideoVisibility<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  ScrollPosition? _vpScrollPos;
  Animation<double>? _vpCoveredAnim;
  ModalRoute<dynamic>? _vpRoute;
  bool _vpResumed = true;
  bool _vpTickersOn = true;
  bool _vpEvalScheduled = false;

  void vpEvaluate();

  void vpInit() {
    WidgetsBinding.instance.addObserver(this);
    shellTab.addListener(vpSchedule);
    WidgetsBinding.instance.addPostFrameCallback((_) => vpSchedule());
  }

  void vpDeps() {
    _vpTickersOn = TickerMode.of(context);
    _vpRoute = ModalRoute.of(context);
    final covered = ModalRoute.of(context)?.secondaryAnimation;
    if (covered != _vpCoveredAnim) {
      _vpCoveredAnim?.removeStatusListener(_vpOnCovered);
      _vpCoveredAnim = covered;
      _vpCoveredAnim?.addStatusListener(_vpOnCovered);
    }
    final pos = Scrollable.maybeOf(context)?.position;
    if (pos != _vpScrollPos) {
      _vpScrollPos?.removeListener(vpSchedule);
      _vpScrollPos = pos;
      _vpScrollPos?.addListener(vpSchedule);
    }
    vpSchedule();
  }

  void _vpOnCovered(AnimationStatus status) => vpSchedule();

  void vpDispose() {
    WidgetsBinding.instance.removeObserver(this);
    shellTab.removeListener(vpSchedule);
    _vpCoveredAnim?.removeStatusListener(_vpOnCovered);
    _vpScrollPos?.removeListener(vpSchedule);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _vpResumed = state == AppLifecycleState.resumed;
    vpSchedule();
  }

  @override
  void didChangeMetrics() => vpSchedule();

  /// Post-frame evaluate, coalesced. Safe from build/scroll.
  void vpSchedule() {
    if (_vpEvalScheduled || !mounted) return;
    _vpEvalScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _vpEvalScheduled = false;
      if (mounted) vpEvaluate();
    });
  }

  bool get vpResumed => _vpResumed;

  /// True when this surface can be seen at all: app resumed,
  /// shell tab selected, and no pushed screen covering it.
  bool get vpSurfaceVisible {
    if (!_vpResumed || !_vpTickersOn) return false;
    final route = _vpRoute;
    return route == null || route.isCurrent;
  }

  Rect? get _vpViewportRect {
    // Nearest scroll viewport, so app bar / bottom nav areas do
    // not count as visible. Falls back to the whole screen.
    final scrollable = Scrollable.maybeOf(context);
    final ro = scrollable?.context.findRenderObject();
    if (ro is RenderBox && ro.hasSize) {
      return ro.localToGlobal(Offset.zero) & ro.size;
    }
    final size = MediaQuery.maybeSizeOf(context);
    return size == null ? null : Offset.zero & size;
  }

  Rect? get _vpOwnRect {
    final ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.hasSize) return null;
    return ro.localToGlobal(Offset.zero) & ro.size;
  }

  double get vpFraction {
    final rect = _vpOwnRect;
    final viewport = _vpViewportRect;
    if (rect == null || viewport == null) return 0;
    return visibleFractionOf(rect, viewport);
  }

  double get vpViewportFraction {
    final rect = _vpOwnRect;
    final viewport = _vpViewportRect;
    if (rect == null || viewport == null) return 0;
    return viewportFractionOf(rect, viewport);
  }
}
