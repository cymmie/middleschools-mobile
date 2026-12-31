import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final call = File('lib/features/calls/call_screen.dart').readAsStringSync();
  final pg = File('android/app/proguard-rules.pro').readAsStringSync();
  final wf = File('.github/workflows/build.yml').readAsStringSync();

  test('init uses Cloudflare baseDomain, not legacy dyte.io default', () {
    expect(call, contains("baseDomain:'realtime.cloudflare.com'"));
    expect(call, isNot(contains('dyte.io')));
  });
  test('publish intent separate from SDK mirror', () {
    expect(call, contains('bool wantAudio=true; bool wantVideo=true;'));
    // Confirmed-by-listener state, never stale snapshot flags.
    expect(call, contains('if(wantAudio && !selfAudioConfirmed)'));
    expect(call, contains('if(wantVideo && !selfVideoConfirmed)'));
    expect(call, contains('enableAudio:prepared ? false : wantAudio'));
    expect(call, contains('enableVideo:prepared ? false : wantVideo'));
  });
  test('native listener clean between calls, never release', () {
    expect(call, contains('m.cleanNativeMeetingRoomEventListener()'));
    expect(call, contains('m.cleanNativeParticipantsEventListener()'));
    expect(call, contains('m.cleanNativeSelfParticipantEventListener()'));
    expect(call, isNot(contains('m.release()')));
  });
  test('remote VideoView keyed by participant and video state', () {
    expect(call, contains('callRemoteVideoKey(remoteVideo!.id'));
    expect(call, contains('callRemoteVideoKey(r.id'));
  });
  test('R8 keeps for SDK signalling stack, repo and CI', () {
    for (final k in ['okhttp3.**', 'io.ktor.**', 'kotlinx.serialization.**']) {
      expect(pg, contains(k));
      expect(wf, contains(k));
    }
  });
}
