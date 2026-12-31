import 'dart:async';
import 'package:flutter/foundation.dart';

/// Pure call decisions extracted so the audit fixes are tested by
/// behaviour, not by searching source text for hopeful strings.

/// Meeting id whose ringing call was cancelled/declined outside
/// the call screen (notification Decline, call-cancel push).
/// PushCalls sets it; the live call screen listens and closes at
/// once instead of waiting for its next status poll.
final ValueNotifier<String?> callCancelledMeetingId =
    ValueNotifier<String?>(null);

/// FCM kinds that mean "stop ringing this meeting": caller
/// hang-up, decline on another device, expiry. The plain 'call'
/// kind is the ring itself and must never match.
bool isCallCancelKind(String kind) {
  final k = kind.toLowerCase().replaceAll('-', '_');
  if (!k.contains('call')) return false;
  return k.contains('cancel') ||
      k.contains('ended') ||
      k.contains('decline') ||
      k.contains('missed') ||
      k.contains('no_answer');
}

/// Speaker routing truth for realtimekit_core 0.1.6: the native
/// setAudioDevice never completes its result, so a timeout proves
/// nothing and only the selected device verifies routing. A set
/// that genuinely completes (future SDK) verifies by itself.
bool speakerRouteVerified({
  required bool setCompleted,
  required String? selectedType,
  required String wantType,
}) =>
    setCompleted || selectedType == wantType;

/// An outgoing start() that resolves after End/dispose must not
/// ring, register, poll or join: it only ends the server call.
bool outgoingStartShouldAbort({
  required bool ended,
  required bool mounted,
}) =>
    ended || !mounted;

/// Terminal outgoing statuses close the call: they cancel the
/// connect timeout instead of being overwritten by it 25s later.
bool isTerminalCallStatus(String status) =>
    status == 'declined' || status == 'no_answer';

/// Remote flag merge: a participantsStream snapshot is
/// authoritative once it is newer than the last listener event.
/// A known-true audio/video flag survives a snapshot only while
/// that listener event is fresh (the snapshot may predate it);
/// after that a snapshot saying muted/camera-off clears state,
/// so tiles stop showing a camera that is really off.
({bool audio, bool video}) mergeRemoteFlags({
  required bool snapshotAudio,
  required bool snapshotVideo,
  required bool knownAudio,
  required bool knownVideo,
  required int? listenerAgeMs,
}) {
  final fresh = listenerAgeMs != null && listenerAgeMs <= 2000;
  return (
    audio: snapshotAudio || (fresh && knownAudio),
    video: snapshotVideo || (fresh && knownVideo),
  );
}

/// A listener-known participant missing from a snapshot is
/// retained only briefly (snapshot may predate the join event).
/// After that the snapshot wins and the participant is gone, so
/// no stale tile or VideoView rebind can target a peer who left
/// (the native view factory force-unwraps the participant).
bool shouldRetainRemote({
  required bool inSnapshot,
  required bool listenerPresent,
  required int? listenerAgeMs,
}) {
  if (inSnapshot) return true;
  if (!listenerPresent) return false;
  return listenerAgeMs != null && listenerAgeMs <= 5000;
}

/// Video may only turn on when the camera is not known-denied.
/// Unknown (null) proceeds and the SDK/publish path reports.
bool toggleVideoAllowed(bool? nativeCameraGranted) =>
    nativeCameraGranted != false;

/// Ringback loudness mirrored in MainActivity: silent/vibrate
/// ringer modes stay silent, otherwise scale with the student's
/// media volume and cap below maximum. ringerMode follows
/// Android AudioManager: 0 silent, 1 vibrate, 2 normal.
int ringbackVolumePercent({
  required int ringerMode,
  required int currentVolume,
  required int maxVolume,
}) {
  if (ringerMode != 2 || maxVolume <= 0 || currentVolume <= 0) {
    return 0;
  }
  final scaled = (currentVolume * 70 / maxVolume).round();
  return scaled.clamp(0, 70);
}

