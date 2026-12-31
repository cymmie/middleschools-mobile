import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_join_gate.dart';
import 'package:middleschools/features/calls/call_logic.dart';

String read(String f) => File(f).readAsStringSync();

void main() {
  group('fully clean native listeners', () {
    test('all eleven channels cleaned sequentially in order',
        () async {
      final order = <String>[];
      var active = 0;
      var maxActive = 0;
      Future<void> Function() clean(String name) => () async {
            active++;
            maxActive = active > maxActive ? active : maxActive;
            await Future<void>.delayed(
                const Duration(milliseconds: 2));
            order.add(name);
            active--;
          };
      const names = [
        'room', 'waitingRoom', 'participants', 'polls',
        'recording', 'stage', 'self', 'chat', 'data',
        'livestream', 'plugins',
      ];
      final failed = await cleanAllListenerChannels(
          [for (final n in names) (n, clean(n))]);
      expect(failed, isEmpty);
      expect(order, names);
      expect(maxActive, 1,
          reason: 'clean is serialized, never parallel');
    });

    test('one channel throwing never skips the rest', () async {
      final done = <String>[];
      final failed = await cleanAllListenerChannels([
        ('room', () async => throw StateError('late sub')),
        ('participants', () async => done.add('participants')),
        ('self', () async => done.add('self')),
      ], passes: 1);
      expect(done, ['participants', 'self']);
      expect(failed, ['room']);
    });

    test('failed channel retries on next pass and recovers',
        () async {
      var roomTries = 0;
      final failed = await cleanAllListenerChannels([
        ('room', () async {
          roomTries++;
          if (roomTries == 1) throw StateError('not yet');
        }),
        ('self', () async {}),
      ], passDelay: const Duration(milliseconds: 1));
      expect(failed, isEmpty);
      expect(roomTries, 2);
    });

    test('hanging channel is bounded and reported, rest clean',
        () async {
      final done = <String>[];
      final sw = Stopwatch()..start();
      final failed = await cleanAllListenerChannels([
        ('room', () => Future<void>.delayed(
            const Duration(seconds: 5))),
        ('self', () async => done.add('self')),
      ],
          passes: 1,
          attemptTimeout: const Duration(milliseconds: 30));
      sw.stop();
      expect(done, ['self']);
      expect(failed, ['room']);
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });

    test('adapter cleans every SDK channel, never release()',
        () {
      final adapter = read('lib/features/calls/call_adapter.dart');
      for (final channel in [
        'cleanNativeMeetingRoomEventListener',
        'cleanNativeWaitingRoomListener',
        'cleanNativeParticipantsEventListener',
        'cleanNativePollListener',
        'cleanNativeRecordingListener',
        'cleanNativeStageEventListener',
        'cleanNativeSelfParticipantEventListener',
        'cleanNativeChatListener',
        'cleanNativeDataUpdateListener',
        'cleanNativeLivestreamListener',
        'cleanNativePluginsEventListener',
      ]) {
        expect(adapter, contains(channel), reason: channel);
      }
      expect(adapter, contains('cleanAllListenerChannels'));
      expect(adapter.contains('.release()'), isFalse);
    });
  });

  group('serialize teardown, re-register before next init', () {
    test('next init work waits for previous teardown clean',
        () async {
      final order = <String>[];
      final teardown = chainTeardown(null, () async {
        await Future<void>.delayed(
            const Duration(milliseconds: 20));
        order.add('leave+clean');
      });
      final nextInit = chainTeardown(teardown, () async {
        order.add('init');
      });
      await nextInit;
      expect(order, ['leave+clean', 'init']);
    });

    test('rapid second teardown chains, never overwrites',
        () async {
      final order = <String>[];
      final first = chainTeardown(null, () async {
        await Future<void>.delayed(
            const Duration(milliseconds: 20));
        order.add('first');
      });
      final second =
          chainTeardown(first, () async => order.add('second'));
      await second;
      expect(order, ['first', 'second']);
    });

    test('screen wiring: leave, full clean, wait, add, init',
        () {
      final src = read('lib/features/calls/call_screen.dart');
      // Dispose leaves, then cleans inside serialized teardown.
      expect(src, contains('m.leaveRoom(onSuccess:finish'));
      expect(src,
          contains('await CallSdkAdapter.cleanNativeListeners(m)'));
      expect(src, contains('_teardown=chainTeardown(prev'));
      // Next join waits for teardown before creating/initing.
      final waitAt = src.indexOf('await _teardown?.timeout');
      final createAt = src.indexOf('final m=RealtimekitClient();');
      final addAt = src.indexOf('m.addMeetingRoomEventListener');
      final initAt = src.indexOf('m.init(');
      expect(waitAt, greaterThan(-1));
      expect(waitAt, lessThan(createAt));
      expect(createAt, lessThan(addAt));
      expect(addAt, lessThan(initAt),
          reason: 'Dart listeners re-registered before init, '
              'native listeners re-registered by init itself '
              'after the full clean reset every flag');
      expect(src.contains('m.release()'), isFalse);
      // Stale cached listener from a disposed call cannot join.
      expect(src, contains('if(_disposed || ended) return;'));
      expect(src, contains('_disposed=true; ended=true;'));
    });
  });

  group('prepare during ringing, Accept releases prepared', () {
    test('init completes while held: no join until Accept',
        () {
      final g = CallJoinGate()..holdJoin();
      expect(g.onInitCompleted(), isFalse,
          reason: 'ringing call never joins before Accept');
      expect(g.joinInFlight, isFalse);
      expect(g.releaseJoinHold(), isTrue,
          reason: 'Accept releases the prepared connection');
      expect(g.attempts, 1);
    });

    test('long-stop expires while ringing: Accept joins at once',
        () {
      final g = CallJoinGate()..holdJoin();
      expect(g.onLongStopTimeout(), isFalse);
      expect(g.releaseJoinHold(), isTrue);
    });

    test('Accept before init completes: completion joins', () {
      final g = CallJoinGate()..holdJoin();
      expect(g.releaseJoinHold(), isFalse);
      expect(g.onInitCompleted(), isTrue);
    });

    test('prepared release never latched by spent attempts', () {
      final g = CallJoinGate()..holdJoin();
      g.onInitCompleted();
      g.attempts = g.maxAttempts;
      expect(g.releaseJoinHold(), isTrue);
    });

    test('failed prepare cannot release; fallback resets gate',
        () {
      final g = CallJoinGate()..holdJoin();
      g.markInitFailed();
      expect(g.releaseJoinHold(), isFalse);
      g.reset();
      expect(g.joinHeld, isFalse);
      expect(g.initFailed, isFalse);
      expect(g.onInitCompleted(), isTrue,
          reason: 'fresh fallback init joins normally');
    });

    test('screen wiring: prepare holds, Accept releases', () {
      final src = read('lib/features/calls/call_screen.dart');
      expect(src, contains('_prepareFuture=prepareIncoming();'));
      expect(src, contains("postJson('/api/call/prepare'"));
      final holdAt = src.indexOf('joinGate.holdJoin();');
      final joinAt =
          src.indexOf('await joinWithToken(token,prepared:true);');
      expect(holdAt, greaterThan(-1));
      expect(holdAt, lessThan(joinAt),
          reason: 'join held before prepared init starts');
      // Prepared init publishes nothing before Accept.
      expect(src, contains('enableAudio:prepared ? false'));
      expect(src, contains('enableVideo:prepared ? false'));
      // Accept awaits in-flight prepare, then releases it
      // instead of starting token/init again.
      expect(src, contains('await _prepareFuture!'));
      expect(src, contains('joinGate.releaseJoinHold()'));
      expect(src, contains("joinRoom(via:'accept-prepared')"));
    });
  });
}
