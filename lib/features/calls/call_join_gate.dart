/// Join sequencing for realtimekit_core 0.1.6 (silent-call root
/// causes, 2026-12-27 to 2026-12-31).
///
/// The SDK contract (and the working PWA, same backend, token and
/// group_call_participant preset) is: init, wait for
/// onMeetingInitCompleted, then joinRoom once. Two SDK defects in
/// 0.1.6 broke that here:
/// - init() drops its onSuccess/onError callbacks entirely (the
///   Dart wrapper awaits the platform init and never forwards
///   them), so nothing may be armed inside onSuccess.
/// - onMeetingInitCompleted itself sometimes never arrives,
///   especially on a repeat call in one app session when the
///   previous session's native listeners were not cleaned.
///
/// The previous fix overcorrected: a 2s periodic timer called
/// joinRoom up to 12 times, starting BEFORE init completed, and
/// reopened stalled joins every few seconds. Joining before native
/// init completes is dropped or wedges the native singleton, and
/// the rejoin spam kept it wedged: ring, Connecting, no audio, no
/// video, camera never on, while the PWA joined the same room.
///
/// This gate restores the contract with bounded escapes only:
/// - Never join before initCompleted, except ONE long-stop join
///   after [longStopDelay] if initCompleted never arrives.
/// - While an incoming call is still ringing the join is HELD
///   (v0.3.48 pre-connect): token, permission check and SDK init
///   run during the ring with media off and no room join, so
///   Accept only has to joinRoom and publish. That is the
///   WhatsApp shape: transport setup overlaps ringing instead
///   of starting serially after answer, which stacked token
///   fetch + permissions + teardown wait + init wait (10s
///   long-stop when the event was lost) + join stall (12s) +
///   publish-confirm force (6s) + caller poll (2s) into over
///   30s of Connecting after pick-up (Zenas phone proof,
///   v0.3.48, both cameras fine and no lag once flowing).
/// - Retry only on an explicit join failure, at most
///   [maxAttempts] attempts in total, with backoff between them
///   (see [retryDelay]).
/// - A stalled join (no success, no failure) is NOT spammed: it
///   waits out [stallDelay], then gets exactly one retry. A
///   second stall ends join attempts; the call screen's connect
///   timeout then fails the call plainly.
/// - If the long-stop path burned its attempts before the real
///   initCompleted finally arrives, that signal resets the count
///   and joins properly: pre-init failures must never latch the
///   gate shut against the one signal that means join now.
class CallJoinGate {
  CallJoinGate({this.maxAttempts = 3});

  /// Total joinRoom attempts allowed per phase (pre-init long-stop
  /// phase, then again once initCompleted arrives).
  final int maxAttempts;

  /// How long to wait for initCompleted before the single
  /// long-stop join.
  static const Duration longStopDelay = Duration(seconds: 5);

  /// How long a join may produce neither success nor failure
  /// before its one stall retry.
  static const Duration stallDelay = Duration(seconds: 5);

  bool initCallbackFired = false;
  bool initCompleted = false;
  bool joinInFlight = false;
  bool joined = false;
  int attempts = 0;
  bool _longStopUsed = false;
  bool _joinHeld = false;
  bool _heldLongStopExpired = false;

  /// True while ringing pre-connect holds the join back.
  bool get joinHeld => _joinHeld;
  bool _stallRetryUsed = false;
  bool _retryArmed = false;
  bool _initFailed = false;

  /// Init failed (ringing pre-connect): no join path may fire
  /// against the failed meeting, held or not.
  bool get initFailed => _initFailed;

  void markInitFailed() {
    _initFailed = true;
  }

  /// Full reset for the Accept fallback after a failed
  /// pre-connect: the held flag, failure and attempt counts of
  /// the dead meeting must not deadlock the fresh join.
  void reset() {
    initCallbackFired = false;
    initCompleted = false;
    joinInFlight = false;
    joined = false;
    attempts = 0;
    _longStopUsed = false;
    _joinHeld = false;
    _heldLongStopExpired = false;
    _stallRetryUsed = false;
    _retryArmed = false;
    _initFailed = false;
  }

  /// True once the single pre-init long-stop join has been spent.
  bool get longStopUsed => _longStopUsed;

  /// True once the single stall retry has been spent.
  bool get stallRetryUsed => _stallRetryUsed;