/// Stage-log batching: a normal call used to fire 10-25 separate
/// client-error POSTs (D1 write amplification). Stages collect
/// and flush together; terminal/joined stages flush at once so
/// a stuck call still shows exactly where it died.
class CallLogBatcher {
  final List<String> _pending = [];
  static const immediateStages = {
    'joined',
    'failed',
    'media-ready',
    'prepare-failed',
  };

  /// Add one stage line. Returns the batch to POST now, or null
  /// when the line should wait for the periodic flush.
  List<String>? add(String stage, String line) {
    _pending.add(line);
    if (immediateStages.contains(stage) || _pending.length >= 12) {
      return flush();
    }
    return null;
  }

  List<String>? flush() {
    if (_pending.isEmpty) return null;
    final batch = List<String>.of(_pending);
    _pending.clear();
    return batch;
  }

  bool get hasPending => _pending.isNotEmpty;
  int get pendingCount => _pending.length;
}

/// Cancelled-meeting registry (audit 17): a delayed/out-of-order
/// kind=call push must never resurrect a ring that already
/// cancelled. Bounded, expiring; push_calls also persists it.
class CancelledMeetings {
  final Map<String,int> _at={};
  static const maxEntries=20;
  static const ttlMs=10*60*1000;
  void remember(String id,int nowMs){
    if(id.isEmpty) return;
    _at.remove(id); _at[id]=nowMs;
    while(_at.length>maxEntries) _at.remove(_at.keys.first);
  }
  bool isCancelled(String id,int nowMs){
    final at=_at[id];
    if(at==null) return false;
    if(nowMs-at>ttlMs){ _at.remove(id); return false; }
    return true;
  }
  int get length=>_at.length;
}
final CancelledMeetings cancelledMeetings=CancelledMeetings();

/// Cancel is an event, not sticky state (audit 16): broadcast
/// stream for listeners, notifier reset so the same meeting can
/// cancel again, registry remembered for late ring pushes.
final StreamController<String> _callCancelledCtrl=
    StreamController<String>.broadcast();
Stream<String> get callCancelledEvents=>_callCancelledCtrl.stream;
void emitCallCancelled(String meetingId){
  if(meetingId.isEmpty) return;
  cancelledMeetings.remember(
      meetingId,DateTime.now().millisecondsSinceEpoch);
  callCancelledMeetingId.value=null;
  callCancelledMeetingId.value=meetingId;
  _callCancelledCtrl.add(meetingId);
}

/// Reaction tile key (audit 14): empty sender id is malformed
/// and ignored, never keyed by display name (names collide).
String? reactionKey(String senderId,String myId){
  if(senderId.isEmpty) return null;
  return senderId==myId ? 'me' : senderId;
}

/// Stable self-view key (audit 11): epoch bumps only on an
/// explicit camera off-to-on transition, never on transient
/// confirmed-flag toggles that recreated the native view.
String selfVideoKey(int sessionNo,int epoch)=>
    'self-video-$sessionNo-$epoch';

/// Socket reconnect decision (audit 2).
String reconnectAction(String socketState,bool isFailure){
  if(isFailure || socketState=='failed') return 'failed';
  if(socketState=='disconnected' || socketState=='reconnecting') {
    return 'reconnecting';
  }
  if(socketState=='connected') return 'reconnected';
  return 'none';
}

/// Outgoing permission gate (audit 6): mic denied aborts before
/// ringing anyone; camera denied on a video call falls back to
/// voice instead of ringing with a black camera.
String outgoingPermissionGate({required bool? mic,
    required bool? camera,required bool video}){
  if(mic==false) return 'abort';
  if(video && camera==false) return 'voice';
  return 'go';
}

/// Poll terminal decision (audit 9): declined/no_answer closes
/// incoming too while unanswered; endedAt closes any live call.
bool pollShouldClose({required String status,required bool endedAt,
    required bool answered}){
  if(endedAt) return true;
  return isTerminalCallStatus(status) && !answered;
}

