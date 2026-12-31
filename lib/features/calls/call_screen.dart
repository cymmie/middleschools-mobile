import 'dart:async';
import '../../host/expo_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:realtimekit_core/realtimekit_core.dart';
import 'package:record/record.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import 'call_adapter.dart';
import 'call_join_gate.dart';
import 'call_logic.dart';
export 'call_logic.dart';

/// NovaBase Personal Call interface (ui-evidence/novabase-actual/
/// personal-one-to-one.jpg and personal-group-voice.jpg), built on
/// the real backend signalling and RealtimeKit media:
/// - Voice one-to-one: near-black screen, peer name top centre,
///   status/timer under it, minimise top-left dark circle, add
///   participant top-right, big circular peer avatar centre, bottom
///   floating island More, Video, Speaker (white when active),
///   Mute, red End, with no labels.
/// - Video one-to-one: remote fills the screen, name/timer top
///   centre, minimise/add in the corners, self-view lower right
///   rounded rect with camera swap and a more-controls button
///   beside it (no fake effects; it opens the real controls sheet
///   with video on/off, flip, participants and reactions), island
///   Speaker, Mute, red End.
/// - Incoming: same dark structure, big avatar, name, Incoming
///   voice/video call, red Decline left and green Accept right only
///   while ringing, plus real start-muted / turn-off-video
///   preferences that apply on answer.
/// - Group voice/video: title/timer top centre, minimise and
///   participants corners, 3x3 tiles from real RealtimeKit
///   participants (self included), coloured names, active speaker
///   blue outline and waveform from the SDK active-speaker event,
///   muted marker, reactions over the SDK broadcast channel, island
///   More, Video, Speaker, Mute, End.
/// Minimise keeps the call alive: the call body is reparented by
/// GlobalKey into a root overlay pill (tap to return, mute/end and
/// accept/decline while ringing stay live), so popping the route
/// never disposes the meeting, timers or signalling. Android back
/// minimises the same way instead of dropping the call.
/// Signalling is the real backend; media is RealtimeKit with the
/// backend-issued participant token. No secret reaches the app.
///
/// Correction 1: typed realtimekit_core 0.1.6 API only. The room is
/// joined only after meeting init completes, signalled by
/// RtkMeetingRoomEventListener.onMeetingInitCompleted: the same
/// contract the working PWA follows with the same backend, token
/// and preset. In 0.1.6 init() drops its onSuccess/onError
/// callbacks entirely, and init-completed itself sometimes never
/// arrives on a repeat call in one session. CallJoinGate owns the
/// sequencing: never join before init-completed except one
/// long-stop join after 10s, retry only on explicit join failure
/// (max 3 attempts, backoff), and one retry after a 12s stall.
/// The old 2s periodic rejoin (up to 12, starting before init
/// completed) wedged the native singleton: ring, Connecting, no
/// audio/video either way. Teardown leaves, then fully cleans
/// ALL eleven native listener channels SDK init registers
/// inside the serialized _teardown future, so the next call's
/// init waits for all of it and re-registers fresh native
/// listeners. In 0.1.6 every exiting native event
/// disposeListeners() while the Dart attached-flags stay true,
/// so without the full clean a repeat call gets no
/// init-completed, self or participant events at all.
/// release() is never called: it disposes the once-created
/// native client and can make re-init impossible.
/// Audio starts enabled unless start-muted was chosen, video only
/// for video calls unless turned off before answering. Controls use
/// localUser.enable/disableAudio/Video with onResult errors,
/// switchCamera(), and speaker/earpiece via
/// getAudioDevices/setAudioDevice. Remote and self video render
/// through the SDK VideoView.
/// Outgoing status wording: Calling until the server confirms
/// ringing, Ringing (with ringback tone) until answered.
String outgoingCallStatus(String serverStatus,String kind)=>
  serverStatus=='answered'
    ? (kind=='video'?'Video calling...':'Voice calling...')
    : serverStatus=='declined' ? 'Call declined'
    : serverStatus=='no_answer' ? 'No answer'
    : serverStatus=='ringing' ? 'Ringing...'
    : 'Calling...';
/// Which controls show: incoming ringing = Accept/Decline only;
/// after Accept (Connecting) or outgoing = in-call controls, never
/// Accept/Decline stuck over a connecting call (2026-12-28 shot).
bool showAcceptDecline({required bool incoming,
    required bool acceptStarted,required bool answered})=>
  incoming && !acceptStarted && !answered;
/// The receiver's media really joined the room: that, not the
/// Accept tap (server status answered), is when the caller's
/// ringback stops and the timer starts. Older receivers never
/// report joined, so answered with no joinedAt for 12s still
/// counts rather than ringing forever.
bool callPeerJoined({required String status,int? answeredAtMs,
    int? joinedAtMs,required int nowMs}) {
  if(status!='answered') return false;
  if(joinedAtMs!=null) return true;
  return answeredAtMs!=null && nowMs-answeredAtMs>12000;
}
/// Timer starts on media join for the receiver. The old code
/// gated this on showAcceptDecline (incoming && !acceptStarted),
/// which is always false after Accept set acceptStarted, so the
/// receiver sat on Connecting with no timer while the caller
/// timer already counted (2026-12-28).
bool startTimerOnJoin({required bool incoming,
    required bool acceptStarted})=>incoming || acceptStarted;

/// NovaBase layout choice. Group wins over one-to-one video: a
/// group call is tiles even when cameras are on. One-to-one shows
/// the video layout when either side is publishing video.
enum CallLayout { incoming, voice, video, groupVoice, groupVideo }
bool isGroupCall({String? groupId,required int remoteCount})=>
  groupId!=null || remoteCount>1;
CallLayout callLayout({required bool incomingRinging,
    required bool group,required bool videoMode,
    required bool remoteVideo}) {
  if(incomingRinging) return CallLayout.incoming;
  final video=videoMode || remoteVideo;
  if(group) return video ? CallLayout.groupVideo : CallLayout.groupVoice;
  return video ? CallLayout.video : CallLayout.voice;
}
/// Bottom island order, exact to the NovaBase images. Video
/// one-to-one keeps Speaker, Mute, End; video on/off and flip stay
/// reachable beside the self-view and in the more sheet.
List<String> callIslandControls(CallLayout layout)=>switch(layout){
  CallLayout.incoming=>const ['decline','accept'],
  CallLayout.video=>const ['speaker','mute','end'],
  _=>const ['more','video','speaker','mute','end'],
};
/// Header line under the name: the running timer once media is
/// joined both ends, otherwise the plain status (Calling, Ringing,
/// Connecting, Incoming voice call, Call declined).
String callHeaderSubtitle({required bool timerRunning,
    required String status,required String elapsed})=>
  timerRunning ? elapsed : status;
/// Timer wording like the images: 2:42, 8:13, then 1:02:03.
String formatCallElapsed(Duration d){
  final s=d.inSeconds<0?0:d.inSeconds;
  final m=(s~/60)%60, sec=(s%60).toString().padLeft(2,'0');
  return d.inHours>0 ? '${d.inHours}:${m.toString().padLeft(2,'0')}:$sec'
    : '$m:$sec';
}
/// Group tiles: 3 across for the 3x3 image, 2 across while only a
/// few students have joined so tiles stay readable.
int callGridColumns(int tileCount)=>tileCount>4 ? 3 : 2;
/// Coloured tile names, stable per student like the group image.
Color callNameColor(String name){
  const palette=[Color(0xFF4DA3FF),Color(0xFF2BD97B),
    Color(0xFFFFC531),Color(0xFFB388FF),Color(0xFFFF7A7A),
    Color(0xFF4DD0E1),Color(0xFFFF8A65)];
  var hash=0;
  for(final u in name.trim().toLowerCase().codeUnits) {
    hash=(hash*31+u)&0x7fffffff;
  }
  return palette[hash%palette.length];
}
/// Dedupe SDK participant lists (joined and active overlap) by id,
/// keeping first-seen order.
List<T> dedupeCallParticipants<T>(Iterable<T> items,
    String Function(T) idOf){
  final seen=<String>{}; final out=<T>[];
  for(final item in items){ if(seen.add(idOf(item))) out.add(item); }
  return out;
}
/// Media that really publishes on answer for the incoming
/// preferences: start muted and turn off video never answer the
/// call by themselves, they only shape the join.
({bool audio,bool video}) initialCallMedia({required String kind,
    required bool startMuted,required bool startVideoOff})=>
  (audio:!startMuted,video:kind=='video' && !startVideoOff);
/// Permission warning truth (2026-12-31 phone proof): the SDK
/// localUser permission flags default false until a self-update
/// event lands, so warning off them told Zenas mic/camera were
/// off after he had allowed both, while media later flowed.
/// Only the Android native grant decides a warning; SDK flags
/// never do. Unknown native state warns nothing.
bool callPermissionWarn({required bool? nativeGranted})=>
  nativeGranted==false;
/// Publish enforcement schedule after join, ms. The old
/// 800ms/2s retries stopped while enableAudio/enableVideo had
/// not taken (stale SDK permission state at join), and media
/// only arrived on the SDK's own slow renegotiation about 30s
/// later. Enforcement now continues with backoff until the SDK
/// reports the chosen tracks enabled, bounded at 30s.
const List<int> callPublishRetryMs=[800,2000,4000,7000,11000,16000,22000,30000];
/// Remote VideoView rebind schedule after remote video is first
/// seen, ms: the native view binds the participant track once
/// at creation and only refreshes on focus, so a view created
/// before the track arrives stays black forever (receiver saw
/// Zenas, Zenas never saw receiver). Rekeying recreates the
/// platform view against the now-arrived track.
const List<int> callRemoteRebindMs=[1200,3500,8000,15000,30000];
String callRemoteVideoKey(String id,bool enabled,int epoch)=>
  'remote-$id-$enabled-$epoch';
/// Timer truth: counting from local join alone showed 0:01,
/// 0:02... for about 30s of silence. The timer starts when the
/// peer is actually in the room, with a bounded fallback so a
/// missed participant event never leaves Connecting forever.
bool callTimerReady({required bool joined,required bool peerPresent,
    required int joinedForMs})=>
  joined && (peerPresent || joinedForMs>3000);

class CallScreen extends StatefulWidget {
  final String peerName; final String? peerId; final String? groupId;
  final String kind; final String? meetingId; final bool incoming;
  /// Real peer picture from the chat row, when the caller has it.
  /// Incoming calls fall back to the SDK participant picture once
  /// media joins, then initials; never a stock picture.
  final String? peerAvatar;
  /// Accept was tapped on the ringing notification: answer at once.
  final bool autoAccept;
  /// When the caller started ringing (epoch ms), for the 45s ring
  /// timeout. Null means ring for 45s from when this screen opens.
  final int? createdAtMs;
  /// Internal: the live call body key, carried across minimise and
  /// expand so the same State (meeting, timers, signalling) moves
  /// between the route and the overlay instead of being disposed.
  final GlobalKey? restoreKey;
  /// Fired once when the call body truly disposes (never on
  /// minimise): PushCalls clears its ringing id there (audit 5).
  final VoidCallback? onCallEnded;
  const CallScreen({super.key,required this.peerName,this.peerId,this.groupId,
    this.kind='voice',this.meetingId,this.incoming=false,
    this.peerAvatar,this.autoAccept=false,this.createdAtMs,
    this.restoreKey,this.onCallEnded});
  @override State<CallScreen> createState()=>_CallScreenState();
}
class _CallScreenState extends State<CallScreen> {
  late final GlobalKey<_CallBodyState> _bodyKey=
    widget.restoreKey as GlobalKey<_CallBodyState>? ??
      GlobalKey<_CallBodyState>();
  bool _hidden=false;
  _CallBody _body({required bool minimised})=>_CallBody(
    key:_bodyKey,bodyKey:_bodyKey,peerName:widget.peerName,
    peerId:widget.peerId,groupId:widget.groupId,kind:widget.kind,
    meetingId:widget.meetingId,incoming:widget.incoming,
    peerAvatar:widget.peerAvatar,autoAccept:widget.autoAccept,
    createdAtMs:widget.createdAtMs,minimised:minimised,
    onMinimise:_minimise,onCallEnded:widget.onCallEnded);
  /// Minimise without ending: move the live call body into a root
  /// overlay pill in the same frame the route empties, then pop the
  /// empty route. The GlobalKey carries the State across, so the
  /// meeting, ringback, polls and timer keep running untouched.
  void _minimise(){
    if(_hidden || !mounted) return;
    final overlay=Overlay.of(context,rootOverlay:true);
    late final OverlayEntry entry;
    entry=OverlayEntry(builder:(_)=>_body(minimised:true));
    _bodyKey.currentState?.attachOverlay(entry);
    overlay.insert(entry);
    setState(()=>_hidden=true);
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(mounted) Navigator.pop(context);
    });
  }
  @override Widget build(BuildContext c)=>_hidden
    ? const SizedBox.expand()
    : _body(minimised:false);
}

