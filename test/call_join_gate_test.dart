import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_join_gate.dart';

// Regression tests for silent mobile calls (2026-12-27 to
// 2026-12-31): ring, Connecting, no hear/see/camera, while the
// PWA joined the same room with the same token and preset.
// realtimekit_core 0.1.6 drops init onSuccess/onError and
// sometimes never delivers onMeetingInitCompleted on a repeat
// call. The gate must follow the SDK contract (join only after
// init-completed) with bounded escapes, never the old 2s
// periodic rejoin spam that started before init completed.
void main() {
  test('init onSuccess alone never joins', () {
    final gate = CallJoinGate();
    gate.onInitCallback();
    expect(gate.joinInFlight, isFalse);
    expect(gate.attempts, 0);
  });

  test('join starts once on init completed', () {
    final gate = CallJoinGate();
    expect(gate.onInitCompleted(), isTrue);
    expect(gate.onInitCompleted(), isFalse);
    expect(gate.attempts, 1);
    expect(gate.onJoined(), isTrue);
    expect(gate.onJoined(), isFalse);
  });

  test('no join before init completed except one long-stop', () {
    final gate = CallJoinGate();
    // Nothing joins early: no callback, no retry, no stall.
    expect(gate.onRetry(), isFalse);
    expect(gate.onJoinStalled(), isFalse);
    expect(gate.attempts, 0);
    // The single long-stop join after the wait.
    expect(CallJoinGate.longStopDelay, const Duration(seconds: 5));
    expect(gate.onLongStopTimeout(), isTrue);
    expect(gate.attempts, 1);
    // Never a second long-stop, however often the timer asks.
    expect(gate.onLongStopTimeout(), isFalse);
    expect(gate.onLongStopTimeout(), isFalse);
    expect(gate.attempts, 1);
  });

  test('long-stop never fires once init completed', () {
    final gate = CallJoinGate();
    expect(gate.onInitCompleted(), isTrue);
    expect(gate.onJoinFailed(), isTrue);
    expect(gate.onLongStopTimeout(), isFalse);
    expect(gate.attempts, 1);
  });

  test('explicit failures retry max 3 attempts with backoff', () {
    final gate = CallJoinGate();
    expect(gate.onInitCompleted(), isTrue);
    expect(gate.onJoinFailed(), isTrue);
    expect(gate.retryDelay, const Duration(seconds: 1));
    expect(gate.onRetry(), isTrue);
    expect(gate.onJoinFailed(), isTrue);
    expect(gate.retryDelay, const Duration(seconds: 2));
    expect(gate.onRetry(), isTrue);
    expect(gate.onJoinFailed(), isFalse);
    expect(gate.onRetry(), isFalse);
    expect(gate.attempts, 3);
  });

  test('stalled join waits, then exactly one stall retry', () {
    final gate = CallJoinGate();
    expect(CallJoinGate.stallDelay, const Duration(seconds: 5));
    expect(gate.onInitCompleted(), isTrue);
    // First stall: one retry, immediately.
    expect(gate.onJoinStalled(), isTrue);
    expect(gate.attempts, 2);
    expect(gate.joinInFlight, isTrue);
    // Second stall: no more joins from the stall rule.
    expect(gate.onJoinStalled(), isFalse);
    expect(gate.attempts, 2);
  });

  test('stall retry still bounded by max attempts', () {
    final gate = CallJoinGate();
    expect(gate.onInitCompleted(), isTrue);
    expect(gate.onJoinFailed(), isTrue);
    expect(gate.onRetry(), isTrue);
    expect(gate.onJoinFailed(), isTrue);
    expect(gate.onRetry(), isTrue);
    expect(gate.attempts, 3);
    expect(gate.onJoinStalled(), isFalse);
    expect(gate.attempts, 3);
  });

  test('init completed after long-stop failures still joins', () {
    final gate = CallJoinGate();
    // Long-stop path burns all 3 attempts before init is ready.
    expect(gate.onLongStopTimeout(), isTrue);
    expect(gate.onJoinFailed(), isTrue);
    expect(gate.onRetry(), isTrue);
    expect(gate.onJoinFailed(), isTrue);
    expect(gate.onRetry(), isTrue);
    expect(gate.onJoinFailed(), isFalse);
    expect(gate.attempts, 3);
    // The real signal is never latched out by pre-init failures.
    expect(gate.onInitCompleted(), isTrue);
    expect(gate.attempts, 1);
    expect(gate.onJoined(), isTrue);
  });

  test('init completed during long-stop join does not double join',
      () {
    final gate = CallJoinGate();
    expect(gate.onLongStopTimeout(), isTrue);
    expect(gate.onInitCompleted(), isFalse);
    expect(gate.attempts, 1);
    expect(gate.onJoined(), isTrue);
  });

  test('call screen wiring: no periodic rejoin, serialized '
      'teardown, stage logs, self-view', () {
    final src = File('lib/features/calls/call_screen.dart')
        .readAsStringSync();
    // The 2s periodic fallback rejoin is gone for good.
    expect(src.contains('joinFallbackTimer'), isFalse);
    expect(src.contains('onFallbackTimeout'), isFalse);
    // One long-stop timer and one stall timer, gate-owned delays.
    expect(src.contains('Timer(CallJoinGate.longStopDelay'), isTrue);
    expect(src.contains('Timer(CallJoinGate.stallDelay'), isTrue);
    expect(src.contains('joinGate.retryDelay'), isTrue);
    // Teardown: leaveRoom, then awaited native-listener clean
    // (required in 0.1.6 or repeat calls get no events), and
    // release() never (disposes the once-created native client).
    final adapter = File('lib/features/calls/call_adapter.dart')
        .readAsStringSync();
    expect(adapter.contains('cleanNativeMeetingRoomEventListener'),
        isTrue);
    expect(adapter.contains('cleanNativeParticipantsEventListener'),
        isTrue);
    expect(adapter.contains('cleanNativeSelfParticipantEventListener'),
        isTrue);
    expect(src.contains('CallSdkAdapter.cleanNativeListeners(m)'),
        isTrue);
    expect(src.contains('m.release()'), isFalse);
    expect(src.contains('_teardown=chainTeardown'), isTrue);
    expect(src.contains('await _teardown?.timeout'), isTrue);
    // Stage logging with elapsed, existing endpoint.
    for (final stage in [
      'init-started',
      'init-completed',
      'join-attempt',
      'joined',
      'failed',
    ]) {
      expect(src.contains("'$stage'"), isTrue, reason: stage);
    }
    expect(src.contains('elapsedMs='), isTrue);
    expect(src.contains('/api/client-errors'), isTrue);
    // Self-view as soon as meeting exists and video is on,
    // rebound on join; video layout before remote joins.
    expect(src.contains('videoOn && meeting!=null'), isTrue);
    expect(src.contains(
        "ValueKey(selfVideoKey(sessionNo,_selfVideoEpoch))"),
        isTrue);
    expect(src.contains('publishMedia(warnErrors:true)'), isTrue);
  });
}