/// Serial async queue (audit 10): publish/toggle SDK calls run
/// one at a time, in order, never concurrently on the native
/// singleton. Errors do not jam the queue.
class SerialQueue {
  Future<void> _tail=Future<void>.value();
  int _pending=0;
  int get pending=>_pending;
  Future<void> run(Future<void> Function() task){
    _pending++;
    final next=_tail.then((_)=>task()).whenComplete(()=>_pending--);
    _tail=next.catchError((_)=>null);
    return next;
  }
}

/// Teardown chaining (audit 8): a rapid second close waits for
/// the first teardown instead of overwriting its future.
Future<void> chainTeardown(Future<void>? prev,
    Future<void> Function() work) async {
  if(prev!=null){ try{ await prev; }catch(_){} }
  await work();
}

/// Fully clean native listeners (Zenas, 2026-12-31): SDK init
/// registers ELEVEN native listener channels serially (chat,
/// participants, self, recording, polls, data, stage,
/// livestream, plugins, waiting room, room), and every native
/// exiting event (leave completed, ended, join/init failed)
/// strips ALL of them on the Kotlin side while the Dart
/// attached-flags stay true. Cleaning only the three channels
/// the app listens to left the other eight flags true, so the
/// next init never re-registered those native listeners.
/// Every channel is cleaned, sequentially, in passes: one
/// channel throwing (dispose during init can hit a late
/// subscription that does not exist yet) never skips the rest,
/// and failed channels retry on the next pass while init's
/// serial registration catches up. Bounded by [deadline] so
/// teardown can never hang the next call forever. Returns the
/// names that still failed after the last pass (empty = fully
/// clean, next init re-registers every native listener).
Future<List<String>> cleanAllListenerChannels(
    List<(String,Future<void> Function())> channels,
    {int passes=3,
     Duration attemptTimeout=const Duration(milliseconds:800),
     Duration passDelay=const Duration(milliseconds:400),
     Duration deadline=const Duration(seconds:4)}) async {
  final started=DateTime.now();
  var pending=List.of(channels);
  for(var pass=0;pass<passes && pending.isNotEmpty;pass++){
    if(pass>0){
      if(DateTime.now().difference(started)>=deadline) break;
      await Future<void>.delayed(passDelay);
    }
    final failed=<(String,Future<void> Function())>[];
    for(final (name,clean) in pending){
      if(DateTime.now().difference(started)>=deadline){
        failed.add((name,clean));
        continue;
      }
      try{
        await clean().timeout(attemptTimeout);
      }catch(_){
        failed.add((name,clean));
      }
    }
    pending=failed;
  }
  return [for(final (name,_) in pending) name];
}

/// Foreground-service start decision (v0.3.53): microphone type
/// requires RECORD_AUDIO, camera type requires CAMERA. A video
/// call with camera denied still gets a microphone service
/// (degraded, retryable), never a camera type Android 14+
/// would reject; mic denied cannot start at all.
({bool canStart,bool includeCamera,bool degraded,String reason})
    callServicePlan({required bool video,required bool? mic,
        required bool? camera}){
  if(mic==false) {
    return (canStart:false,includeCamera:false,degraded:true,
        reason:'microphone-permission-denied');
  }
  final cam=video && camera!=false;
  return (canStart:true,includeCamera:cam,
      degraded:video && !cam,
      reason:video && !cam ? 'camera-permission-denied' : 'ok');
}

/// Retry the service only when it is not running at the wanted
/// level and permissions now allow more than before.
bool callServiceShouldRetry({required bool started,
    required bool degraded,required bool video,
    required bool? mic,required bool? camera}){
  final plan=callServicePlan(video:video,mic:mic,camera:camera);
  if(!plan.canStart) return false;
  if(!started) return true;
  return degraded && !plan.degraded;
}

/// One live call at a time on the native SDK singleton: a
/// different incoming meeting while a call is live is busy,
/// never a second SDK init.
String busyCallDecision({required String? activeMeetingId,
    required String incomingMeetingId}){
  if(activeMeetingId==null || activeMeetingId.isEmpty) return 'open';
  return activeMeetingId==incomingMeetingId ? 'same' : 'busy';
}
final ValueNotifier<String?> activeCallMeetingId=
    ValueNotifier<String?>(null);
