import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_join_gate.dart';
import 'package:middleschools/features/calls/call_logic.dart';
String read(String f)=>File(f).readAsStringSync();
void main(){
 group('foreground service plan',(){
  test('mic denied cannot start',(){
   final p=callServicePlan(video:true,mic:false,camera:true);
   expect(p.canStart,isFalse); expect(p.reason,contains('microphone'));});
  test('camera denied video degraded mic-only',(){
   final p=callServicePlan(video:true,mic:true,camera:false);
   expect(p.canStart,isTrue); expect(p.includeCamera,isFalse);
   expect(p.degraded,isTrue);});
  test('full grant not degraded',(){
   final p=callServicePlan(video:true,mic:true,camera:true);
   expect(p.includeCamera,isTrue); expect(p.degraded,isFalse);});
  test('retry when grant arrives, not when running full',(){
   expect(callServiceShouldRetry(started:true,degraded:true,
     video:true,mic:true,camera:true),isTrue);
   expect(callServiceShouldRetry(started:true,degraded:false,
     video:true,mic:true,camera:true),isFalse);
   expect(callServiceShouldRetry(started:false,degraded:true,
     video:false,mic:false,camera:null),isFalse);});
  test('native exposes failure, no silent success',(){
   final kt=read('android/app/src/main/kotlin/com/middleschools/app/MainActivity.kt');
   expect(kt,contains('callServiceState'));
   expect(kt,contains('microphone-permission-denied'));
   expect(kt,isNot(contains('startCallService(\n                            call.argument<Boolean>("video") == true)\n                        result.success(true)')));});
 });
 group('busy and gate guards',(){
  test('different meeting busy, same opens',(){
   expect(busyCallDecision(activeMeetingId:'a',incomingMeetingId:'b'),'busy');
   expect(busyCallDecision(activeMeetingId:'a',incomingMeetingId:'a'),'same');
   expect(busyCallDecision(activeMeetingId:null,incomingMeetingId:'b'),'open');});
  test('retry and stall refuse while held or init failed',(){
   final g=CallJoinGate(); g.holdJoin();
   expect(g.onRetry(),isFalse); expect(g.onJoinStalled(),isFalse);
   final g2=CallJoinGate(); g2.markInitFailed();
   expect(g2.onRetry(),isFalse);});
  test('background decline remembers cancelled',(){
   final s=read('lib/host/push_calls.dart');
   final bg=s.substring(s.indexOf('_onBackgroundNotificationResponse'));
   expect(bg,contains('rememberCancelledMeeting'));});
 });
 group('recovery wiring',(){
  test('reconnect resets confirmed, deadline, rebinds',(){
   final s=read('lib/features/calls/call_screen.dart');
   expect(s,contains('selfAudioConfirmed=false; selfVideoConfirmed=false'));
   expect(s,contains('_reconnectDeadline'));
   expect(s,contains('scheduleRemoteRebind(r.id)'));});
  test('prepare short timeout',(){
   expect(read('lib/features/calls/call_screen.dart'),
     contains("const Duration(seconds:6)"));});
  test('five consecutive teardown cycles clean',() async {
   for(var i=0;i<5;i++){
     final failed=await cleanAllListenerChannels(
       [for(var c=0;c<11;c++) ('ch$c',() async {})]);
     expect(failed,isEmpty);
   }});
 });
}