class _CallBody extends StatefulWidget {
  final GlobalKey<_CallBodyState> bodyKey;
  final String peerName; final String? peerId; final String? groupId;
  final String kind; final String? meetingId; final bool incoming;
  final String? peerAvatar; final bool autoAccept;
  final int? createdAtMs; final bool minimised;
  final VoidCallback onMinimise;
  final VoidCallback? onCallEnded;
  const _CallBody({required super.key,required this.bodyKey,
    required this.peerName,this.peerId,this.groupId,
    required this.kind,this.meetingId,required this.incoming,
    this.peerAvatar,required this.autoAccept,this.createdAtMs,
    required this.minimised,required this.onMinimise,
    this.onCallEnded});
  @override State<_CallBody> createState()=>_CallBodyState();
}
class _CallBodyState extends State<_CallBody> {
  /// One live call per meeting/peer/group. A second screen for the
  /// same call (incoming poll after minimise popped the route, or
  /// tapping call again in chat) returns to the live call instead
  /// of starting a duplicate meeting.
  static final Map<String,_CallBodyState> _active={};
  static Future<void>? _teardown;
  bool _duplicate=false;
  bool _allowPop=false;
  OverlayEntry? _overlayEntry;
  RealtimekitClient? meeting;
  String? meetingId; String status='Connecting...'; bool ended=false;
  Timer? statusPoll; Timer? elapsedTimer; Timer? ringTimer;
  Timer? connectTimer; bool ringbackOn=false;
  bool acceptStarted=false; bool speakerApplied=false;
  static const _native=MethodChannel('middleschools/calls');
  DateTime? answeredAt; String elapsed='0:00';
  bool muted=false; bool videoOn=true; bool speaker=true;
  // Publish INTENT, separate from SDK-mirrored muted/videoOn:
  // transient onAudio/onVideo(false) during join must not flip
  // what publishMedia enforces (that latched calls muted/black).
  bool wantAudio=true; bool wantVideo=true;
  bool videoMode=false;
  bool startMuted=false; bool startVideoOff=false;
  bool joined=false; bool mediaFailed=false; String? serverStatus;
  bool? nativeMicGranted; bool? nativeCameraGranted;
  bool warnedMic=false; bool warnedCamera=false;
  bool _serviceStarted=false; bool _serviceDegraded=true;
  String? _serviceError;
  DateTime? joinedAtLocal; bool timerStarted=false;
  // Self publish CONFIRMED by the SDK self listener, never the
  // stale localUser snapshot flags (never reset between calls).
  bool selfAudioConfirmed=false; bool selfVideoConfirmed=false;
  bool joinedPosted=false; bool publishInFlight=false;
  DateTime? lastPublishAt;
  static int _sessionCounter=0; final int sessionNo=++_sessionCounter;
  final Map<String,int> remoteEpochs={};
  final Map<String,List<Timer>> _rebindTimers={};
  final Map<String,DateTime> _remoteListenerAt={};
  final Set<String> _snapshotIds={};
  bool _snapshotSeen=false;
  final CallLogBatcher _logBatcher=CallLogBatcher();
  Timer? _logFlushTimer; Timer? _terminalCloseTimer;
  bool _disposed=false;
  bool reconnecting=false; DateTime? _reconnectSince;
  Timer? _reconnectDeadline; final SerialQueue _speakerQueue=SerialQueue();
  final SerialQueue _mediaQueue=SerialQueue();
  bool _publishQueued=false;
  int _selfVideoEpoch=0; bool _prevSelfVideo=false;
  final Map<String,String> _remoteLogState={};
  final Set<String> joinedIds={};
  final List<Timer> _mediaTimers=[];
  final CallJoinGate joinGate=CallJoinGate();
  Timer? joinLongStopTimer; Timer? joinRetryTimer;
  Timer? joinStallTimer; DateTime? _initStartedAt;
  // Ringing pre-connect (v0.3.48): token + permission check +
  // SDK init run while ringing, media off, join held. Accept
  // then only joins and publishes.
  Future<bool>? _prepareFuture; bool _prepared=false;
  DateTime? _acceptAt; int _statusTicks=0;
  RtkRemoteParticipant? remoteVideo;
  List<RtkRemoteParticipant> remotes=[];
  String? activeSpeakerId;
  final Map<String,String> reactions={};
  final Map<String,Timer> _reactionTimers={};
  StreamSubscription<RtkParticipants>? participantsSub;
  late final _RoomListener roomListener=_RoomListener(
    onInitCompleted:(){
      // A listener cached by the SDK before init attached can
      // outlive this screen (remove does not clear that cache):
      // a disposed call must never join from a stale callback.
      if(_disposed || ended) return;
      joinLongStopTimer?.cancel();
      logCall('init-completed','attempts ${joinGate.attempts}');
      if(joinGate.onInitCompleted()) joinRoom();
    },
    onInitFailed:(e){
      if(_disposed) return;
      logCall('failed','init ${e.message}');
      // Ringing pre-connect failure must not error over the
      // incoming screen: Accept falls back to the serial path.
      if(joinGate.joinHeld || !acceptStarted){
        joinGate.markInitFailed(); _prepared=false; return; }
      fail('Call could not connect: ${e.message}');
    },
    onJoinFailed:handleJoinFailed,
    onJoinCompleted:onJoined,
    onSocket:_onSocket,
    onLeaveCompleted:(){
      logCall('leave-completed','room left');
    },
    onEnded:(){
      if(ended || !mounted) return;
      logCall('failed','meeting ended by server');
      _finishTerminal('no_answer');
    });
  late final _SelfListener selfListener=_SelfListener(
    onAudio:(enabled){ logCall('self-audio','enabled=$enabled');
      selfAudioConfirmed=enabled;
      if(enabled) maybePostJoined();
      if(mounted) setState(()=>muted=!enabled); }, // display only, never intent
    onVideo:(enabled){ logCall('self-video','enabled=$enabled');
      if(enabled && !_prevSelfVideo) _selfVideoEpoch++;
      _prevSelfVideo=enabled;
      selfVideoConfirmed=enabled;
      if(enabled) maybePostJoined();
      if(mounted) setState(()=>videoOn=enabled); },
    onSelfUpdate:(p){
      selfAudioConfirmed=p.audioEnabled;
      selfVideoConfirmed=p.videoEnabled;
      if(p.audioEnabled || p.videoEnabled) maybePostJoined();
    },
    onAudioDevices:(){
      // Route can appear/change after join (speaker, Bluetooth):
      // re-apply the chosen route instead of staying earpiece-quiet.
      if(joined && !ended) applySpeaker(speaker,quiet:true);
    },
    // SDK joined-without-permission events fire off stale flags
    // too: warn only when Android itself says denied.
    onNoMic:(){ if(!warnedMic &&
        callPermissionWarn(nativeGranted:nativeMicGranted)) {
      warnedMic=true;
      warn('Microphone permission is off, so they cannot '
      'hear you. Allow the microphone for MiddleSchools in your '
      'phone settings, then call again.'); } },
    onNoCamera:(){ if(!warnedCamera && callPermissionWarn(
        nativeGranted:nativeCameraGranted)) {
      warnedCamera=true;
      warn('Camera permission is off, so they cannot '
      'see you. Allow the camera for MiddleSchools in your phone '
      'settings, then call again.'); } });
  late final _ParticipantsListener participantsListener=
    _ParticipantsListener(
      onParticipantChanged:(p,present)=>mergeRemote(p,present),
      onActiveSpeaker:(p){
        if(mounted) setState(()=>activeSpeakerId=p?.id);
      },
      onBroadcast:(type,payload){
        if(type!='ms-reaction') return;
        final reaction='${payload['reaction'] ?? ''}';
        if(reaction!='heart' && reaction!='thumbsUp') return;
        showReaction('${payload['senderId'] ?? ''}',
          '${payload['name'] ?? ''}',reaction);
      });
  String get _registryKey=>meetingId!=null && meetingId!.isNotEmpty
    ? 'meeting:$meetingId'
    : widget.groupId!=null ? 'group:${widget.groupId}'
    : 'peer:${widget.peerId ?? widget.peerName}';
  void _register(){
    if(meetingId!=null && meetingId!.isNotEmpty) {
      activeCallMeetingId.value=meetingId;
    }
    _active[_registryKey]=this;
    if(meetingId!=null && meetingId!.isNotEmpty) {
      _active['meeting:$meetingId']=this;
    }
  }
  void attachOverlay(OverlayEntry entry)=>_overlayEntry=entry;
  /// Participant join/leave/audio/video events refresh the remote
  /// list directly; participantsStream alone can miss the update
  /// that carries remote video, leaving a black/avatar stage while
  /// audio already flows.
  void mergeRemote(RtkRemoteParticipant p,bool present){
    if(!mounted) return;
    _remoteListenerAt[p.id]=DateTime.now();
    if(present) joinedIds.add(p.id);
    else { joinedIds.remove(p.id); _cancelRemoteRebind(p.id); }
    // Log transitions only: every audio update posting to
    // App-errors burns quota and buries the stage sequence.
    final stateKey='$present/${p.audioEnabled}/${p.videoEnabled}';
    if(_remoteLogState[p.id]!=stateKey){
      _remoteLogState[p.id]=stateKey;
      logCall('remote','present=$present audio=${p.audioEnabled} '
        'video=${p.videoEnabled}');
    }
    final wasVideo=remotes.any((r)=>r.id==p.id && r.videoEnabled);
    setState((){
      remotes=[for(final r in remotes) if(r.id!=p.id) r,
        if(present) p];
      remoteVideo=null;
      for(final r in remotes){ if(r.videoEnabled){ remoteVideo=r; break; } }
    });
    if(present && !speakerApplied) applySpeaker(speaker,quiet:true);
    if(present){ publishMedia(); maybeStartTimer(); _notePeerPresent(); }
    if(present && !p.videoEnabled) _cancelRemoteRebind(p.id);
    // Rebind on EVERY video-off-to-on transition (and first
    // sight), never once per participant id forever: a track
    // arriving after the old 8s window stayed black.
    if(present && p.videoEnabled && !wasVideo) {
      scheduleRemoteRebind(p.id);
    }
  }
  /// Recreate one participant's platform view on a widening
  /// schedule after their video turns on, so it binds the
  /// arrived track instead of the empty track present at first
  /// creation. Per-participant epoch: one rebind never
  /// recreates every group tile.
  void _cancelRemoteRebind(String participantId){
    for(final t in _rebindTimers.remove(participantId) ?? <Timer>[]) {
      t.cancel();
    }
  }
  void scheduleRemoteRebind(String participantId){
    // One schedule per participant: mergeRemote and the stream
    // both trigger this, and stacked schedules recreated the
    // platform view up to 10 times per video toggle. Each tick
    // re-checks presence: the native view factory force-unwraps
    // the participant, so rebinding after they left can crash.
    _cancelRemoteRebind(participantId);
    _rebindTimers[participantId]=[
      for(final ms in callRemoteRebindMs)
        Timer(Duration(milliseconds:ms),(){
          if(!mounted || ended) return;
          final stillHere=remotes.any((r)=>r.id==participantId &&
            r.videoEnabled) && joinedIds.contains(participantId) &&
            (!_snapshotSeen || _snapshotIds.contains(participantId));
          if(stillHere) {
            setState(()=>remoteEpochs[participantId]=
              (remoteEpochs[participantId] ?? 0)+1);
          }
        }),
    ];
  }
  /// Caller: the peer participant in the room IS the answer.
  /// Stop ringback and start the timer then, not up to 12s
  /// later when the status poll's joinedAt fallback fires.
  void _notePeerPresent(){
    if(widget.incoming || ended || answeredAt!=null) return;
    if(remotes.isEmpty) return;
    answeredAt=DateTime.now(); startElapsed(); stopRingback();
    connectTimer?.cancel();
    if(mounted) setState(()=>status=
      widget.kind=='video'?'Video calling...':'Voice calling...');
  }
  /// Declined/no-answer is terminal: stop everything, show the
  /// plain status, close shortly. The connect timeout must
  /// never overwrite it, and the room leaves via dispose.
  void _finishTerminal(String serverStatusValue){
    if(ended && _terminalCloseTimer!=null) return;
    ended=true; connectTimer?.cancel(); statusPoll?.cancel();
    elapsedTimer?.cancel(); stopRingback(); stopRinging();
    _cancelJoinTimers();
    if(mounted && !widget.incoming) {
      setState(()=>status=
        outgoingCallStatus(serverStatusValue,widget.kind));
    }
    _terminalCloseTimer?.cancel();
    _terminalCloseTimer=Timer(const Duration(milliseconds:1400),(){
      if(mounted) _closeSelf();
    });
  }
  int remoteEpoch(String id)=>remoteEpochs[id] ?? 0;
  /// Start the elapsed timer only once the peer is in the room
  /// (or the bounded fallback passes), never over silence.
  void maybeStartTimer(){
    if(timerStarted || !joined || answeredAt!=null) {
      if(answeredAt!=null) timerStarted=true;
      return;
    }
    final joinedForMs=joinedAtLocal==null ? 0
      : DateTime.now().difference(joinedAtLocal!).inMilliseconds;
    if(!callTimerReady(joined:joined,peerPresent:remotes.isNotEmpty,
        joinedForMs:joinedForMs)) return;
    timerStarted=true;
    answeredAt=DateTime.now(); startElapsed(); stopRinging();
    if(mounted) setState(()=>status=
      widget.kind=='video'?'Video calling...':'Voice calling...');
  }
  /// Stage log to the existing client-errors endpoint, with ms
  /// since init started, so a stuck call shows exactly which
  /// stage it died at: init-started, init-completed,
  /// join-attempt, joined, failed.
  void logCall(String stage,String detail){
    final elapsedMs=_initStartedAt==null ? -1
      : DateTime.now().difference(_initStartedAt!).inMilliseconds;
    final mid=meetingId ?? '';
    final suffix=mid.length>8 ? mid.substring(mid.length-8) : mid;
    final line='$stage $detail elapsedMs=$elapsedMs '
      'kind=${widget.kind} incoming=${widget.incoming} '
      'session=$sessionNo meeting=$suffix';
    // Batched: one POST per flush, not 10-25 per call (D1 write
    // amplification). Joined/failed flush at once.
    final batch=_logBatcher.add(stage,line);
    if(batch!=null) { _postCallLogs(batch); return; }
    _logFlushTimer ??= Timer(const Duration(seconds:5),(){
      _logFlushTimer=null;
      final pending=_logBatcher.flush();
      if(pending!=null) _postCallLogs(pending);
    });
  }
  void _postCallLogs(List<String> lines){
    ApiClient.instance.postJson('/api/client-errors',{'errors':[
      for(final line in lines)
        {'kind':'call','message':line,
         'source':'mobile/call','view':'call'}]})
      .catchError((_)=>null);
  }
  void _flushCallLogs(){
    _logFlushTimer?.cancel(); _logFlushTimer=null;
    final pending=_logBatcher.flush();
    if(pending!=null) _postCallLogs(pending);
  }
  /// Tell the server media is really publishing, not merely
  /// joined: the caller timer/ringback wait for this. Posted
  /// once, when the self listener confirms the chosen tracks,
  /// or by the bounded fallback in onJoined so a lost event
  /// never leaves the caller ringing forever.
  void maybePostJoined({bool force=false}){
    if(joinedPosted || meetingId==null || !joined) return;
    // Audio confirm is the joined signal; waiting for video
    // confirm too kept the caller on Connecting after both
    // could already hear each other. Force fallback is short.
    final audioReady=!wantAudio || selfAudioConfirmed;
    if(!force && !audioReady) return;
    joinedPosted=true;
    logCall('media-ready','force=$force audio=$selfAudioConfirmed '
      'video=$selfVideoConfirmed');
    ApiClient.instance.postJson('/api/call/joined',
      {'meetingId':meetingId}).catchError((_)=>null);
  }
  void _cancelJoinTimers(){
    joinLongStopTimer?.cancel(); joinRetryTimer?.cancel();
    joinStallTimer?.cancel();
  }
  /// Leave this host only: remove the overlay pill when minimised,
  /// pop the route when full screen. Either way dispose() runs the
  /// one real teardown.
  void _closeSelf(){
    if(widget.minimised){
      final entry=_overlayEntry; _overlayEntry=null;
      entry?.remove();
    } else if(mounted && !_allowPop) {
      // PopScope blocks back/minimise pops; a real close lifts
      // the block first, then pops on the next frame.
      setState(()=>_allowPop=true);
      WidgetsBinding.instance.addPostFrameCallback((_){
        if(mounted) Navigator.pop(context);
      });
    }
  }
  void _expand(){
    if(!widget.minimised) return;
    final entry=_overlayEntry; _overlayEntry=null;
    Navigator.of(context).push(MaterialPageRoute(builder:(_)=>
      CallScreen(peerName:widget.peerName,peerId:widget.peerId,
        groupId:widget.groupId,kind:widget.kind,meetingId:meetingId,
        incoming:widget.incoming,peerAvatar:widget.peerAvatar,
        autoAccept:false,createdAtMs:widget.createdAtMs,
        restoreKey:widget.bodyKey)));
    entry?.remove();
  }
  @override void initState(){super.initState();meetingId=widget.meetingId;
    videoOn=widget.kind=='video'; videoMode=videoOn;
    wantVideo=videoOn; wantAudio=true;
    final existing=_active[_registryKey];
    if(existing!=null && !identical(existing,this)){
      // Same call already live (minimised or full screen): return
      // to it, answer it if Accept was tapped, never ring twice.
      _duplicate=true;
      WidgetsBinding.instance.addPostFrameCallback((_){
        existing._expand();
        if(widget.autoAccept) existing.accept();
        _closeSelf();
      });
      return;
    }
    _register();
    callCancelledMeetingId.addListener(_onCallCancelled);
    if(widget.incoming){
      status='Incoming ${widget.kind} call';
      // Ring like a phone: looping system ringtone + vibration over
      // the lock screen until answer, decline, caller hang-up or
      // the 45s ring timeout (same window the server expires on).
      _native.invokeMethod('startRinging').catchError((_)=>null);
      final started=widget.createdAtMs ??
        DateTime.now().millisecondsSinceEpoch;
      final remaining=45000-
        (DateTime.now().millisecondsSinceEpoch-started);
      ringTimer=Timer(Duration(milliseconds:remaining.clamp(0,45000).toInt()),
        ringTimeout);
      pollIncomingStatus();
      // Pre-connect while ringing (media off, join held): the
      // serial after-answer stack was the 30s Connecting.
      _prepareFuture=prepareIncoming();
      if(widget.autoAccept){
        WidgetsBinding.instance.addPostFrameCallback((_)=>accept());
      }
    }
    else { status='Calling...'; start(); } }
  /// Notification Decline / call-cancel push for this meeting:
  /// close now, not at the next 2s status poll. The server is
  /// already terminal, so no decline POST from here.
  void _onCallCancelled(){
    final id=callCancelledMeetingId.value;
    if(id==null || id!=meetingId || ended || answeredAt!=null) return;
    ended=true; stopRinging(); stopRingback();
    connectTimer?.cancel(); statusPoll?.cancel();
    elapsedTimer?.cancel(); _cancelJoinTimers();
    if(mounted) _closeSelf();
  }
  /// Disconnect/reconnect (audit 2): a data drop shows
  /// Reconnecting and pauses the timer instead of counting
  /// over dead silence; recovery republishes and resumes;
  /// failure ends plainly.
  void _onSocket(SocketConnectionState s){
    if(ended || !mounted) return;
    final action=reconnectAction(s.socketState.name,
        s.isReconnectionFailure);
    logCall('socket','state=${s.socketState.name} '
      'attempt=${s.reconnectionAttempt} action=$action');
    if(action=='reconnecting' && joined){
      reconnecting=true; _reconnectSince??=DateTime.now();
      _reconnectDeadline??=Timer(const Duration(seconds:30),(){
        if(!reconnecting || ended) return;
        reconnecting=false;
        fail('Call disconnected. Check your connection and call again.');
        end(false);
      });
      if(mounted) setState(()=>status='Reconnecting...');
    } else if(action=='reconnected' && reconnecting){
      reconnecting=false; _reconnectDeadline?.cancel();
      _reconnectDeadline=null;
      // Tracks may have died while confirmed flags stayed true:
      // reset so publish really re-enables, and rebind video.
      selfAudioConfirmed=false; selfVideoConfirmed=false;
      _selfVideoEpoch++;
      for(final r in remotes){ if(r.videoEnabled) scheduleRemoteRebind(r.id); }
      final since=_reconnectSince; _reconnectSince=null;
      if(since!=null && answeredAt!=null) {
        answeredAt=answeredAt!.add(DateTime.now().difference(since));
      }
      if(mounted) setState(()=>status=
          outgoingCallStatus('answered',widget.kind));
      publishMedia(); applySpeaker(speaker,quiet:true);
    } else if(action=='failed' && joined){
      reconnecting=false; _reconnectDeadline?.cancel();
      _reconnectDeadline=null;
      fail('Call disconnected. Check your connection and call again.');
      _finishTerminal('no_answer');
    }
  }
  void startRingback(){
    if(ringbackOn || widget.incoming) return;
    ringbackOn=true;
    _native.invokeMethod('startRingback').catchError((_)=>null);
  }
  void stopRingback(){
    if(!ringbackOn) return;
    ringbackOn=false;
    _native.invokeMethod('stopRingback').catchError((_)=>null);
  }
  void stopRinging(){
    ringTimer?.cancel();
    _native.invokeMethod('stopRinging').catchError((_)=>null);
  }
  void ringTimeout(){
    if(ended || acceptStarted || answeredAt!=null || !mounted) return;
    stopRinging();
    setState(()=>status='No answer');
    // Server expires the ringing call to no_answer itself; closing
    // here must not post decline (that would read as rejected).
    ended=true; statusPoll?.cancel();
    _closeSelf();
  }
  /// While ringing, watch the server: caller hang-up, decline on
  /// another device, or expiry closes this screen and stops the
  /// ringtone instead of ringing on over a dead call.
  void pollIncomingStatus(){
    statusPoll?.cancel();
    statusPoll=Timer.periodic(const Duration(seconds:2),(_) async {
      // No resumed-only guard: screen off/locked is exactly when
      // a caller hang-up must stop the ringing, not 45s later.
      if(meetingId==null || ended || acceptStarted) return;
      try{
        final r=await ApiClient.instance
          .getJson('/api/call/status?meetingId=$meetingId') as Map;
        final s='${r['status']}';
        // Group/invited calls stay ringable after someone else
        // answers; only a 1-to-1 answered elsewhere closes this.
        final answeredElsewhere=s=='answered' && r['groupId']==null;
        if(s=='declined' || s=='no_answer' || r['endedAt']!=null ||
            answeredElsewhere){
          stopRinging(); ended=true; statusPoll?.cancel();
          if(mounted) _closeSelf();
        }
      }catch(_){}
    });
  }
  @override void dispose(){
    _disposed=true; ended=true;
    widget.onCallEnded?.call();
    if(!_duplicate) _native.invokeMethod('stopCallService').catchError((_)=>null);
    callCancelledMeetingId.removeListener(_onCallCancelled);
    _terminalCloseTimer?.cancel();
    for(final timers in _rebindTimers.values) {
      for(final t in timers) t.cancel();
    }
    _rebindTimers.clear();
    _flushCallLogs();
    _active.removeWhere((_,v)=>identical(v,this));
    if(activeCallMeetingId.value==meetingId) {
      activeCallMeetingId.value=null;
    }
    _reconnectDeadline?.cancel();
    for(final t in _reactionTimers.values) t.cancel();
    stopRinging(); stopRingback(); connectTimer?.cancel();
    _native.invokeMethod('clearCallUi').catchError((_)=>null);
    statusPoll?.cancel(); elapsedTimer?.cancel();
    _cancelJoinTimers();
    for(final t in _mediaTimers) t.cancel();
    participantsSub?.cancel();
    final m=meeting; meeting=null;
    try{ m?.removeMeetingRoomEventListener(roomListener); }catch(_){}
    try{ m?.removeSelfEventListener(selfListener); }catch(_){}
    try{ m?.removeParticipantsEventListener(participantsListener);
    }catch(_){}
    // Full teardown, serialized INSIDE the _teardown future the
    // next call waits on before init: leaveRoom, then fully
    // clean ALL eleven native listener channels (the individual
    // cleanNative* calls return futures, unlike the void
    // cleanAllNativeListeners wrapper). This clean is REQUIRED
    // between calls in 0.1.6: native exiting events already
    // disposeListeners(), and only the Dart-side clean resets
    // every attached-flag so the next init re-registers native
    // listeners. Without it a repeat call gets no
    // init-completed/self/participant events (long-stop join,
    // stale permission flags, blind remote video).
    // release() is NEVER called: it disposes the once-created
    // native client. Every step guarded and bounded.
    if(m!=null){
      final prev=_teardown;
      final done=Completer<void>();
      // Chain, never overwrite (audit 8): a rapid second close
      // waits for the first teardown to finish cleaning.
      _teardown=chainTeardown(prev,()=>done.future);
      var finished=false;
      Timer? fallback;
      Future<void> finish() async {
        if(finished) return;
        finished=true;
        fallback?.cancel();
        final failed=
            await CallSdkAdapter.cleanNativeListeners(m);
        if(failed.isNotEmpty){
          _postCallLogs(['teardown-clean-failed '
            'channels=${failed.join(',')} session=$sessionNo']);
        }
        if(!done.isCompleted) done.complete();
      }
      // Leave must settle before the clean declares teardown
      // done; the fallback only bounds a leave that never
      // calls back, it never races a normal leave.
      fallback=Timer(const Duration(seconds:5),finish);
      try{
        m.leaveRoom(onSuccess:finish,onError:(_)=>finish());
      }catch(_){
        finish();
      }
    }
    super.dispose();
  }
  void warn(String msg){ if(mounted) snack(context,msg); }
  void fail(String msg){
    if(mounted){ setState(()=>status=msg); snack(context,msg); }
  }
  /// Ask for the microphone before joining (record plugin prompts
  /// for RECORD_AUDIO). Camera has no permission plugin in this
  /// app, so camera/mic state is also checked on the SDK local
  /// user after init/join and surfaced clearly.
  /// Foreground service (v0.3.53): startup result is real,
  /// logged, and retried when permissions arrive. A failed or
  /// degraded start is never latched as success.
  Future<void> ensureCallService({bool force=false}) async {
    if(_disposed || ended) return;
    final video=widget.kind=='video' || wantVideo;
    if(!force && !callServiceShouldRetry(started:_serviceStarted,
        degraded:_serviceDegraded,video:video,
        mic:nativeMicGranted,camera:nativeCameraGranted)) return;
    try{
      final r=await _native.invokeMethod<Map>('startCallService',
        {'video':video});
      _serviceStarted=r?['started']==true;
      _serviceDegraded=r?['degraded']!=false;
      _serviceError=r?['error']?.toString();
      if(r?['mic'] is bool) nativeMicGranted=r!['mic'] as bool;
      if(r?['camera'] is bool) {
        nativeCameraGranted=r!['camera'] as bool;
      }
      logCall(_serviceStarted ? 'service-started' : 'service-failed',
        'degraded=$_serviceDegraded error=$_serviceError');
      if(_serviceStarted){
        // Async onStartCommand failure must not latch success:
        // verify real service state shortly after enqueue.
        Timer(const Duration(milliseconds:700),() async {
          if(_disposed || ended) return;
          try{
            final st=await _native.invokeMethod<Map>('callServiceState');
            if(st!=null && st['started']!=true){
              _serviceStarted=false; _serviceDegraded=true;
              _serviceError=st['error']?.toString();
              logCall('service-failed','async error=$_serviceError');
              ensureCallService();
            }
          }catch(_){}
        });
      }
    }catch(e){
      _serviceStarted=false; _serviceDegraded=true;
      _serviceError='$e';
      logCall('service-failed','error=$e');
    }
  }
  Future<bool> requestMic() async {
    final recorder=AudioRecorder();
    try{ return await recorder.hasPermission(); }
    catch(_){ return false; }
    finally{ recorder.dispose(); }
  }
  /// Ask for microphone (and camera when video will publish)
  /// BEFORE joining, through MainActivity, so RealtimeKit
  /// publishes real tracks instead of joining muted/black when the
  /// permission prompt raced SDK init. Falls back to the record
  /// plugin for the mic.
  Future<void> requestCallPermissions() async {
    bool? mic; bool? camera;
    try{
      final r=await _native.invokeMethod<Map>('requestCallPermissions',
        {'video':videoOn});
      // Missing keys are UNKNOWN, never a manufactured denial.
      if(r!=null){
        mic=r['mic'] is bool ? r['mic'] as bool : null;
        camera=r['camera'] is bool ? r['camera'] as bool : null;
      }
    }catch(_){}
    // Record-plugin fallback only when native gave no answer:
    // asking again after a native grant raced SDK init and fed
    // the false permission warning.
    mic ??= await requestMic();
    nativeMicGranted=mic;
    if(videoOn) nativeCameraGranted=camera;
    if(!warnedMic && callPermissionWarn(nativeGranted:mic)) {
      warnedMic=true;
      warn('Microphone permission is off, so they cannot '
        'hear you. Allow the microphone for MiddleSchools and call again.');
    }
    if(videoOn && callPermissionWarn(nativeGranted:camera)) {
      selfListener.onNoCamera();
    }
    await ensureCallService();
  }
  /// Check-only permission state for ringing pre-connect: never
  /// prompt over the incoming screen. Accept requests for real
  /// only when this said missing.
  Future<void> checkCallPermissions() async {
    try{
      final r=await _native.invokeMethod<Map>('checkCallPermissions');
      if(r!=null){
        if(r['mic'] is bool) nativeMicGranted=r['mic'] as bool;
        if(r['camera'] is bool) {
          nativeCameraGranted=r['camera'] as bool;
        }
      }
    }catch(_){}
  }
  /// Ringing pre-connect: fetch the participant token from the
  /// prepare endpoint (marks nothing answered), check
  /// permissions without prompting, wait out any previous
  /// teardown, and init the SDK with media OFF and the join
  /// held. Nothing publishes and the caller sees no participant
  /// until Accept joins the room. Any failure returns false and
  /// Accept falls back to the old serial path unchanged.
  Future<bool> prepareIncoming() async {
    if(meetingId==null || meetingId!.isEmpty) return false;
    try{
      logCall('prepare-started','ringing pre-connect');
      final r=await ApiClient.instance.postJson('/api/call/prepare',
        {'meetingId':meetingId},
        const Duration(seconds:6)) as Map;
      final token='${r['token']}';
      if(token.isEmpty || token=='null') return false;
      // Quick Accept while prepare is in flight must not abort
      // the pre-connect and force a second serial join POST:
      // accept() awaits this future and uses the prepared join.
      if(ended || !mounted) return false;
      await checkCallPermissions();
      if(ended || !mounted) return false;
      joinGate.holdJoin();
      await joinWithToken(token,prepared:true);
      // Init failure during the hold must not be overwritten by
      // meeting!=null: a failed meeting is not prepared.
      _prepared=meeting!=null && !joinGate.initFailed;
      logCall('prepared','meeting=${meeting!=null} '
        'initCompleted=${joinGate.initCompleted} '
        'initFailed=${joinGate.initFailed}');
      return _prepared;
    }catch(e){
      logCall('prepare-failed','$e');
      _prepared=false;
      return false;
    }
  }
  Future<void> joinWithToken(String token,{bool prepared=false}) async {
    if(token.isEmpty || token=='null'){
      fail('Call could not connect. Please call again.');
      return;
    }
    if(!prepared) await requestCallPermissions();
    // Never init while the previous call's teardown (leave,
    // then full native-listener clean) is still in flight on
    // the native singleton: init re-registers listeners only
    // after every attached-flag was reset by that clean.
    // Bounded wait covering leave fallback + clean deadline;
    // ringing pre-connect absorbs it before Accept.
    try{ await _teardown?.timeout(const Duration(seconds:12)); }
    catch(_){
      logCall('teardown-wait-timeout','init after 12s wait');
    }
    if(ended || !mounted) return;
    final m=RealtimekitClient();
    meeting=m;
    // A video call shows the video layout and self-view from
    // here, before any remote joins: meeting exists and videoOn
    // is the student's choice. Rebuild now, meeting assignment
    // alone does not trigger one.
    if(widget.kind=='video' && videoOn) videoMode=true;
    if(mounted) setState((){});
    m.addMeetingRoomEventListener(roomListener);
    m.addSelfEventListener(selfListener);
    m.addParticipantsEventListener(participantsListener);
    participantsSub?.cancel();
    participantsSub=m.participantsStream.listen((parts){
      if(!mounted) return;
      // Active copy first: dedupe keeps first-seen, and the
      // joined snapshot can be staler than the active one.
      final snapshot=dedupeCallParticipants(
        [...parts.active,...parts.joined],(r)=>r.id);
      // Merge, never replace wholesale: the stream snapshot
      // does not carry listener join/audio/video updates, so a
      // stale snapshot arriving after mergeRemote would wipe a
      // known videoEnabled=true and the remote stays black.
      // Known-true flags survive a snapshot; only explicit
      // leave/video-off listener events clear them.
      final known={for(final r in remotes) r.id:r};
      final now=DateTime.now();
      int? listenerAge(String id){
        final at=_remoteListenerAt[id];
        return at==null ? null : now.difference(at).inMilliseconds;
      }
      _snapshotSeen=true;
      _snapshotIds
        ..clear()
        ..addAll(snapshot.map((r)=>r.id));
      final all=[
        for(final r in snapshot)
          if(known[r.id]!=null)
            r.copyWith(
              audioEnabled:mergeRemoteFlags(
                snapshotAudio:r.audioEnabled,
                snapshotVideo:r.videoEnabled,
                knownAudio:known[r.id]!.audioEnabled,
                knownVideo:known[r.id]!.videoEnabled,
                listenerAgeMs:listenerAge(r.id)).audio,
              videoEnabled:mergeRemoteFlags(
                snapshotAudio:r.audioEnabled,
                snapshotVideo:r.videoEnabled,
                knownAudio:known[r.id]!.audioEnabled,
                knownVideo:known[r.id]!.videoEnabled,
                listenerAgeMs:listenerAge(r.id)).video)
          else r,
        // Listener-known participants missing from the snapshot
        // stay only while that join event is fresh; after that
        // the snapshot wins, so a peer who left never lingers
        // as a stale tile or a VideoView rebind target.
        for(final r in remotes)
          if(shouldRetainRemote(
              inSnapshot:_snapshotIds.contains(r.id),
              listenerPresent:joinedIds.contains(r.id),
              listenerAgeMs:listenerAge(r.id)) &&
            !_snapshotIds.contains(r.id)) r,
      ];
      // Gone from both: cancel any pending rebind for them.
      for(final r in remotes){
        if(!all.any((x)=>x.id==r.id)) {
          joinedIds.remove(r.id);
          _cancelRemoteRebind(r.id);
        }
      }
      joinedIds.addAll(parts.joined.map((r)=>r.id));
      RtkRemoteParticipant? pick;
      for(final r in all){ if(r.videoEnabled){ pick=r; break; } }
      final hadRemote=remotes.isNotEmpty;
      setState((){ remotes=all; remoteVideo=pick; });
      if(pick!=null &&
          !known.values.any((r)=>r.id==pick!.id && r.videoEnabled)) {
        scheduleRemoteRebind(pick.id);
      }
      if(all.isNotEmpty && !hadRemote) publishMedia();
      maybeStartTimer(); _notePeerPresent();
      // Audio devices often only list once a remote joins; route
      // to speaker/earpiece then if the join-time attempt found none.
      if(all.isNotEmpty && !speakerApplied) applySpeaker(speaker,quiet:true);
    },onError:(_){});
    // Data Saver and calls (problem 13): the camera is
    // NEVER started off by Data Saver - a video call opens
    // with video exactly as the student chose. Lowering
    // call video quality from the phone is not possible
    // with realtimekit_core 0.1.6: RtkMeetingInfo carries
    // only enableAudio/enableVideo, and RtkLocalUserApi has
    // no quality/bitrate/resolution setter (checked in the
    // SDK source). Video quality is set by the RealtimeKit
    // preset on the server (RtkVideoConfig quality/frame
    // rate in the participant permissions), so a Data Saver
    // call rendition needs a backend preset/token change,
    // not a client change. Until then Data Saver governs
    // media, and call controls stay exactly as approved.
    _initStartedAt=DateTime.now();
    logCall('init-started','videoOn=$videoOn muted=$muted '
      'prepared=$prepared');
    ensureCallService(force:true);
    m.init(
      CallSdkAdapter.meetingInfo(token:token,
        // Prepared ringing init publishes NOTHING before Accept,
        // whatever the start-muted/camera preferences are; the
        // join-time publish enforces the student's choice.
        enableAudio:prepared ? false : wantAudio,
        enableVideo:prepared ? false : wantVideo,
        displayName:ApiClient.instance.myName),
      // NOT a join trigger: 0.1.6 drops these callbacks entirely,
      // and joining from onSuccess would join before native init
      // completes anyway. Only onMeetingInitCompleted joins (see
      // CallJoinGate), with one long-stop join if it never fires.
      onSuccess:()=>joinGate.onInitCallback(),
      onError:(e){
        logCall('failed','init ${e?.message ?? 'unknown error'}');
        if(prepared && !acceptStarted){
          joinGate.markInitFailed(); _prepared=false; return; }
        fail('Call could not connect: '
          '${e?.message ?? 'unknown error'}');
      });
    // One long-stop only: if init-completed has not arrived in
    // 5s, attempt a single join (held while ringing). No periodic
    // spam before init completes (that wedged the singleton).
    joinLongStopTimer?.cancel();
    joinLongStopTimer=Timer(CallJoinGate.longStopDelay,(){
      if(ended || !mounted || joined) return;
      if(joinGate.onLongStopTimeout()) joinRoom(via:'long-stop');
    });
  }
  void joinRoom({String via='init-completed'}){
    final m=meeting;
    if(m==null || ended) return;
    joinRetryTimer?.cancel();
    logCall('join-attempt','attempt ${joinGate.attempts} via=$via '
      'initCompleted=${joinGate.initCompleted}');
    // A join that produces neither success nor failure waits out
    // the full stall window, then gets exactly one retry. A
    // second stall fails the call plainly instead of spamming
    // joinRoom at a wedged singleton.
    joinStallTimer?.cancel();
    joinStallTimer=Timer(CallJoinGate.stallDelay,(){
      if(ended || !mounted || joined) return;
      if(joinGate.onJoinStalled()){
        joinRoom(via:'stall-retry');
      } else if(joinGate.joinInFlight){
        logCall('failed','join stalled twice, giving up');
        stopRingback();
        if(!mediaFailed){
          mediaFailed=true;
          fail('Call could not connect. Check your connection '
            'and call again.');
        }
      }
    });
    m.joinRoom(
      onSuccess:onJoined,
      onError:handleJoinFailed);
  }
  void handleJoinFailed(dynamic e){
    if(ended || joined) return;
    joinStallTimer?.cancel();
    logCall('failed','join attempt ${joinGate.attempts} '
      '${e?.message ?? e}');
    // Retry only on this explicit failure, bounded, with the
    // gate's backoff. If init-completed has not arrived yet its
    // signal can still join: the gate resets pre-init attempts
    // when it lands, so this never latches shut.
    if(joinGate.onJoinFailed()){
      joinRetryTimer?.cancel();
      joinRetryTimer=Timer(joinGate.retryDelay,(){
        if(!ended && mounted && joinGate.onRetry()) {
          joinRoom(via:'failure-retry');
        }
      });
      return;
    }
    if(!joinGate.initCompleted) return;
    if(!mediaFailed) {
      mediaFailed=true;
      fail('Call could not connect: ${e?.message ?? 'unknown error'}');
    }
  }
  /// Publish exactly what the student chose. Init defaults can
  /// land muted/black when the permission prompt raced SDK init,
  /// which is one-way silence on the other phone. Runs on join
  /// and again at 800ms/2s. Deliberately NOT run from the self
  /// audio/video listener: muted/videoOn mirror that listener,
  /// so re-enabling there would fight the student's own mute.
  void publishMedia({bool warnErrors=false}){
    if(_publishQueued) return;
    _publishQueued=true;
    _mediaQueue.run(() async {
      _publishQueued=false;
      _publishMediaNow(warnErrors:warnErrors);
    }).catchError((_)=>null);
  }
  void _publishMediaNow({bool warnErrors=false}){
    final self=meeting?.localUser;
    if(self==null || !joined || ended) return;
    if(warnErrors){
      // Native grant is truth; SDK flags default false (see
      // callPermissionWarn) and must never warn on their own.
      if(callPermissionWarn(nativeGranted:nativeMicGranted)) {
        selfListener.onNoMic();
      }
      if(wantVideo &&
          callPermissionWarn(nativeGranted:nativeCameraGranted)) {
        selfListener.onNoCamera();
      }
    }
    // Single-flight + minimum interval: enable spam from retry
    // ticks and remote events can restart acquisition.
    final now=DateTime.now();
    if(publishInFlight) return;
    if(lastPublishAt!=null &&
        now.difference(lastPublishAt!).inMilliseconds<700) return;
    // Intent vs CONFIRMED state, never the localUser snapshot:
    // it defaults false on call 1 and can stay stale-true from
    // a previous call, which made retries no-op while nothing
    // published. Enable unconditionally until the self
    // listener confirms. Direct localUserApis futures: the
    // void wrappers drop them, so native PlatformExceptions
    // were unhandled and invisible; onResult never fires on
    // success and never fires on native error either.
    final api=self.localUserApis;
    final jobs=<Future<void>>[];
    if(wantAudio && !selfAudioConfirmed) {
      jobs.add(api.enableAudio().then((_)=>logCall(
        'enable-audio','ok confirmed=$selfAudioConfirmed'))
        .catchError((Object e){
          logCall('enable-audio','error=$e');
          if(warnErrors &&
              callPermissionWarn(nativeGranted:nativeMicGranted)) {
            warn('Microphone could not start. Check the '
              'microphone permission and call again.');
          }
        }));
    }
    if(!wantAudio && selfAudioConfirmed) {
      jobs.add(api.disableAudio().catchError((Object e)=>
        logCall('disable-audio','error=$e')));
    }
    if(wantVideo && !selfVideoConfirmed) {
      jobs.add(api.enableVideo().then((_)=>logCall(
        'enable-video','ok confirmed=$selfVideoConfirmed'))
        .catchError((Object e){
          logCall('enable-video','error=$e');
          if(warnErrors &&
              callPermissionWarn(nativeGranted:nativeCameraGranted)) {
            warn('Camera could not start. Check the camera '
              'permission and call again.');
          }
        }));
    }
    if(!wantVideo && selfVideoConfirmed) {
      jobs.add(api.disableVideo().catchError((Object e)=>
        logCall('disable-video','error=$e')));
    }
    if(jobs.isEmpty) return;
    publishInFlight=true; lastPublishAt=now;
    Future.wait(jobs).whenComplete(()=>publishInFlight=false);
  }
  void onJoined(){
    if(!mounted || ended) return;
    _cancelJoinTimers();
    // SDK reports join via callback and room listener: run once.
    if(!joinGate.onJoined()) return;
    mediaFailed=false; connectTimer?.cancel();
    final acceptMs=_acceptAt==null ? -1
      : DateTime.now().difference(_acceptAt!).inMilliseconds;
    logCall('joined','attempt ${joinGate.attempts} '
      'acceptToJoinedMs=$acceptMs');
    setState(()=>joined=true);
    if(!widget.incoming && answeredAt==null && mounted &&
        serverStatus!='declined' && serverStatus!='no_answer') {
      // Calling... until the server confirms the other phone is
      // ringing; only then Ringing... (pollStatus owns that).
      setState(()=>status=outgoingCallStatus(
        serverStatus ?? 'calling',widget.kind));
      // Joining the room changes the audio route/mode and can
      // kill the ringback tone started before it: restart it so
      // the caller actually hears ringing until answer.
      stopRingback(); startRingback();
    }
    joinedAtLocal=DateTime.now();
    if(startTimerOnJoin(incoming:widget.incoming,
            acceptStarted:acceptStarted) && answeredAt==null){
      // Connecting until the peer is in the room: maybeStartTimer
      // starts counting then (bounded fallback inside), instead
      // of counting about 30s of silence from local join alone.
      if(mounted) setState(()=>status='Connecting...');
      maybeStartTimer();
      _mediaTimers.add(Timer(const Duration(milliseconds:3500),
        maybeStartTimer));
      // Tell the server once media really publishes
      // (maybePostJoined, from the self listener): the caller
      // timer/ringback wait for that, not the Accept tap or
      // room join alone. Bounded fallback so a lost self event
      // never rings forever.
      maybePostJoined();
      _mediaTimers.add(Timer(const Duration(milliseconds:2500),
        ()=>maybePostJoined(force:true)));
    }
    logCall('publish','wantAudio=$wantAudio wantVideo=$wantVideo');
    // RtkMeetingInfo.toMap drops displayName in 0.1.6, so the
    // peer would see a default name; set it explicitly.
    meeting?.localUser.setDisplayName(ApiClient.instance.myName)
      .catchError((_)=>null);
    ensureCallService();
    publishMedia(warnErrors:true);
    applySpeaker(speaker,quiet:true);
    // Enforce publish until the SDK reports chosen tracks on:
    // stopping at 2s left media to the SDK's slow renegotiation
    // about 30s later. Each tick no-ops once tracks are enabled.
    for(final ms in callPublishRetryMs){
      _mediaTimers.add(Timer(Duration(milliseconds:ms),(){
        if(!mounted || !joined || ended) return;
        if(!speakerApplied) applySpeaker(speaker,quiet:true);
        publishMedia();
        maybeStartTimer();
      }));
    }
  }
  /// Never sit on Connecting forever: if media has not joined in
  /// 25s, say so plainly and stop ringback (server ring expires
  /// at 45s; the student can end and call again).
  void armConnectTimeout(){
    connectTimer?.cancel();
    connectTimer=Timer(const Duration(seconds:25),(){
      if(ended || joined || !mounted) return;
      if(serverStatus!=null && isTerminalCallStatus(serverStatus!)) {
        return;
      }
      stopRingback();
      fail('Call could not connect. Check your connection and call again.');
    });
  }
  Future<void> start() async {
    try{
      // Permissions BEFORE ringing the other phone (audit 6):
      // mic denied aborts, camera denied falls back to voice.
      await requestCallPermissions();
      if(ended || !mounted) return;
      final gate=outgoingPermissionGate(mic:nativeMicGranted,
          camera:nativeCameraGranted,video:widget.kind=='video');
      if(gate=='abort'){
        stopRingback();
        if(mounted) setState(()=>status=
          'Microphone permission is off. Allow it and call again.');
        return;
      }
      if(gate=='voice'){
        wantVideo=false; videoOn=false; videoMode=false;
        warn('Camera permission is off, so this is a voice call.');
      }
      startRingback();
      final r=await ApiClient.instance.postJson('/api/call/start',
        {if(widget.peerId!=null)'peerId':widget.peerId,
         if(widget.groupId!=null)'groupId':widget.groupId,'kind':widget.kind}) as Map;
      meetingId='${r['meetingId']}';
      activeCallMeetingId.value=meetingId; _register();
      if(outgoingStartShouldAbort(ended:ended,mounted:mounted) ||
          _disposed){
        // End tapped (or screen disposed) while /api/call/start
        // was in flight: the server may already be ringing the
        // peer, so end it there and do nothing else. No
        // ringback, no poll timer, no _active registration of a
        // disposed state, no join.
        stopRingback();
        if(meetingId!=null && meetingId!.isNotEmpty &&
            meetingId!='null'){
          ApiClient.instance.postJson('/api/call/end',
            {'meetingId':meetingId}).catchError((_)=>null);
        }
        return;
      }
      if(meetingId=='null' || meetingId!.isEmpty ||
          '${r['token']}'.isEmpty || '${r['token']}'=='null'){
        if(mounted) setState(()=>status='Call could not start. Please try again.');
        return;
      }
      _register();
      if(mounted) setState(()=>status='Calling...');
      startRingback();
      pollStatus();
      armConnectTimeout();
      await joinWithToken('${r['token']}');
    }catch(e){ stopRingback();
      if(mounted && !ended) setState(()=>status='$e'); }
  }
  void pollStatus(){
    statusPoll?.cancel();
    // 1s while ringing/connecting so the caller leaves
    // Connecting within about a second of the receiver joining,
    // then every other tick (2s) once the timer runs: quota.
    _statusTicks=0;
    statusPoll=Timer.periodic(const Duration(seconds:1),(_) async {
      _statusTicks++;
      if(answeredAt!=null && _statusTicks.isOdd) return;
      // Background/locked: slower 5s poll, never blind to a
      // remote hang-up (audit 9). Cancel push is the fast path.
      if(WidgetsBinding.instance.lifecycleState!=
          AppLifecycleState.resumed && _statusTicks%5!=0) return;
      if(meetingId==null||ended) return;
      try{ final r=await ApiClient.instance.getJson('/api/call/status?meetingId=$meetingId') as Map;
        final s='${r['status']}'; serverStatus=s;
        // Peer hung up (or caller cancelled while connecting):
        // close instead of leaving a live timer over a dead call.
        // Our own end() sets ended first, so this is the peer.
        if(pollShouldClose(status:s,endedAt:r['endedAt']!=null,
            answered:answeredAt!=null)){
          if(isTerminalCallStatus(s) && answeredAt==null){
            _finishTerminal(s);
          } else {
            ended=true; stopRinging(); stopRingback();
            connectTimer?.cancel();
            statusPoll?.cancel(); elapsedTimer?.cancel();
            if(mounted) _closeSelf();
          }
          return;
        }
        if(r['endedAt']!=null && (answeredAt!=null || acceptStarted)){
          ended=true; stopRinging(); stopRingback();
          connectTimer?.cancel();
          statusPoll?.cancel(); elapsedTimer?.cancel();
          if(mounted) _closeSelf();
          return;
        }
        if(widget.incoming) return;
        final peerJoined=callPeerJoined(status:s,
          answeredAtMs:(r['answeredAt'] as num?)?.toInt(),
          joinedAtMs:(r['joinedAt'] as num?)?.toInt(),
          nowMs:DateTime.now().millisecondsSinceEpoch);
        if(peerJoined && answeredAt==null){
          answeredAt=DateTime.now(); startElapsed(); stopRingback();
        }
        if(mounted && !mediaFailed && answeredAt==null) {
          // Answered but media not joined yet: Connecting, with
          // ringback still sounding, never a running timer.
          setState(()=>status=s=='answered'
            ? 'Connecting...' : outgoingCallStatus(s,widget.kind));
        } else if(mounted && !mediaFailed && peerJoined) {
          setState(()=>status=outgoingCallStatus('answered',widget.kind));
        }
      }catch(_){}
    });
  }
  void startElapsed(){
    elapsedTimer?.cancel();
    elapsedTimer=Timer.periodic(const Duration(seconds:1),(_){
      if(answeredAt!=null && mounted){
        setState(()=>elapsed=
          formatCallElapsed(DateTime.now().difference(answeredAt!)));
      }
    });
  }
  Future<void> accept() async {
    if(acceptStarted || ended) return;
    acceptStarted=true; _acceptAt=DateTime.now();
    stopRinging();
    statusPoll?.cancel();
    // Incoming preferences shape the join, they never answered by
    // themselves: start muted / camera off publish exactly that.
    final media=initialCallMedia(kind:widget.kind,
      startMuted:startMuted,startVideoOff:startVideoOff);
    muted=!media.audio; videoOn=media.video; videoMode=media.video;
    wantAudio=media.audio; wantVideo=media.video;
    // Swap Accept/Decline for in-call controls immediately, not
    // after the join round trip.
    if(mounted) setState(()=>status='Connecting...');
    try{
      armConnectTimeout();
      pollStatus();
      // Prepared while ringing: join the room NOW and mark
      // answered in parallel. The old serial order (join POST,
      // permissions, teardown wait, init wait, join, publish
      // confirm, caller poll) was the 30s Connecting.
      final prepared=(_prepared ||
        (_prepareFuture!=null && await _prepareFuture!)) &&
        !joinGate.initFailed;
      if(ended || !mounted) return;
      if(prepared && meeting!=null && !ended){
        logCall('accept-join','prepared initCompleted='
          '${joinGate.initCompleted}');
        ApiClient.instance.postJson('/api/call/join',
          {'meetingId':meetingId}).catchError((Object e){
            logCall('accept-mark-answered','error=$e'); return null;});
        if(nativeMicGranted!=true ||
            (wantVideo && nativeCameraGranted!=true)) {
          // Prompt only when the ringing check said missing, and
          // WAIT for it: joining while the Android dialog is
          // open published nothing, and nothing republished
          // promptly after Allow.
          await requestCallPermissions();
          if(ended || !mounted) return;
          publishMedia();
        }
        // Accept releases the prepared connection: it never
        // starts token/init again when preparation succeeded.
        if(joinGate.releaseJoinHold()) {
          joinRoom(via:'accept-prepared');
        } else if(!joinGate.initCompleted) {
          // Init still in flight: its completion joins, and the
          // long-stop timer armed at init bounds the wait.
          logCall('accept-join','waiting init-completed');
        } else {
          logCall('accept-join','prepared already joining');
        }
        return;
      }
      if(meeting!=null){
        // Failed pre-connect left a dead meeting and a held/
        // failed gate: discard both or the fallback join
        // deadlocks on Connecting.
        final dead=meeting; meeting=null;
        try{ dead?.removeMeetingRoomEventListener(roomListener);
        }catch(_){}
        try{ dead?.removeSelfEventListener(selfListener); }catch(_){}
        try{ dead?.removeParticipantsEventListener(
          participantsListener); }catch(_){}
        participantsSub?.cancel(); participantsSub=null;
        _cancelJoinTimers();
        joinGate.reset();
        _prepared=false;
        // Serialize dead-meeting cleanup into _teardown and
        // WAIT for it (audit 7): a fresh init chained straight
        // after cleanNative* raced the previous native init.
        final cleanup=chainTeardown(_teardown,() async {
          final failed=
              await CallSdkAdapter.cleanNativeListeners(dead!);
          if(failed.isNotEmpty){
            logCall('teardown-clean-failed',
                'channels=${failed.join(',')}');
          }
        });
        _teardown=cleanup;
        try{ await cleanup.timeout(const Duration(seconds:12)); }
        catch(_){
          logCall('teardown-wait-timeout','fallback after 12s');
        }
      } else {
        joinGate.reset();
      }
      final r=await ApiClient.instance.postJson('/api/call/join',{'meetingId':meetingId}) as Map;
      if(ended || !mounted) return;
      if(mounted) setState(()=>status='Connecting...');
      // Timer + in-call controls start in onJoined, once media is
      // really joined, not on the join request alone.
      await joinWithToken('${r['token']}');
    }catch(e){
      acceptStarted=false;
      if(mounted) setState(()=>status='$e');
      pollIncomingStatus();
    }
  }
  Future<void> end(bool decline) async {
    ended=true; _serviceStarted=false;
    _native.invokeMethod('stopCallService').catchError((_)=>null); stopRinging(); stopRingback(); connectTimer?.cancel();
    _flushCallLogs();
    statusPoll?.cancel(); elapsedTimer?.cancel();
    _cancelJoinTimers();
    // dispose() leaves, cleans native listeners and releases.
    if(meetingId!=null){
      try{ await ApiClient.instance.postJson(
        decline?'/api/call/decline':'/api/call/end',{'meetingId':meetingId}); }catch(_){}
    }
    if(mounted) _closeSelf();
  }
  bool get ready{
    if(meeting==null || !joined){
      warn('The call is still connecting. Try again in a moment.');
      return false;
    }
    return true;
  }
  void toggleMute(){
    // Before media joins this is a real preference: init and the
    // join-time publish both honour it.
    if(meeting==null || !joined){
      wantAudio=muted; setState(()=>muted=!muted);
      return;
    }
    final api=meeting!.localUser.localUserApis;
    final target=!muted; wantAudio=!target;
    if(mounted) setState(()=>muted=target);
    // Serialized with publishMedia (audit 10); a stale toggle
    // whose intent already flipped again is skipped.
    _mediaQueue.run(() async {
      if(wantAudio==target) return;
      await (target ? api.disableAudio() : api.enableAudio());
    }).catchError((Object e){
        logCall('toggle-mute','error=$e');
        wantAudio=target;
        if(mounted) setState(()=>muted=!target);
        if(callPermissionWarn(nativeGranted:nativeMicGranted)) {
          warn('Microphone could not change. Check the '
            'microphone permission.');
        }
      });
  }
  Future<void> toggleVideo() async {
    final target=!videoOn; wantVideo=target;
    if(meeting==null || !joined){
      setState((){ videoOn=target; videoMode=target; });
      return;
    }
    final self=meeting!.localUser;
    if(target && nativeCameraGranted!=true){
      // Voice calls never asked for the camera: ask now, then try
      // to publish. Native grant is truth, not the SDK flag.
      try{
        final r=await _native.invokeMethod<Map>(
          'requestCallPermissions',{'video':true});
        if(r!=null && r['camera'] is bool) {
          nativeCameraGranted=r['camera'] as bool;
        }
      }catch(_){}
      if(!mounted) return;
    }
    if(target && !toggleVideoAllowed(nativeCameraGranted)){
      // Denied means denied: do not flip into a video state
      // that publishes nothing.
      wantVideo=false;
      if(mounted) setState((){ videoOn=false; videoMode=false; });
      warn('Camera permission is off, so they cannot see you. '
        'Allow the camera for MiddleSchools in your phone '
        'settings.');
      return;
    }
    final api=self.localUserApis;
    if(mounted) setState((){ videoOn=target; videoMode=target; });
    _mediaQueue.run(() async {
      if(wantVideo!=target) return;
      await (target ? api.enableVideo() : api.disableVideo());
      if(target) await ensureCallService(force:true);
    }).catchError((Object e){
        logCall('toggle-video','error=$e');
        wantVideo=!target;
        if(mounted) {
          setState((){ videoOn=!target; videoMode=!target; });
        }
        if(callPermissionWarn(
            nativeGranted:nativeCameraGranted)) {
          warn('Camera could not change. Check the camera '
            'permission.');
        }
      });
  }
  void flipCamera(){
    if(!ready) return;
    if(!videoOn){
      warn('Turn video on first, then flip the camera.');
      return;
    }
    try{ CallSdkAdapter.switchCamera(meeting!);
      logCall('flip-camera','requested'); }
    catch(e){ logCall('flip-camera','error=$e');
      warn('Camera could not flip. Try again.'); }
  }
  Future<void> applySpeaker(bool toSpeaker,{bool quiet=false}) =>
    _speakerQueue.run(()=>_applySpeakerNow(toSpeaker,quiet:quiet));
  Future<void> _applySpeakerNow(bool toSpeaker,{bool quiet=false}) async {
    final m=meeting; if(m==null) return;
    try{
      final devices=await m.localUser.getAudioDevices()
        .timeout(const Duration(seconds:1),
          onTimeout:()=>const <AudioDevice>[]);
      final want=toSpeaker?AudioDeviceType.speaker:AudioDeviceType.earpiece;
      AudioDevice? target;
      for(final d in devices){ if(d.type==want){ target=d; break; } }
      if(target==null){
        // Keep the chosen state; a later retry (remote joins) may
        // find the device. Flipping state here lied about routing.
        if(!quiet) warn(toSpeaker
          ? 'No speaker was found on this phone.'
          : 'No earpiece was found on this phone.');
        return;
      }
      // Native setAudioDevice never completes its result in
      // 0.1.6, so a timeout proves nothing: verify the selected
      // device before marking routing applied, else a later
      // retry (remote join, device change) must re-route.
      // A timeout must NOT read as completion: the old
      // .timeout(onTimeout:()=>null).then(completed=true) chain
      // resolved normally on timeout, so verification was dead
      // code and speakerApplied latched falsely.
      var completed=false;
      try{
        await m.localUser.setAudioDevice(target)
          .timeout(const Duration(seconds:1));
        completed=true;
      }catch(_){ completed=false; }
      String? selectedType;
      if(!completed){
        try{
          final selected=await m.localUser.getSelectedAudioDevice()
            .timeout(const Duration(seconds:1),
              onTimeout:()=>null);
          selectedType=selected?.type.name;
        }catch(_){}
      }
      final verified=speakerRouteVerified(
        setCompleted:completed,selectedType:selectedType,
        wantType:want.name);
      speakerApplied=verified;
      logCall('speaker','want=$want verified=$verified');
      if(mounted) setState(()=>speaker=toSpeaker);
    }catch(e){
      if(!quiet) warn('Speaker could not change: $e');
    }
  }
  void toggleSpeaker(){
    if(meeting==null || !joined){
      setState(()=>speaker=!speaker);
      return;
    }
    speakerApplied=false;
    final target=!speaker;
    setState(()=>speaker=target);
    applySpeaker(target);
  }
  String _participantKey(RtkRemoteParticipant r)=>
    (r.customParticipantId!=null && r.customParticipantId!.isNotEmpty)
      ? r.customParticipantId! : r.userId;
  void showReaction(String senderId,String name,String reaction){
    final key=reactionKey(senderId,ApiClient.instance.myId);
    if(key==null) return;
    _reactionTimers[key]?.cancel();
    if(mounted) setState(()=>reactions[key]=reaction);
    _reactionTimers[key]=Timer(const Duration(seconds:4),(){
      if(mounted) setState(()=>reactions.remove(key));
    });
  }
  /// Reactions ride the SDK broadcast channel to every joined
  /// participant; the sender tile shows it locally at once.
  void sendReaction(String reaction){
    if(!ready) return;
    try{
      meeting!.participants.broadcastMessage('ms-reaction',{
        'reaction':reaction,
        'senderId':ApiClient.instance.myId,
        'name':ApiClient.instance.myName});
      showReaction(ApiClient.instance.myId,
        ApiClient.instance.myName,reaction);
    }catch(e){ warn('Reaction could not send: $e'); }
  }
  Set<String> get _inCallIds=>{ApiClient.instance.myId,
    if(widget.peerId!=null) widget.peerId!,
    for(final r in remotes) ...[_participantKey(r),r.userId]};
  void openAddParticipant(){
    if(meetingId==null || meetingId!.isEmpty){
      warn('The call is still starting. Try again in a moment.');
      return;
    }
    showModalBottomSheet<void>(context:context,
      backgroundColor:const Color(0xFF141416),
      shape:const RoundedRectangleBorder(
        borderRadius:BorderRadius.vertical(top:Radius.circular(24))),
      isScrollControlled:true,
      builder:(_)=>_AddParticipantSheet(meetingId:meetingId!,
        excludeIds:_inCallIds,
        onInvited:(name)=>warn('Ringing $name...')));
  }
  void openParticipants(){
    showModalBottomSheet<void>(context:context,
      backgroundColor:const Color(0xFF141416),
      shape:const RoundedRectangleBorder(
        borderRadius:BorderRadius.vertical(top:Radius.circular(24))),
      isScrollControlled:true,
      builder:(sheet)=>SafeArea(child:Padding(
        padding:const EdgeInsets.fromLTRB(20,18,20,20),
        child:Column(mainAxisSize:MainAxisSize.min,
          crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('Participants',style:TextStyle(color:Colors.white,
            fontSize:19,fontWeight:FontWeight.w900)),
          const SizedBox(height:14),
          _participantRow(ApiClient.instance.myName,
            ApiClient.instance.userMedia(ApiClient.instance.user,'avatar'),
            muted:muted,video:videoOn,you:true),
          for(final r in remotes)
            _participantRow(r.name,r.picture,
              muted:!r.audioEnabled,video:r.videoEnabled),
          if(remotes.isEmpty) const Padding(
            padding:EdgeInsets.symmetric(vertical:8),
            child:Text('Nobody else has joined yet.',
              style:TextStyle(color:Colors.white60,fontSize:14))),
          const SizedBox(height:12),
          SizedBox(width:double.infinity,height:48,child:FilledButton(
            style:FilledButton.styleFrom(backgroundColor:Colors.white,
              foregroundColor:Colors.black,
              shape:RoundedRectangleBorder(
                borderRadius:BorderRadius.circular(14))),
            onPressed:(){ Navigator.pop(sheet); openAddParticipant(); },
            child:const Text('Add participant',
              style:TextStyle(fontWeight:FontWeight.w900)))),
        ]))));
  }
  Widget _participantRow(String name,String? avatar,
      {required bool muted,required bool video,bool you=false})=>Padding(
    padding:const EdgeInsets.symmetric(vertical:7),
    child:Row(children:[
      MsAvatar(name:name,imageUrl:avatar,radius:21),
      const SizedBox(width:12),
      Expanded(child:Text(you?'$name (You)':name,
        style:TextStyle(color:callNameColor(name),fontSize:16,
          fontWeight:FontWeight.w800),
        overflow:TextOverflow.ellipsis)),
      Icon(video?ExpoIcons.videocam_rounded
          :ExpoIcons.videocam_off_rounded,
        color:Colors.white54,size:20),
      const SizedBox(width:10),
      Icon(muted?ExpoIcons.mic_off_rounded:ExpoIcons.mic_rounded,
        color:muted?MsColors.red:Colors.white54,size:20),
    ]));
  /// More sheet: every row is a real control. No screen share or
  /// effects rows, because this app has neither to offer.
  void openMore(){
    showModalBottomSheet<void>(context:context,
      backgroundColor:const Color(0xFF141416),
      shape:const RoundedRectangleBorder(
        borderRadius:BorderRadius.vertical(top:Radius.circular(24))),
      builder:(sheet)=>SafeArea(child:Padding(
        padding:const EdgeInsets.fromLTRB(12,14,12,16),
        child:Column(mainAxisSize:MainAxisSize.min,children:[
          _moreRow(ExpoIcons.people,'Participants',(){
            Navigator.pop(sheet); openParticipants(); }),
          _moreRow(ExpoIcons.person_add,'Add participant',(){
            Navigator.pop(sheet); openAddParticipant(); }),
          _moreRow(videoOn?ExpoIcons.videocam_off_rounded
              :ExpoIcons.videocam_rounded,
            videoOn?'Turn video off':'Turn video on',(){
              Navigator.pop(sheet); toggleVideo(); }),
          if(videoOn) _moreRow(ExpoIcons.cameraswitch_outlined,
            'Flip camera',(){ Navigator.pop(sheet); flipCamera(); }),
          _moreRow(speaker?ExpoIcons.volume_off_rounded
              :ExpoIcons.volume_up_rounded,
            speaker?'Use earpiece':'Use speaker',(){
              Navigator.pop(sheet); toggleSpeaker(); }),
          const Divider(color:Colors.white12,height:24),
          Row(mainAxisAlignment:MainAxisAlignment.center,children:[
            _reactionButton(ExpoIcons.favorite,MsColors.red,'heart',
              'Send heart reaction',sheet),
            const SizedBox(width:28),
            _reactionButton(ExpoIcons.thumb_up,MsColors.yellow,
              'thumbsUp','Send thumbs up reaction',sheet),
          ]),
        ]))));
  }
  Widget _moreRow(IconData icon,String label,VoidCallback onTap)=>
    ListTile(leading:Icon(icon,color:Colors.white,size:24),
      title:Text(label,style:const TextStyle(color:Colors.white,
        fontSize:16,fontWeight:FontWeight.w700)),
      onTap:onTap,shape:RoundedRectangleBorder(
        borderRadius:BorderRadius.circular(14)));
  Widget _reactionButton(IconData icon,Color color,String reaction,
      String label,BuildContext sheet)=>Semantics(button:true,
    label:label,child:InkWell(
      onTap:(){ Navigator.pop(sheet); sendReaction(reaction); },
      customBorder:const CircleBorder(),
      child:Container(width:58,height:58,
        decoration:const BoxDecoration(shape:BoxShape.circle,
          color:Color(0xFF232326)),
        child:Icon(icon,color:color,size:27))));

  bool get _ringing=>showAcceptDecline(incoming:widget.incoming,
    acceptStarted:acceptStarted,answered:answeredAt!=null);
  bool get _group=>isGroupCall(groupId:widget.groupId,
    remoteCount:remotes.length);
  CallLayout get _layout=>callLayout(incomingRinging:_ringing,
    group:_group,videoMode:videoMode,remoteVideo:remoteVideo!=null);
  String get _subtitle=>callHeaderSubtitle(
    timerRunning:answeredAt!=null && !reconnecting,status:status,elapsed:elapsed);
  String? get _peerPicture{
    if(widget.peerAvatar!=null && widget.peerAvatar!.isNotEmpty) {
      return widget.peerAvatar;
    }
    for(final r in remotes){
      if(r.picture!=null && r.picture!.isNotEmpty) return r.picture;
    }
    return null;
  }
  static const _bg=Color(0xFF0A0A0B);
  static const _circle=Color(0xFF1E1E20);
  Widget _cornerButton(IconData icon,String label,VoidCallback onTap)=>
    Semantics(button:true,label:label,child:InkWell(onTap:onTap,
      customBorder:const CircleBorder(),
      child:Container(width:44,height:44,
        decoration:const BoxDecoration(shape:BoxShape.circle,
          color:Color(0x99000000)),
        child:Icon(icon,color:Colors.white,size:21))));
  Widget _header()=>Padding(
    padding:const EdgeInsets.fromLTRB(16,10,16,0),
    child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
      _cornerButton(ExpoIcons.keyboard_arrow_down,'Minimise call',
        widget.onMinimise),
      Expanded(child:Column(children:[
        // Caller/receiver colour on the live screen: the peer
        // name carries their stable colour, like group tiles.
        Text(widget.peerName,textAlign:TextAlign.center,
          style:TextStyle(color:callNameColor(widget.peerName),
            fontSize:19,fontWeight:FontWeight.w800,
            shadows:const[Shadow(color:Colors.black54,blurRadius:8)]),
          overflow:TextOverflow.ellipsis),
        const SizedBox(height:2),
        Text(_subtitle,textAlign:TextAlign.center,
          style:const TextStyle(color:Colors.white70,fontSize:14,
            fontWeight:FontWeight.w600,
            shadows:[Shadow(color:Colors.black54,blurRadius:8)])),
      ])),
      _cornerButton(
        _group?ExpoIcons.people:ExpoIcons.person_add,
        _group?'Participants':'Add participant',
        _group?openParticipants:openAddParticipant),
    ]));
  Widget _islandButton(String id){
    final (icon,label,onTap,active,isEnd)=switch(id){
      'more'=>(ExpoIcons.more_horiz,'More options',openMore,false,false),
      'video'=>(videoOn?ExpoIcons.videocam_rounded
          :ExpoIcons.videocam_off_rounded,
        videoOn?'Turn video off':'Turn video on',
        ()=>toggleVideo(),false,false),
      'speaker'=>(speaker?ExpoIcons.volume_up_rounded
          :ExpoIcons.volume_off_rounded,
        speaker?'Use earpiece':'Use speaker',
        toggleSpeaker,speaker,false),
      'mute'=>(muted?ExpoIcons.mic_off_rounded:ExpoIcons.mic_rounded,
        muted?'Unmute':'Mute',toggleMute,muted,false),
      _=>(ExpoIcons.call_end,'End call',()=>end(false),false,true),
    };
    return Semantics(button:true,label:label,child:InkWell(
      onTap:onTap,customBorder:const CircleBorder(),
      child:Container(width:56,height:56,
        decoration:BoxDecoration(shape:BoxShape.circle,
          color:isEnd?MsColors.red
            :active?Colors.white:const Color(0xFF2A2A2C)),
        child:Transform.rotate(
          angle:isEnd?2.35:0,
          child:Icon(icon,size:26,
            color:active&&!isEnd?Colors.black:Colors.white)))));
  }
  Widget _island()=>Container(
    padding:const EdgeInsets.symmetric(horizontal:10,vertical:9),
    decoration:BoxDecoration(color:const Color(0xE61A1A1C),
      borderRadius:BorderRadius.circular(999),
      boxShadow:const[BoxShadow(color:Color(0x66000000),
        blurRadius:24,offset:Offset(0,10))]),
    child:Row(mainAxisSize:MainAxisSize.min,children:[
      for(final id in callIslandControls(_layout)) ...[
        _islandButton(id),
        if(id!=callIslandControls(_layout).last)
          const SizedBox(width:10),
      ],
    ]));
  Widget _bigAvatar()=>Container(
    decoration:BoxDecoration(shape:BoxShape.circle,
      border:Border.all(color:callNameColor(widget.peerName),
        width:3.5),
      boxShadow:[BoxShadow(
        color:callNameColor(widget.peerName).withValues(alpha:0.45),
        blurRadius:26,offset:const Offset(0,8))]),
    child:MsAvatar(name:widget.peerName,
      imageUrl:_peerPicture,radius:88));
  Widget _voiceStage()=>Column(children:[
    _header(),
    const Spacer(),
    _bigAvatar(),
    const Spacer(),
    Padding(padding:const EdgeInsets.only(bottom:26),child:_island()),
  ]);
  Widget _selfView()=>Stack(clipBehavior:Clip.none,children:[
    Container(width:108,height:144,
      decoration:BoxDecoration(borderRadius:BorderRadius.circular(16),
        color:const Color(0xFF232326),
        border:Border.all(
          color:callNameColor(ApiClient.instance.myName),width:2),
        boxShadow:const[BoxShadow(color:Color(0x66000000),
          blurRadius:18,offset:Offset(0,8))]),
      child:ClipRRect(borderRadius:BorderRadius.circular(16),
        child:(videoOn && meeting!=null)
          ? VideoView(key:ValueKey(selfVideoKey(sessionNo,_selfVideoEpoch)),
              isSelfParticipant:true)
          : Center(child:MsAvatar(name:ApiClient.instance.myName,
              imageUrl:ApiClient.instance
                .userMedia(ApiClient.instance.user,'avatar'),
              radius:30)))),
    Positioned(right:-14,top:8,child:Column(children:[
      _cornerButton(ExpoIcons.cameraswitch_outlined,'Flip camera',
        flipCamera),
      const SizedBox(height:8),
      // Sparkles in the image are effects; this app has no real
      // effects, so the button opens the real controls sheet
      // (video on/off, flip, participants, reactions) instead.
      _cornerButton(ExpoIcons.auto_awesome,'More call controls',
        openMore),
    ])),
  ]);
  Widget _videoStage()=>Stack(children:[
    Positioned.fill(child:remoteVideo!=null
      ? VideoView(key:ValueKey(callRemoteVideoKey(remoteVideo!.id,remoteVideo!.videoEnabled,remoteEpoch(remoteVideo!.id))),meetingParticipant:remoteVideo)
      : ColoredBox(color:_bg,child:Center(child:_bigAvatar()))),
    SafeArea(child:Column(children:[
      _header(),
      const Spacer(),
      Padding(padding:const EdgeInsets.fromLTRB(16,0,30,14),
        child:Align(alignment:Alignment.centerRight,
          child:_selfView())),
      Padding(padding:const EdgeInsets.only(bottom:26),
        child:_island()),
    ])),
  ]);
  Widget _reactionBadge(String? reaction)=>reaction==null
    ? const SizedBox.shrink()
    : Container(width:34,height:34,
        decoration:const BoxDecoration(shape:BoxShape.circle,
          color:Color(0xCC000000)),
        child:Icon(reaction=='heart'?ExpoIcons.favorite
            :ExpoIcons.thumb_up,
          color:reaction=='heart'?MsColors.red:MsColors.yellow,
          size:19));
  Widget _waveform()=>Row(mainAxisSize:MainAxisSize.min,children:[
    for(final h in const [7.0,13.0,9.0,15.0,8.0]) ...[
      Container(width:3,height:h,
        decoration:BoxDecoration(color:const Color(0xFF4DA3FF),
          borderRadius:BorderRadius.circular(2))),
      const SizedBox(width:2.5),
    ],
  ]);
  Widget _tile({required String name,required String? picture,
      required bool tileMuted,required bool speaking,
      required String? reaction,Widget? video,bool you=false}) {
    final videoTile=_layout==CallLayout.groupVideo && video!=null;
    return Container(
      decoration:BoxDecoration(color:const Color(0xFF141416),
        borderRadius:BorderRadius.circular(14),
        border:Border.all(
          color:speaking?const Color(0xFF2E7CF6):Colors.transparent,
          width:2)),
      child:ClipRRect(borderRadius:BorderRadius.circular(12),
        child:Stack(children:[
          if(videoTile) Positioned.fill(child:video),
          if(videoTile)
            Positioned(left:10,bottom:8,right:10,child:Text(name,
              style:TextStyle(color:callNameColor(name),fontSize:15,
                fontWeight:FontWeight.w800,
                shadows:const[Shadow(color:Colors.black,blurRadius:6)]),
              overflow:TextOverflow.ellipsis)),
          if(!videoTile) Center(child:Column(
            mainAxisAlignment:MainAxisAlignment.center,children:[
            MsAvatar(name:name,imageUrl:picture,radius:34),
            const SizedBox(height:6),
            if(speaking) ...[_waveform(),const SizedBox(height:4)],
            Text(name,textAlign:TextAlign.center,
              style:TextStyle(color:callNameColor(name),fontSize:16,
                fontWeight:FontWeight.w800),
              overflow:TextOverflow.ellipsis,maxLines:1),
            if(you) const Text('You',
              style:TextStyle(color:Colors.white60,fontSize:12.5,
                fontWeight:FontWeight.w600)),
          ])),
          if(tileMuted) Positioned(top:6,left:0,right:0,
            child:Center(child:Container(width:26,height:26,
              decoration:const BoxDecoration(shape:BoxShape.circle,
                color:Color(0xCC000000)),
              child:const Icon(ExpoIcons.mic_off_rounded,
                color:Colors.white,size:15)))),
          Positioned(left:8,bottom:8,child:_reactionBadge(reaction)),
        ])));
  }
  Widget _groupStage(){
    final tiles=<Widget>[
      for(final r in remotes) _tile(name:r.name,picture:r.picture,
        tileMuted:!r.audioEnabled,speaking:activeSpeakerId==r.id,
        reaction:reactions[_participantKey(r)] ??
          reactions[r.userId] ?? reactions[r.name],
        video:r.videoEnabled
          ? VideoView(key:ValueKey(callRemoteVideoKey(r.id,r.videoEnabled,remoteEpoch(r.id))),meetingParticipant:r) : null),
      _tile(name:ApiClient.instance.myName,
        picture:ApiClient.instance
          .userMedia(ApiClient.instance.user,'avatar'),
        tileMuted:muted,speaking:false,reaction:reactions['me'],
        video:(videoOn && meeting!=null)
          ? VideoView(key:ValueKey(selfVideoKey(sessionNo,_selfVideoEpoch)),
              isSelfParticipant:true) : null,
        you:true),
    ];
    return Column(children:[
      _header(),
      Expanded(child:Padding(
        padding:const EdgeInsets.fromLTRB(12,14,12,10),
        child:GridView.builder(
          itemCount:tiles.length,
          gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount:callGridColumns(tiles.length),
            crossAxisSpacing:6,mainAxisSpacing:6,
            childAspectRatio:0.84),
          itemBuilder:(_,i)=>tiles[i]))),
      Padding(padding:const EdgeInsets.only(bottom:26),
        child:_island()),
    ]);
  }
  Widget _preferencePill(IconData icon,String label,bool selected,
      VoidCallback onTap)=>Semantics(button:true,label:label,
    selected:selected,child:InkWell(onTap:onTap,
      borderRadius:BorderRadius.circular(999),
      child:Container(
        padding:const EdgeInsets.symmetric(horizontal:16,vertical:10),
        decoration:BoxDecoration(
          color:selected?Colors.white:_circle,
          borderRadius:BorderRadius.circular(999)),
        child:Row(mainAxisSize:MainAxisSize.min,children:[
          Icon(icon,size:18,
            color:selected?Colors.black:Colors.white),
          const SizedBox(width:8),
          Text(label,style:TextStyle(
            color:selected?Colors.black:Colors.white,
            fontSize:14,fontWeight:FontWeight.w700)),
        ]))));
  Widget _answerButton(IconData icon,String label,Color color,
      VoidCallback onTap)=>Semantics(button:true,label:label,
    child:InkWell(onTap:onTap,borderRadius:BorderRadius.circular(20),
    child:Column(mainAxisSize:MainAxisSize.min,children:[
      Container(width:72,height:72,
          decoration:BoxDecoration(shape:BoxShape.circle,color:color,
            boxShadow:[BoxShadow(color:color.withValues(alpha:0.45),
              blurRadius:24,offset:const Offset(0,8))]),
          child:Transform.rotate(
            angle:color==MsColors.red?2.35:0,
            child:Icon(icon,color:Colors.white,size:32))),
      const SizedBox(height:8),
      Text(label,style:const TextStyle(color:Colors.white,
        fontSize:14,fontWeight:FontWeight.w700)),
    ])));
  Widget _incomingStage()=>Column(children:[
    _header(),
    const Spacer(),
    _bigAvatar(),
    const Spacer(),
    Wrap(alignment:WrapAlignment.center,spacing:10,runSpacing:10,
      children:[
        _preferencePill(ExpoIcons.mic_off_rounded,'Start muted',
          startMuted,()=>setState(()=>startMuted=!startMuted)),
        if(widget.kind=='video')
          _preferencePill(ExpoIcons.videocam_off_rounded,
            'Turn off video',startVideoOff,
            ()=>setState(()=>startVideoOff=!startVideoOff)),
      ]),
    const SizedBox(height:30),
    Padding(padding:const EdgeInsets.fromLTRB(44,0,44,30),
      child:Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,
        children:[
          _answerButton(ExpoIcons.call_end,'Decline',MsColors.red,
            ()=>end(true)),
          _answerButton(ExpoIcons.call_rounded,'Accept',
            const Color(0xFF22C55E),accept),
        ])),
  ]);
  Widget _miniPill()=>SafeArea(child:Padding(
    padding:const EdgeInsets.fromLTRB(12,8,12,0),
    child:Material(color:Colors.transparent,child:InkWell(
      onTap:_expand,borderRadius:BorderRadius.circular(999),
      child:Container(
        padding:const EdgeInsets.fromLTRB(8,7,8,7),
        decoration:BoxDecoration(color:const Color(0xF21A1A1C),
          borderRadius:BorderRadius.circular(999),
          boxShadow:const[BoxShadow(color:Color(0x66000000),
            blurRadius:22,offset:Offset(0,8))]),
        child:Row(children:[
          MsAvatar(name:widget.peerName,imageUrl:_peerPicture,
            radius:19),
          const SizedBox(width:10),
          Expanded(child:Column(
            crossAxisAlignment:CrossAxisAlignment.start,
            mainAxisSize:MainAxisSize.min,children:[
            Text(widget.peerName,
              style:TextStyle(color:callNameColor(widget.peerName),
                fontSize:14.5,fontWeight:FontWeight.w800),
              overflow:TextOverflow.ellipsis),
            Text(_subtitle,
              style:const TextStyle(color:Colors.white60,
                fontSize:12,fontWeight:FontWeight.w600)),
          ])),
          if(_ringing) ...[
            _miniButton(ExpoIcons.call_end,'Decline call',
              MsColors.red,()=>end(true)),
            const SizedBox(width:8),
            _miniButton(ExpoIcons.call_rounded,'Accept call',
              const Color(0xFF22C55E),accept),
          ] else ...[
            _miniButton(muted?ExpoIcons.mic_off_rounded
                :ExpoIcons.mic_rounded,
              muted?'Unmute':'Mute',const Color(0xFF2A2A2C),
              toggleMute),
            const SizedBox(width:8),
            _miniButton(ExpoIcons.call_end,'End call',MsColors.red,
              ()=>end(false)),
          ],
        ]))))));
  Widget _miniButton(IconData icon,String label,Color color,
      VoidCallback onTap)=>Semantics(button:true,label:label,
    child:InkWell(onTap:onTap,customBorder:const CircleBorder(),
      child:Container(width:42,height:42,
        decoration:BoxDecoration(shape:BoxShape.circle,color:color),
        child:Transform.rotate(
          angle:color==MsColors.red?2.35:0,
          child:Icon(icon,color:Colors.white,size:20)))));
  @override Widget build(BuildContext c){
    if(_duplicate) {
      return widget.minimised ? const SizedBox.shrink()
        : const Scaffold(backgroundColor:_bg,body:SizedBox.expand());
    }
    if(widget.minimised) {
      return Align(alignment:Alignment.topCenter,child:_miniPill());
    }
    final layout=_layout;
    return PopScope(canPop:_allowPop,
      onPopInvokedWithResult:(didPop,_){
        if(!didPop) widget.onMinimise();
      },
      child:Scaffold(backgroundColor:_bg,
        body:layout==CallLayout.video
          ? _videoStage()
          : SafeArea(child:switch(layout){
              CallLayout.incoming=>_incomingStage(),
              CallLayout.groupVoice||CallLayout.groupVideo=>
                _groupStage(),
              _=>_voiceStage(),
            })));
  }
}