  /// Backoff before the next retry after an explicit failure:
  /// 1s, then 2s, then 4s. The call screen arms its retry timer
  /// with this instead of a fixed guess.
  Duration get retryDelay =>
      Duration(seconds: 1 << (attempts <= 1 ? 0 : attempts - 1));

  /// `init(onSuccess:)` fired. This must NEVER trigger a join.
  /// (In 0.1.6 it never fires at all; kept for SDK upgrades.)
  void onInitCallback() {
    initCallbackFired = true;
  }

  /// `onMeetingInitCompleted` fired. Returns true when the caller
  /// should call `joinRoom()` now. This is the normal, only
  /// pre-long-stop join trigger.
  /// Hold the join while the incoming call rings. Init still
  /// runs and completes; only joinRoom waits for Accept.
  void holdJoin() {
    _joinHeld = true;
  }

  /// Accept tapped: release the hold. Returns true when the
  /// caller should joinRoom now: either init already completed
  /// during the ring, or the long-stop window already expired
  /// during the ring (init had the whole ring duration, so a
  /// lost init-completed event must not add another dead wait
  /// after answer). False means init is still legitimately in
  /// flight and its completion (or the long-stop) will join.
  bool releaseJoinHold() {
    if (_initFailed) {
      _joinHeld = false;
      return false;
    }
    if (!_joinHeld) return false;
    _joinHeld = false;
    if (joined || joinInFlight) return false;
    if (initCompleted) {
      // Prepared connection released by Accept: init already
      // completed during the ring, so this join is the real
      // one and pre-init attempts never latch it shut.
      if (_longStopUsed || attempts >= maxAttempts) attempts = 0;
      return _tryStartJoin();
    }
    if (_heldLongStopExpired) {
      _longStopUsed = true;
      return _tryStartJoin();
    }
    return false;
  }

  bool onInitCompleted() {
    if (_initFailed) return false;
    final firstSignal = !initCompleted;
    initCompleted = true;
    if (_joinHeld) return false;
    if (joined || joinInFlight) return false;
    _retryArmed = false;
    if (firstSignal && _longStopUsed) {
      // Attempts spent joining before init was ready do not count
      // against the real signal.
      attempts = 0;
    }
    return _tryStartJoin();
  }

  /// Long-stop timer fired ([longStopDelay] after init) and
  /// initCompleted still has not arrived. Allows exactly one
  /// pre-init join attempt; every later call returns false, so
  /// there is no periodic rejoin spam. Retries after that attempt
  /// happen only through explicit failure or the stall rule.
  bool onLongStopTimeout() {
    if (_initFailed) return false;
    if (_joinHeld) {
      // Never join a ringing call. Remember the window expired
      // so Accept joins at once instead of waiting again.
      _heldLongStopExpired = true;
      return false;
    }
    if (initCompleted || _longStopUsed) return false;
    _longStopUsed = true;
    return _tryStartJoin();
  }

  bool _tryStartJoin() {
    if (joined || joinInFlight || attempts >= maxAttempts) return false;
    joinInFlight = true;
    attempts++;
    return true;
  }

  /// A join attempt failed explicitly. Returns true when one
  /// backoff retry is allowed (caller waits [retryDelay], then
  /// calls [onRetry]).
  bool onJoinFailed() {
    joinInFlight = false;
    if (joined) return false;
    _retryArmed = attempts < maxAttempts;
    return _retryArmed;
  }

  /// Backoff timer fired after an explicit failure. Only ever
  /// joins when a failure armed it: a stray retry tick before
  /// init-completed (or any attempt) joins nothing.
  bool onRetry() {
    if (!_retryArmed || _joinHeld || initFailed) return false;
    _retryArmed = false;
    return _tryStartJoin();
  }

  /// A join attempt produced neither success nor failure within
  /// [stallDelay]. Returns true exactly once, for the single
  /// stall retry; the caller joins immediately. A second stall
  /// returns false and no further join is attempted from here.
  bool onJoinStalled() {
    if (!joinInFlight || joined || _stallRetryUsed ||
        _joinHeld || initFailed) return false;
    _stallRetryUsed = true;
    joinInFlight = false;
    return _tryStartJoin();
  }

  /// Join succeeded. Idempotent: the SDK can report it through both
  /// the joinRoom callback and the room listener.
  bool onJoined() {
    joinInFlight = false;
    if (joined) return false;
    joined = true;
    return true;
  }
}
