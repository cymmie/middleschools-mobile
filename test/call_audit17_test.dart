import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_adapter.dart';
import 'package:middleschools/features/calls/call_logic.dart';

String read(String f) => File(f).readAsStringSync();

void main() {
  group('audit17 behaviour', () {
    test('1 adapter isolates SDK baseDomain quirk', () {
      expect(CallSdkAdapter.baseDomain, 'realtime.cloudflare.com');
      final info = CallSdkAdapter.meetingInfo(
          token: 't', enableAudio: true, enableVideo: false,
          displayName: 'Zenas');
      expect(info.baseDomain, 'realtime.cloudflare.com');
      expect(info.enableAudio, isTrue);
      expect(info.enableVideo, isFalse);
    });
    test('2 reconnect decisions', () {
      expect(reconnectAction('disconnected', false), 'reconnecting');
      expect(reconnectAction('reconnecting', false), 'reconnecting');
      expect(reconnectAction('connected', false), 'reconnected');
      expect(reconnectAction('failed', false), 'failed');
      expect(reconnectAction('connected', true), 'failed');
      expect(reconnectAction('unknown', false), 'none');
    });
    test('6 outgoing permission gate', () {
      expect(outgoingPermissionGate(mic: false, camera: true, video: true),
          'abort');
      expect(outgoingPermissionGate(mic: true, camera: false, video: true),
          'voice');
      expect(outgoingPermissionGate(mic: true, camera: false, video: false),
          'go');
      expect(outgoingPermissionGate(mic: null, camera: null, video: true),
          'go');
    });
    test('9 poll terminal closes incoming unanswered only', () {
      expect(pollShouldClose(status: 'declined', endedAt: false,
          answered: false), isTrue);
      expect(pollShouldClose(status: 'no_answer', endedAt: false,
          answered: false), isTrue);
      expect(pollShouldClose(status: 'declined', endedAt: false,
          answered: true), isFalse);
      expect(pollShouldClose(status: 'answered', endedAt: true,
          answered: true), isTrue);
      expect(pollShouldClose(status: 'ringing', endedAt: false,
          answered: false), isFalse);
    });
    test('10 serial queue runs in order, error does not jam', () async {
      final q = SerialQueue();
      final order = <int>[];
      final a = q.run(() async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        order.add(1);
      });
      final b = q.run(() async => order.add(2));
      final c = q.run(() async => throw StateError('x'));
      final d = q.run(() async => order.add(3));
      await Future.wait([a, b, d]);
      await expectLater(c, throwsStateError);
      expect(order, [1, 2, 3]);
    });
    test('8 teardown chaining waits for previous', () async {
      final order = <String>[];
      final prev = Future<void>.delayed(
          const Duration(milliseconds: 20), () => order.add('prev'));
      await chainTeardown(prev, () async => order.add('next'));
      expect(order, ['prev', 'next']);
      await chainTeardown(null, () async => order.add('solo'));
      expect(order.last, 'solo');
    });
    test('11 stable self video key', () {
      expect(selfVideoKey(3, 0), 'self-video-3-0');
      expect(selfVideoKey(3, 0), selfVideoKey(3, 0));
      expect(selfVideoKey(3, 1), isNot(selfVideoKey(3, 0)));
    });
    test('14 reaction key never falls back to name', () {
      expect(reactionKey('', 'me1'), isNull);
      expect(reactionKey('me1', 'me1'), 'me');
      expect(reactionKey('peer1', 'me1'), 'peer1');
    });
    test('16/17 cancelled registry expiry and bound', () {
      final r = CancelledMeetings();
      r.remember('m1', 1000);
      expect(r.isCancelled('m1', 2000), isTrue);
      expect(r.isCancelled('m1', 1000 + CancelledMeetings.ttlMs + 1),
          isFalse);
      for (var i = 0; i < 30; i++) {
        r.remember('x$i', 5000 + i);
      }
      expect(r.length, CancelledMeetings.maxEntries);
      expect(r.isCancelled('x29', 6000), isTrue);
      expect(r.isCancelled('x0', 6000), isFalse);
    });
    test('16 emit cancel is an event and retriggers', () async {
      final seen = <String>[];
      final sub = callCancelledEvents.listen(seen.add);
      emitCallCancelled('meet-9');
      emitCallCancelled('meet-9');
      await Future<void>.delayed(Duration.zero);
      expect(seen, ['meet-9', 'meet-9']);
      expect(callCancelledMeetingId.value, 'meet-9');
      await sub.cancel();
    });
  });

  group('audit17 wiring', () {
    final screen = read('lib/features/calls/call_screen.dart');
    final push = read('lib/host/push_calls.dart');
    final main = read(
        'android/app/src/main/kotlin/com/middleschools/app/MainActivity.kt');
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    test('2 socket/leave/ended listeners wired', () {
      expect(screen, contains('onSocketConnectionUpdate'));
      expect(screen, contains('onMeetingRoomLeaveCompleted'));
      expect(screen, contains('Reconnecting...'));
    });
    test('3 foreground service manifest and native', () {
      expect(manifest, contains('FOREGROUND_SERVICE_MICROPHONE'));
      expect(manifest, contains('FOREGROUND_SERVICE_CAMERA'));
      expect(manifest, contains('CallForegroundService'));
      expect(manifest, contains('showWhenLocked'));
      expect(manifest, contains('turnScreenOn'));
      expect(main, contains('class CallForegroundService'));
      expect(screen, contains('startCallService'));
      expect(screen, contains('stopCallService'));
    });
    test('5 ringing id clears on dispose not minimise', () {
      expect(push, contains('onCallEnded'));
      expect(screen, contains('widget.onCallEnded?.call()'));
      final wc = push.substring(push.indexOf(').whenComplete'));
      expect(wc.substring(0, 120), isNot(contains('_ringingId = null')));
    });
    test('6 permissions before call start POST', () {
      final start = screen.substring(screen.indexOf('Future<void> start()'));
      expect(start.indexOf('requestCallPermissions'),
          lessThan(start.indexOf("/api/call/start")));
    });
    test('7 fallback cleanup serialized into teardown', () {
      expect(screen, contains('chainTeardown(_teardown'));
      expect(screen, contains('cleanup.timeout'));
    });
    test('12 bluetooth runtime permission', () {
      expect(main, contains('BLUETOOTH_CONNECT'));
      expect(main, contains('bluetoothGranted()'));
    });
    test('13 vibrator manager, partial wakelock, audio focus', () {
      expect(main, contains('VibratorManager'));
      expect(main, contains('PARTIAL_WAKE_LOCK'));
      expect(main, contains('USAGE_VOICE_COMMUNICATION_SIGNALLING'));
      expect(main, isNot(contains('SCREEN_BRIGHT_WAKE_LOCK')));
    });
    test('17 cancelled persisted and checked before ring', () {
      expect(push, contains('ms_cancelled_calls'));
      expect(push, contains('meetingWasCancelled'));
      expect(push, contains('rememberCancelledMeeting'));
    });
    test('version v0.3.56+59 and workflow includes this test', () {
      expect(read('pubspec.yaml'), contains('version: 0.3.56+59'));
      expect(read('.github/workflows/build.yml'),
          contains('test/call_audit17_test.dart'));
      expect(read('.github/workflows/build.yml'),
          contains('--no-tree-shake-icons'));
    });
  });
}
