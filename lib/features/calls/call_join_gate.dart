/// Join sequencing for realtimekit_core (root cause of silent calls,
/// 2026-12-27).
///
/// The SDK's Dart `init()` invokes its `onSuccess` callback as soon as
/// the native `init` method-channel call returns, which is BEFORE the
/// native client has finished initialising: the reliable signal is
/// `RtkMeetingRoomEventListener.onMeetingInitCompleted`. Joining from
/// `init(onSuccess:)` therefore calls `joinRoom()` on a client that is
/// not ready, the join fails or is dropped, and a join-once guard then
/// blocks the real join when init does complete. The phone never
/// enters the room, so it publishes no audio/video and receives none:
/// silence at both ends, on voice and video, against mobile and PWA.
///
/// This gate is the single decision point: join only after init
/// completed (or a long fallback timeout, in case the listener never
/// fires), exactly once per attempt, with bounded retries when a join
/// attempt fails instead of latching shut forever.
class CallJoinGate {
  CallJoinGate({this.maxAttempts = 3});

  final int maxAttempts;
  bool initCallbackFired = false;
  bool initCompleted = false;
  bool joinInFlight = false;
  bool joined = false;
  int attempts = 0;

  /// `init(onSuccess:)` fired. This must NEVER trigger a join.
  void onInitCallback() {
    initCallbackFired = true;
  }

  /// `onMeetingInitCompleted` fired. Returns true when the caller
  /// should call `joinRoom()` now.
  bool onInitCompleted() {
    initCompleted = true;
    return _tryStartJoin();
  }

  /// Long-stop fallback: init callback fired but the completed
  /// listener never arrived. After a generous wait the native client
  /// is either ready or dead; one join attempt is safe because a
  /// failure re-opens the gate for the real init-completed signal.
  bool onFallbackTimeout() {
    if (!initCallbackFired || initCompleted) return false;
    return _tryStartJoin();
  }

  bool _tryStartJoin() {
    if (joined || joinInFlight || attempts >= maxAttempts) return false;
    joinInFlight = true;
    attempts++;
    return true;
  }

  /// A join attempt failed. Returns true when a retry is allowed
  /// (init already completed and attempts remain); when init has not
  /// completed yet the gate simply re-opens so the init-completed
  /// signal can start the real join.
  bool onJoinFailed() {
    joinInFlight = false;
    if (joined) return false;
    if (!initCompleted) return false;
    return attempts < maxAttempts;
  }

  /// Retry timer fired after a failed attempt.
  bool onRetry() {
    if (!initCompleted) return false;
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
