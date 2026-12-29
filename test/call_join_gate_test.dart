import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_join_gate.dart';

// Regression test for silent calls (2026-12-27): joining from the
// SDK init() onSuccess callback joins before native init completes,
// the join is dropped, and the old join-once guard blocked the real
// join, so the phone never entered the room (no audio/video either
// way). The gate must only join after init completed.
void main() {
  test('init onSuccess alone never joins', () {
    final gate = CallJoinGate();
    gate.onInitCallback();
    expect(gate.joinInFlight, isFalse);
    expect(gate.attempts, 0);
  });

  test('join starts once on init completed, after init callback', () {
    final gate = CallJoinGate();
    gate.onInitCallback();
    expect(gate.onInitCompleted(), isTrue);
    expect(gate.onInitCompleted(), isFalse);
    expect(gate.attempts, 1);
  });

  test('early join failure re-opens gate for init completed', () {
    final gate = CallJoinGate();
    gate.onInitCallback();
    // Fallback timeout joins, fails because init was not ready.
    expect(gate.onFallbackTimeout(), isTrue);
    expect(gate.onJoinFailed(), isTrue);
    // The real signal can still join: not latched shut.
    expect(gate.onInitCompleted(), isTrue);
    expect(gate.onJoined(), isTrue);
    expect(gate.onJoined(), isFalse);
  });

  test('join failures retry a bounded number of times', () {
    final gate = CallJoinGate(maxAttempts: 3);
    gate.onInitCallback();
    expect(gate.onInitCompleted(), isTrue);
    expect(gate.onJoinFailed(), isTrue);
    expect(gate.onRetry(), isTrue);
    expect(gate.onJoinFailed(), isTrue);
    expect(gate.onRetry(), isTrue);
    expect(gate.onJoinFailed(), isFalse);
    expect(gate.onRetry(), isFalse);
    expect(gate.attempts, 3);
  });

  test('fallback joins even when init callbacks never fire', () {
    // 2026-12-29: realtimekit_core 0.1.6 never invokes init
    // onSuccess, and init-completed can be lost on repeat calls.
    // The unconditional fallback must still attempt the join.
    final gate = CallJoinGate();
    expect(gate.onFallbackTimeout(), isTrue);
    expect(gate.attempts, 1);
  });

  test('stalled join reopens for the periodic fallback', () {
    final gate = CallJoinGate();
    expect(gate.onFallbackTimeout(), isTrue);
    expect(gate.onFallbackTimeout(), isFalse);
    expect(gate.onJoinStalled(), isTrue);
    expect(gate.onRetry(), isTrue);
    expect(gate.onJoined(), isTrue);
    expect(gate.onJoinStalled(), isFalse);
  });
}