/// Add participant: real friends list, real /api/call/invite. The
/// server rings the invitee into this same meeting and enforces
/// friends-only, premium-only and blocks; rows already in the call
/// never show, non-premium friends show why they cannot join.
class _AddParticipantSheet extends StatefulWidget {
  final String meetingId; final Set<String> excludeIds;
  final void Function(String name) onInvited;
  const _AddParticipantSheet({required this.meetingId,
    required this.excludeIds,required this.onInvited});
  @override State<_AddParticipantSheet> createState()=>
    _AddParticipantSheetState();
}
class _AddParticipantSheetState extends State<_AddParticipantSheet> {
  late final Future<dynamic> _future=
    ApiClient.instance.getJson('/api/friends');
  final Set<String> _invited={};
  final Set<String> _inviting={};
  bool _premium(Map f)=>msIsPremiumUser(
    Map<String,dynamic>.from(f));
  Future<void> _invite(Map f) async {
    final id='${f['id']}';
    setState(()=>_inviting.add(id));
    try{
      await ApiClient.instance.postJson('/api/call/invite',
        {'meetingId':widget.meetingId,'userId':id});
      if(!mounted) return;
      setState((){ _inviting.remove(id); _invited.add(id); });
      widget.onInvited('${f['name'] ?? 'friend'}');
    }catch(e){
      if(!mounted) return;
      setState(()=>_inviting.remove(id));
      snack(context,'$e');
    }
  }
  @override Widget build(BuildContext c)=>SafeArea(child:Padding(
    padding:const EdgeInsets.fromLTRB(20,18,20,20),
    child:Column(mainAxisSize:MainAxisSize.min,
      crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Add participant',style:TextStyle(color:Colors.white,
        fontSize:19,fontWeight:FontWeight.w900)),
      const SizedBox(height:4),
      const Text('Only your friends can join. Their phone will ring.',
        style:TextStyle(color:Colors.white60,fontSize:13.5)),
      const SizedBox(height:14),
      Flexible(child:FutureBuilder<dynamic>(future:_future,
        builder:(c,snap){
          if(snap.connectionState!=ConnectionState.done) {
            return const Padding(padding:EdgeInsets.all(24),
              child:Center(child:CircularProgressIndicator(
                color:Colors.white)));
          }
          if(snap.hasError || snap.data is! Map) {
            return const Padding(padding:EdgeInsets.all(16),
              child:Text('Friends could not load. Check your '
                'connection.',style:TextStyle(color:Colors.white70,
                fontWeight:FontWeight.w700)));
          }
          final friends=(((snap.data as Map)['friends'] as List?)??[])
            .map((e)=>Map<String,dynamic>.from(e as Map))
            .where((f)=>!widget.excludeIds.contains('${f['id']}'))
            .toList();
          if(friends.isEmpty) {
            return const Padding(padding:EdgeInsets.all(16),
              child:Text('No other friends to add. Only your '
                'friends can join this call.',
                style:TextStyle(color:Colors.white70,
                  fontWeight:FontWeight.w700)));
          }
          return ListView(shrinkWrap:true,children:[
            for(final f in friends) Padding(
              padding:const EdgeInsets.symmetric(vertical:7),
              child:Row(children:[
                MsAvatar(name:'${f['name'] ?? 'Student'}',
                  imageUrl:ApiClient.instance.userMedia(f,'avatar'),
                  radius:21),
                const SizedBox(width:12),
                Expanded(child:Column(
                  crossAxisAlignment:CrossAxisAlignment.start,
                  children:[
                  Text('${f['name'] ?? 'Student'}',
                    style:const TextStyle(color:Colors.white,
                      fontSize:15.5,fontWeight:FontWeight.w800),
                    overflow:TextOverflow.ellipsis),
                  Text(_premium(f)
                      ? [f['classLevel'],f['school']]
                          .where((v)=>v!=null && '$v'.isNotEmpty)
                          .join(' - ')
                      : 'Premium only - calls are premium to premium',
                    style:const TextStyle(color:Colors.white54,
                      fontSize:12.5),
                    overflow:TextOverflow.ellipsis),
                ])),
                const SizedBox(width:10),
                FilledButton(
                  style:FilledButton.styleFrom(
                    backgroundColor:Colors.white,
                    foregroundColor:Colors.black,
                    disabledBackgroundColor:const Color(0xFF2A2A2C),
                    disabledForegroundColor:Colors.white54,
                    shape:RoundedRectangleBorder(
                      borderRadius:BorderRadius.circular(999))),
                  onPressed:(!_premium(f) ||
                      _invited.contains('${f['id']}') ||
                      _inviting.contains('${f['id']}'))
                    ? null : ()=>_invite(f),
                  child:Text(_invited.contains('${f['id']}')
                      ? 'Invited'
                      : _inviting.contains('${f['id']}')
                        ? 'Ringing...' : 'Invite',
                    style:const TextStyle(
                      fontWeight:FontWeight.w900))),
              ])),
          ]);
        })),
    ])));
}

