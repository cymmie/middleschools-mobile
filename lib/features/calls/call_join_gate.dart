/// Join sequencing for realtimekit_core (root causes of silent
/// calls, 2026-12-27 and 2026-12-29).
///
/// 2026-12-27: the SDK's Dart `init()` onSuccess fires before native
/// init completes, so joining from it joins too early and the join
/// is dropped. Join on `onMeetingInitCompleted`.
///
/// 2026-12-29: realtimekit_core 0.1.6's Dart wrapper never forwards
/// or invokes init's onSuccess/onError at all, so a fallback timer
/// armed inside onSuccess never arms, and if the init-completed
/// listener event is lost (native singleton cleanup race on repeat
/// calls in one app session) join is never attempted: receiver stuck
/// Connecting, caller ringback forever, camera never on. So the
/// fallback is armed unconditionally at init call time and retries
/// joinRoom() every couple of seconds until joined or the connect
/// timeout, including reopening a join attempt that produced
/// neither success nor failure (stalled).
class CallJoinGate {
  CallJoinGate({this.maxAttempts = 12});

  final int maxAttempts;
  bool initCallbackFired = false;
  bool initCompleted = false;
  bool joinInFlight = false;
  bool joined = false;
  int attempts = 0;

  /// `init(onSuccess:)` fired. This must NEVER trigger a join.
  /// (In 0.1.6 it never fires at all; kept for SDK upgrades.)
  void onInitCallback() {
    initCallbackFired = true;
  }

  /// `onMeetingInitCompleted` fired. Returns true when the caller
  /// should call `joinRoom()` now.
  bool onInitCompleted() {
    initCompleted = true;
    return _tryStartJoin();
  }

  /// Periodic fallback tick, armed unconditionally when init() is
  /// called (never inside the dead onSuccess). Retries the join
  /// until joined or attempts run out; an early join that fails
  /// because native init was not ready just reopens the gate.
  bool onFallbackTimeout() {
    if (initCompleted) return false;
    return _tryStartJoin();
  }

  bool _tryStartJoin() {
    if (joined || joinInFlight || attempts >= maxAttempts) return false;
    joinInFlight = true;
    attempts++;
    return true;
  }

  /// A join attempt failed. Returns true when a retry is allowed,
  /// whether or not init-completed ever arrived.
  bool onJoinFailed() {
    joinInFlight = false;
    if (joined) return false;
    return attempts < maxAttempts;
  }

  /// Retry timer fired after a failed attempt.
  bool onRetry() => _tryStartJoin();

  /// A join attempt produced neither success nor failure within
  /// the stall window (lost native callback). Reopen so the
  /// periodic fallback can try again instead of latching shut.
  bool onJoinStalled() {
    if (!joinInFlight || joined) return false;
    joinInFlight = false;
    return attempts < maxAttempts;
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
