// v0.3.55 call audit fixes, tested by behaviour: pure decisions
// and the join gate are exercised directly, not by searching
// source text (the audit showed string tests pass over bugs).
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_join_gate.dart';
import 'package:middleschools/features/calls/call_logic.dart';
import 'package:middleschools/host/api_client.dart';

void main() {
  group('speaker verification (critical 1)', () {
    test('timeout with wrong selected device is NOT verified', () {
      expect(
          speakerRouteVerified(
              setCompleted: false,
              selectedType: 'earpiece',
              wantType: 'speaker'),
          isFalse);
    });
    test('timeout with matching selected device verifies', () {
      expect(
          speakerRouteVerified(
              setCompleted: false,
              selectedType: 'speaker',
              wantType: 'speaker'),
          isTrue);
    });
    test('genuine completion verifies; unknown selection does not',
        () {
      expect(
          speakerRouteVerified(
              setCompleted: true,
              selectedType: null,
              wantType: 'speaker'),
          isTrue);
      expect(
          speakerRouteVerified(
              setCompleted: false,
              selectedType: null,
              wantType: 'speaker'),
          isFalse);
    });
  });

  group('outgoing cancel during start (critical 2)', () {
    test('ended or unmounted aborts, live call proceeds', () {
      expect(outgoingStartShouldAbort(ended: true, mounted: true),
          isTrue);
      expect(outgoingStartShouldAbort(ended: false, mounted: false),
          isTrue);
      expect(outgoingStartShouldAbort(ended: false, mounted: true),
          isFalse);
    });
  });

  group('prepare/accept gate (critical 3)', () {
    test('held join releases on accept after init completed', () {
      final g = CallJoinGate();
      g.holdJoin();
      expect(g.onInitCompleted(), isFalse);
      expect(g.releaseJoinHold(), isTrue);
      expect(g.attempts, 1);
    });
    test('init failure while held blocks every join path', () {
      final g = CallJoinGate();
      g.holdJoin();
      g.markInitFailed();
      expect(g.releaseJoinHold(), isFalse);
      expect(g.onInitCompleted(), isFalse);
      expect(g.onLongStopTimeout(), isFalse);
      expect(g.attempts, 0);
    });
    test('reset after failed pre-connect joins fresh', () {
      final g = CallJoinGate();
      g.holdJoin();
      g.markInitFailed();
      g.reset();
      expect(g.joinHeld, isFalse);
      expect(g.initFailed, isFalse);
      expect(g.onInitCompleted(), isTrue);
    });
    test('long-stop expiry during ring joins at accept', () {
      final g = CallJoinGate();
      g.holdJoin();
      expect(g.onLongStopTimeout(), isFalse);
      expect(g.releaseJoinHold(), isTrue);
    });
  });

  group('remote snapshot merge (critical 4, medium flags)', () {
    test('fresh listener video survives a stale snapshot', () {
      final m = mergeRemoteFlags(
          snapshotAudio: false,
          snapshotVideo: false,
          knownAudio: true,
          knownVideo: true,
          listenerAgeMs: 500);
      expect(m.audio, isTrue);
      expect(m.video, isTrue);
    });
    test('old listener flags clear when snapshot says off', () {
      final m = mergeRemoteFlags(
          snapshotAudio: false,
          snapshotVideo: false,
          knownAudio: true,
          knownVideo: true,
          listenerAgeMs: 10000);
      expect(m.audio, isFalse);
      expect(m.video, isFalse);
    });
    test('snapshot on always wins', () {
      final m = mergeRemoteFlags(
          snapshotAudio: true,
          snapshotVideo: true,
          knownAudio: false,
          knownVideo: false,
          listenerAgeMs: null);
      expect(m.audio, isTrue);
      expect(m.video, isTrue);
    });
    test('retention: fresh join kept, departed peer dropped', () {
      expect(
          shouldRetainRemote(
              inSnapshot: false,
              listenerPresent: true,
              listenerAgeMs: 1000),
          isTrue);
      expect(
          shouldRetainRemote(
              inSnapshot: false,
              listenerPresent: true,
              listenerAgeMs: 60000),
          isFalse);
      expect(
          shouldRetainRemote(
              inSnapshot: false,
              listenerPresent: false,
              listenerAgeMs: 100),
          isFalse);
      expect(
          shouldRetainRemote(
              inSnapshot: true,
              listenerPresent: false,
              listenerAgeMs: null),
          isTrue);
    });
  });

  group('call-cancel kinds (critical 5, medium cancel)', () {
    test('cancel kinds match, ring kind never does', () {
      expect(isCallCancelKind('call_cancelled'), isTrue);
      expect(isCallCancelKind('call-ended'), isTrue);
      expect(isCallCancelKind('call_declined'), isTrue);
      expect(isCallCancelKind('call'), isFalse);
      expect(isCallCancelKind('message'), isFalse);
      expect(isCallCancelKind('call_missed'), isTrue);
    });
  });

  group('terminal status (high)', () {
    test('declined and no_answer are terminal', () {
      expect(isTerminalCallStatus('declined'), isTrue);
      expect(isTerminalCallStatus('no_answer'), isTrue);
      expect(isTerminalCallStatus('ringing'), isFalse);
      expect(isTerminalCallStatus('answered'), isFalse);
    });
  });

  group('toggle video permission (medium)', () {
    test('denied blocks, granted and unknown proceed', () {
      expect(toggleVideoAllowed(false), isFalse);
      expect(toggleVideoAllowed(true), isTrue);
      expect(toggleVideoAllowed(null), isTrue);
    });
  });

  group('add-participant premium (medium)', () {
    test('admin/official and spellings count as premium', () {
      expect(msIsPremiumUser({'isAdmin': true}), isTrue);
      expect(msIsPremiumUser({'role': 'official'}), isTrue);
      expect(msIsPremiumUser({'premiumActive': true}), isTrue);
      expect(
          msIsPremiumUser({
            'verifiedUntil':
                DateTime.now().millisecondsSinceEpoch + 86400000
          }),
          isTrue);
      expect(msIsPremiumUser({'verifiedUntil': 1}), isFalse);
      expect(msIsPremiumUser({}), isFalse);
    });
  });

  group('ringback volume (medium)', () {
    test('silent and vibrate stay silent', () {
      expect(
          ringbackVolumePercent(
              ringerMode: 0, currentVolume: 10, maxVolume: 15),
          0);
      expect(
          ringbackVolumePercent(
              ringerMode: 1, currentVolume: 10, maxVolume: 15),
          0);
    });
    test('normal scales with media volume, capped at 70', () {
      expect(
          ringbackVolumePercent(
              ringerMode: 2, currentVolume: 15, maxVolume: 15),
          70);
      expect(
          ringbackVolumePercent(
              ringerMode: 2, currentVolume: 0, maxVolume: 15),
          0);
      final half = ringbackVolumePercent(
          ringerMode: 2, currentVolume: 7, maxVolume: 14);
      expect(half, inInclusiveRange(30, 40));
    });
  });

  group('stage log batching (medium D1 writes)', () {
    test('ordinary stages collect, joined flushes all at once', () {
      final b = CallLogBatcher();
      expect(b.add('init-started', 'a'), isNull);
      expect(b.add('init-completed', 'b'), isNull);
      expect(b.add('join-attempt', 'c'), isNull);
      expect(b.pendingCount, 3);
      expect(b.add('joined', 'd'), ['a', 'b', 'c', 'd']);
      expect(b.hasPending, isFalse);
    });
    test('failure flushes immediately, cap flushes at 12', () {
      final b = CallLogBatcher();
      b.add('init-started', 'a');
      expect(b.add('failed', 'boom'), ['a', 'boom']);
      final c = CallLogBatcher();
      List<String>? batch;
      for (var i = 0; i < 12; i++) {
        batch = c.add('remote', 'r$i');
      }
      expect(batch, hasLength(12));
      expect(c.flush(), isNull);
    });
  });

  test('version v0.3.56+59 and workflow includes this test', () {
    expect(File('pubspec.yaml').readAsStringSync(),
        contains('version: 0.3.56+59'));
    expect(File('.github/workflows/build.yml').readAsStringSync(),
        contains('test/call_audit_fix_test.dart'));
  });
}