class _RoomListener extends RtkMeetingRoomEventListener {
  final void Function() onInitCompleted;
  final void Function(MeetingError) onInitFailed;
  final void Function(MeetingError) onJoinFailed;
  final void Function() onJoinCompleted;
  final void Function(SocketConnectionState) onSocket;
  final void Function() onLeaveCompleted;
  final void Function() onEnded;
  _RoomListener({required this.onInitCompleted,required this.onInitFailed,
    required this.onJoinFailed,required this.onJoinCompleted,
    required this.onSocket,required this.onLeaveCompleted,
    required this.onEnded});
  @override void onMeetingInitCompleted()=>onInitCompleted();
  @override void onMeetingInitFailed(MeetingError error)=>onInitFailed(error);
  @override void onMeetingRoomJoinCompleted()=>onJoinCompleted();
  @override void onMeetingRoomJoinFailed(MeetingError error)=>onJoinFailed(error);
  @override void onSocketConnectionUpdate(SocketConnectionState s)=>
    onSocket(s);
  @override void onMeetingRoomLeaveCompleted()=>onLeaveCompleted();
  @override void onMeetingEnded()=>onEnded();
}

class _SelfListener extends RtkSelfEventListener {
  final void Function(bool) onAudio;
  final void Function(bool) onVideo;
  final void Function() onNoMic;
  final void Function() onNoCamera;
  final void Function(RtkSelfParticipant) onSelfUpdate;
  final void Function() onAudioDevices;
  _SelfListener({required this.onAudio,required this.onVideo,
    required this.onNoMic,required this.onNoCamera,
    required this.onSelfUpdate,required this.onAudioDevices});
  @override void onAudioUpdate(bool isEnabled)=>onAudio(isEnabled);
  @override void onVideoUpdate(bool isEnabled)=>onVideo(isEnabled);
  @override void onUpdate(RtkSelfParticipant p)=>onSelfUpdate(p);
  @override void onAudioDevicesUpdated(List<AudioDevice> d)=>
    onAudioDevices();
  @override void onAudioDeviceChanged(AudioDevice d)=>onAudioDevices();
  @override void onMeetingRoomJoinedWithoutMicPermission()=>onNoMic();
  @override void onMeetingRoomJoinedWithoutCameraPermission()=>onNoCamera();
}

