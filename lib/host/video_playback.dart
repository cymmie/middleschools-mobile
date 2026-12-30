import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lite_data.dart';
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

/// Per-student video resume (Correction 4, mobile half): a
/// video remembers where THIS signed-in student stopped and
/// continues from there when they scroll back, reopen it, or
/// return from fullscreen. The saved position lives on the
/// phone only (shared_preferences), keyed by the signed-in
/// account id plus a stable video/post identity, so one
/// student's place can never leak into another student's
/// session on the same phone. Nothing is saved or restored
/// while signed out. A position near the start restarts
/// cleanly and a position near the end is cleared, so a
/// finished video starts again next time instead of resuming
/// on its last seconds. Looping avatar/cover clips and
/// stories never use this store; advert videos opt out at
/// their surface.
const Duration kVideoResumeMinPosition = Duration(seconds: 2);
const Duration kVideoResumeEndGuard = Duration(seconds: 3);
const int kVideoResumeMaxEntriesPerAccount = 200;

/// Stable identity for one video: an explicit post/chat id
/// when the surface has one, otherwise the canonical media
/// URL, so the 360/480/720 renditions and cache-bust
/// parameters of the same clip share one saved position.
String msVideoResumeIdentity({String resumeId = '',
    required String url}) {
  final id = resumeId.trim();
  if (id.isNotEmpty) return id;
  final clean = msCanonicalPhotoUrl(url.trim());
  return clean.isEmpty ? '' : 'url:$clean';
}

/// Two independent 32-bit FNV-1a hashes, so preference keys
/// carry no raw account id or media URL and stay stable
/// across app restarts (String.hashCode does not promise
/// that).
String _msResumeHash(String value, int seed) {
  var hash = seed;
  for (final unit in value.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

String _msResumeDigest(String value) =>
    '${_msResumeHash(value, 0x811C9DC5)}'
    '${_msResumeHash(value, 0x9E3779B1)}';

/// Preference key for one student's place in one video.
/// Empty when signed out or the video has no identity:
/// callers then save and restore nothing.
String msVideoResumeKey({required String accountId,
    required String identity}) {
  final account = accountId.trim();
  final video = identity.trim();
  if (account.isEmpty || video.isEmpty) return '';
  return 'ms_video_resume_v1:${_msResumeDigest(account)}:'
      '${_msResumeDigest(video)}';
}

/// True when [position] is close enough to the end of
/// [duration] that the video counts as finished.
bool msVideoResumeNearEnd(Duration position, Duration duration) {
  if (duration <= Duration.zero) return false;
  final remaining = duration - position;
  return remaining <= kVideoResumeEndGuard ||
      position.inMilliseconds * 20 >= duration.inMilliseconds * 19;
}

/// Where a reopened video should start, or null to start
/// from the beginning (nothing saved, saved near the start,
/// or saved near the end of a finished video).
Duration? msVideoResumeTarget({required Duration saved,
    required Duration duration}) {
  if (saved < kVideoResumeMinPosition) return null;
  if (duration > Duration.zero &&
      (saved >= duration || msVideoResumeNearEnd(saved, duration))) {
    return null;
  }
  return saved;
}

class MsVideoResumeStore {
  MsVideoResumeStore._();

  /// Last position written per key this session, so the
  /// per-tick save writes at most once per two seconds of
  /// playback. -1 marks a key already cleared at the end.
  static final Map<String, int> _lastSavedMs = {};

  static void debugResetThrottle() => _lastSavedMs.clear();

  /// Remember where the student stopped. Called on every
  /// player tick (throttled here) and forced on pause,
  /// scrub end and controller dispose, which covers
  /// scrolling away, covering, backgrounding and leaving
  /// fullscreen. Near the end or back near the start the
  /// saved place is cleared instead.
  static Future<void> remember({required String accountId,
      required String identity, required Duration position,
      required Duration duration, bool force = false}) async {
    final key = msVideoResumeKey(
        accountId: accountId, identity: identity);
    if (key.isEmpty) return;
    if (position < kVideoResumeMinPosition ||
        msVideoResumeNearEnd(position, duration)) {
      if (_lastSavedMs[key] == -1) return;
      _lastSavedMs[key] = -1;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(key);
      } catch (_) {}
      return;
    }
    final posMs = position.inMilliseconds;
    final last = _lastSavedMs[key];
    if (!force && last != null && last >= 0 &&
        (posMs - last).abs() < 2000) {
      return;
    }
    _lastSavedMs[key] = posMs;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key,
          '$posMs:${DateTime.now().millisecondsSinceEpoch}');
      await _prune(prefs, key);
    } catch (_) {}
  }

  /// The place to resume from for this student and video,
  /// or null to start from the beginning. A saved place
  /// that no longer counts (near start or end) is removed.
  static Future<Duration?> restore({required String accountId,
      required String identity,
      required Duration duration}) async {
    final key = msVideoResumeKey(
        accountId: accountId, identity: identity);
    if (key.isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null) return null;
      final savedMs = int.tryParse(raw.split(':').first) ?? 0;
      final target = msVideoResumeTarget(
          saved: Duration(milliseconds: savedMs),
          duration: duration);
      if (target == null) {
        _lastSavedMs[key] = -1;
        await prefs.remove(key);
        return null;
      }
      _lastSavedMs[key] = target.inMilliseconds;
      return target;
    } catch (_) {
      return null;
    }
  }

  /// Keep at most [kVideoResumeMaxEntriesPerAccount] saved
  /// places per student, dropping the oldest first.
  static Future<void> _prune(
      SharedPreferences prefs, String justWritten) async {
    final prefix = justWritten.substring(
        0, justWritten.lastIndexOf(':') + 1);
    final mine = prefs.getKeys()
        .where((k) => k.startsWith(prefix)).toList();
    if (mine.length <= kVideoResumeMaxEntriesPerAccount) return;
    int stamp(String k) =>
        int.tryParse((prefs.getString(k) ?? '').split(':').last) ?? 0;
    mine.sort((a, b) => stamp(a).compareTo(stamp(b)));
    for (final k in mine.take(
        mine.length - kVideoResumeMaxEntriesPerAccount)) {
      _lastSavedMs.remove(k);
      await prefs.remove(k);
    }
  }
}
