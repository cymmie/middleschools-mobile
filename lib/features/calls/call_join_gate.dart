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
  static const Duration longStopDelay = Duration(seconds: 10);

  /// How long a join may produce neither success nor failure
  /// before its one stall retry.
  static const Duration stallDelay = Duration(seconds: 12);

  bool initCallbackFired = false;
  bool initCompleted = false;
  bool joinInFlight = false;
  bool joined = false;
  int attempts = 0;
  bool _longStopUsed = false;
  bool _stallRetryUsed = false;
  bool _retryArmed = false;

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
  bool onInitCompleted() {
    final firstSignal = !initCompleted;
    initCompleted = true;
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
    if (!_retryArmed) return false;
    _retryArmed = false;
    return _tryStartJoin();
  }

  /// A join attempt produced neither success nor failure within
  /// [stallDelay]. Returns true exactly once, for the single
  /// stall retry; the caller joins immediately. A second stall
  /// returns false and no further join is attempted from here.
  bool onJoinStalled() {
    if (!joinInFlight || joined || _stallRetryUsed) return false;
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
