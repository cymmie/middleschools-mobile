import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_screen.dart';

String read(String p) => File(p).readAsStringSync();

void main() {
  test('permission warning only on native denial, never SDK flag', () {
    expect(callPermissionWarn(nativeGranted: true), isFalse);
    expect(callPermissionWarn(nativeGranted: null), isFalse);
    expect(callPermissionWarn(nativeGranted: false), isTrue);
    final src = read('lib/features/calls/call_screen.dart');
    expect(src.contains('isMicrophonePermissionGranted'), isFalse);
    expect(src.contains('isCameraPermissionGranted'), isFalse);
    expect(src, contains('nativeMicGranted=mic'));
  });
  test('publish enforcement runs past 2s until tracks enabled', () {
    expect(callPublishRetryMs.first, 800);
    expect(callPublishRetryMs.last, greaterThanOrEqualTo(30000));
    for (var i = 1; i < callPublishRetryMs.length; i++) {
      expect(callPublishRetryMs[i], greaterThan(callPublishRetryMs[i - 1]));
    }
    final src = read('lib/features/calls/call_screen.dart');
    expect(src, contains('for(final ms in callPublishRetryMs)'));
  });
  test('remote video rebinds after track arrival', () {
    expect(callRemoteRebindMs.length, greaterThanOrEqualTo(3));
    expect(callRemoteVideoKey('a', true, 0),
        isNot(callRemoteVideoKey('a', true, 1)));
    final src = read('lib/features/calls/call_screen.dart');
    expect(src, contains('scheduleRemoteRebind(p.id)'));
    expect(src, contains('remoteEpochs[participantId]'));
  });
  test('timer waits for peer, bounded fallback', () {
    expect(callTimerReady(joined: true, peerPresent: false, joinedForMs: 1000),
        isFalse);
    expect(callTimerReady(joined: true, peerPresent: true, joinedForMs: 1000),
        isTrue);
    expect(
        callTimerReady(joined: true, peerPresent: false, joinedForMs: 13000),
        isTrue);
    expect(callTimerReady(joined: false, peerPresent: true, joinedForMs: 0),
        isFalse);
  });
  test('caller receiver colour on live screen', () {
    final src = read('lib/features/calls/call_screen.dart');
    expect(src, contains('color:callNameColor(widget.peerName)'));
    expect(callNameColor('Nathan'), callNameColor('Nathan'));
  });
  test('version v0.3.50+53 and workflow includes this test', () {
    expect(read('pubspec.yaml'), contains('version: 0.3.50+53'));
    expect(read('lib/host/app.dart'), contains('v0.3.50'));
    final wf = read('.github/workflows/build.yml');
    expect(wf, contains('v0.3.50'));
    expect(wf, contains('test/call_media_delay_test.dart'));
    expect(wf, contains('--no-tree-shake-icons'));
  });
}
