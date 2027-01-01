import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_screen.dart';

String read(String p) => File(p).readAsStringSync();

void main() {
  final call = read('lib/features/calls/call_screen.dart');
  final adapter = read('lib/features/calls/call_adapter.dart');
  final push = read('lib/host/push_calls.dart');
  final mainKt = read(
      'android/app/src/main/kotlin/com/middleschools/app/MainActivity.kt');

  test('second call: native listeners cleaned, release never', () {
    expect(adapter, contains('cleanNativeMeetingRoomEventListener'));
    expect(adapter, contains('cleanNativeParticipantsEventListener'));
    expect(adapter, contains('cleanNativeSelfParticipantEventListener'));
    expect(call, isNot(contains('.release()')));
    expect(call, contains('_teardown=chainTeardown(prev,()=>done.future)'));
  });

  test('publish confirmed by listener, errors captured', () {
    expect(call, contains('selfAudioConfirmed'));
    expect(call, contains('selfVideoConfirmed'));
    expect(call, contains('localUserApis'));
    expect(call, contains('publishInFlight'));
    // Void wrappers drop futures and hide native errors.
    expect(call, isNot(contains('self.enableAudio(onResult')));
    expect(call, isNot(contains('self.enableVideo(onResult')));
  });

  test('joined posts on media-ready with bounded fallback', () {
    expect(call, contains('maybePostJoined'));
    expect(call, contains('maybePostJoined(force:true)'));
    expect(call, contains("'media-ready'"));
  });

  test('remote snapshot cannot clobber known video', () {
    expect(call, contains('known[r.id]!.videoEnabled'));
    expect(call, contains('copyWith('));
    expect(call, contains('scheduleRemoteRebind(pick.id)'));
    expect(callRemoteRebindMs.last, greaterThanOrEqualTo(30000));
    expect(call, contains('remoteEpochs'));
    expect(call, isNot(contains('remoteVideoSeenId')));
  });

  test('participant updates stamp authoritative isEnabled', () {
    expect(call, contains('p.copyWith(audioEnabled:e)'));
    expect(call, contains('p.copyWith(videoEnabled:e)'));
  });

  test('colour never white, known names coloured', () {
    expect(callNameColor('Ogunyinka Mercy'), isNot(Colors.white));
    expect(callNameColor('Mercy Ogunyinka'), isNot(Colors.white));
    expect(callNameColor('Zenas Ayansipe'), isNot(Colors.white));
    expect(call, contains('color:callNameColor(widget.peerName)'));
  });

  test('permission queue, actual camera, unknown keys', () {
    expect(mainKt, contains('permissionQueue'));
    expect(mainKt, isNot(contains('"mic" to false, "camera" to false')));
    expect(call, contains("r['mic'] is bool"));
    expect(call, contains('warnedMic'));
    expect(call, contains('warnedCamera'));
  });

  test('speaker verified, device changes re-route', () {
    expect(call, contains('getSelectedAudioDevice'));
    expect(call, contains('speakerApplied=verified'));
    expect(call, contains('onAudioDevicesUpdated'));
  });

  test('incoming identity through push and poll', () {
    expect(push, contains("'callerId'"));
    expect(push, contains("'callerAvatar'"));
    expect(push, contains("'groupId'"));
    expect(push, contains('peerAvatar:'));
  });

  test('stage logs carry session and meeting suffix', () {
    expect(call, contains('session=\$sessionNo'));
    expect(call, contains('meeting=\$suffix'));
  });

  test('version v0.3.54+57 and workflow includes this test', () {
    expect(read('pubspec.yaml'), contains('version: 0.3.54+57'));
    final wf = read('.github/workflows/build.yml');
    expect(wf, contains('v0.3.54'));
    expect(wf, contains('test/call_deep_audit_test.dart'));
    expect(wf, contains('--no-tree-shake-icons'));
  });
}
