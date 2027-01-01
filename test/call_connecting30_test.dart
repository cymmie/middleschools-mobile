import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_join_gate.dart';
import 'package:middleschools/features/calls/call_screen.dart';

String read(String f) => File(f).readAsStringSync();

void main() {
  // Zenas v0.3.47 phone proof: both cameras show, no lag once
  // flowing, but Connecting for over 30s after pick-up. Cause:
  // every media step started serially after Accept.
  group('ringing pre-connect gate', () {
    test('init completes while ringing, join held until Accept', () {
      final g = CallJoinGate()..holdJoin();
      expect(g.onInitCompleted(), isFalse);
      expect(g.joinHeld, isTrue);
      expect(g.attempts, 0);
      expect(g.releaseJoinHold(), isTrue);
      expect(g.joinInFlight, isTrue);
      expect(g.attempts, 1);
    });
    test('long-stop expires while ringing, Accept joins at once', () {
      final g = CallJoinGate()..holdJoin();
      expect(g.onLongStopTimeout(), isFalse);
      expect(g.attempts, 0);
      expect(g.releaseJoinHold(), isTrue);
      expect(g.attempts, 1);
    });
    test('release while init still in flight waits for completion', () {
      final g = CallJoinGate()..holdJoin();
      expect(g.releaseJoinHold(), isFalse);
      expect(g.onInitCompleted(), isTrue);
    });
    test('delays bounded short, no 10s/12s dead waits', () {
      expect(CallJoinGate.longStopDelay, const Duration(seconds: 5));
      expect(CallJoinGate.stallDelay, const Duration(seconds: 5));
    });
    test('timer fallback 3s, peer present immediate', () {
      expect(callTimerReady(joined: true, peerPresent: true, joinedForMs: 0),
          isTrue);
      expect(
          callTimerReady(joined: true, peerPresent: false, joinedForMs: 3000),
          isFalse);
      expect(
          callTimerReady(joined: true, peerPresent: false, joinedForMs: 3001),
          isTrue);
    });
  });

  group('source wiring', () {
    final src = read('lib/features/calls/call_screen.dart');
    test('prepare runs while ringing, media off, join held', () {
      expect(src, contains('_prepareFuture=prepareIncoming();'));
      expect(src, contains("postJson('/api/call/prepare'"));
      expect(src, contains('joinGate.holdJoin();'));
      expect(src, contains('enableAudio:prepared ? false : wantAudio'));
      expect(src, contains('enableVideo:prepared ? false : wantVideo'));
      expect(src, contains('checkCallPermissions'));
    });
    test('accept joins prepared room, answered marked in parallel', () {
      expect(src, contains("joinRoom(via:'accept-prepared')"));
      expect(src, contains('joinGate.releaseJoinHold()'));
      expect(src, contains('acceptToJoinedMs='));
    });
    test('joined signal audio-confirm, short force, 1s poll', () {
      expect(src, contains('if(!force && !audioReady) return;'));
      expect(src, contains('Duration(milliseconds:2500)'));
      expect(src, contains('Duration(milliseconds:3500)'));
      expect(src, contains('Timer.periodic(const Duration(seconds:1)'));
      expect(src, isNot(contains('Duration(seconds:13)')));
      expect(src, isNot(contains('joinedForMs>12000')));
    });
    test('version v0.3.54+57 and workflow includes this test', () {
      expect(read('pubspec.yaml'), contains('version: 0.3.54+57'));
      expect(read('.github/workflows/build.yml'),
          contains('test/call_connecting30_test.dart'));
      expect(read('.github/workflows/build.yml'), contains('v0.3.54'));
    });
  });
}