class _ParticipantsListener extends RtkParticipantsEventListener {
  final void Function(RtkRemoteParticipant,bool) onParticipantChanged;
  final void Function(RtkRemoteParticipant?) onActiveSpeaker;
  final void Function(String,Map<String,dynamic>) onBroadcast;
  _ParticipantsListener({required this.onParticipantChanged,
    required this.onActiveSpeaker,required this.onBroadcast});
  @override void onParticipantJoin(RtkRemoteParticipant p)=>
    onParticipantChanged(p,true);
  @override void onParticipantLeave(RtkRemoteParticipant p)=>
    onParticipantChanged(p,false);
  // The isEnabled argument is authoritative; the participant
  // snapshot flags can lag it, so stamp it onto the copy.
  @override void onAudioUpdate(RtkRemoteParticipant p,bool e)=>
    onParticipantChanged(p.copyWith(audioEnabled:e),true);
  @override void onVideoUpdate(RtkRemoteParticipant p,bool e)=>
    onParticipantChanged(p.copyWith(videoEnabled:e),true);
  @override void onActiveSpeakerChanged(
      RtkRemoteParticipant? participant)=>onActiveSpeaker(participant);
  @override void onNewBroadcastMessage(
      String type,Map<String,dynamic> payload)=>onBroadcast(type,payload);
}
