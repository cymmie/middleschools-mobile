import 'dart:async';
import '../../host/expo_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:realtimekit_core/realtimekit_core.dart';
import 'package:record/record.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import 'call_join_gate.dart';

/// Approved Premium call UI: black screen, MiddleSchools Premium
/// header with PREMIUM pill, end-to-end encrypted, You preview card,
/// big green initials circle, name, calling status and timer,
/// HD Video and Voice clear pills, Speaker Video Mute Flip End.
/// Signalling is the real backend; media is RealtimeKit with the
/// backend-issued participant token. No secret reaches the app.
///
/// Correction 1: typed realtimekit_core 0.1.6 API only. The room is
/// joined only after meeting init completes, signalled by
/// RtkMeetingRoomEventListener.onMeetingInitCompleted. The init()
/// onSuccess callback fires as soon as the native init call returns,
/// BEFORE native init completes, so joining from it joins too early,
/// the join is dropped and the phone never enters the room: no
/// audio/video published or received, silence at both ends (the
/// 2026-12-27 silent-call root cause). CallJoinGate owns the
/// sequencing, including bounded retries after a failed join.
/// Audio starts enabled,
/// video only for video calls. Controls use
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

class CallScreen extends StatefulWidget {
  final String peerName; final String? peerId; final String? groupId;
  final String kind; final String? meetingId; final bool incoming;
  /// Accept was tapped on the ringing notification: answer at once.
  final bool autoAccept;
  /// When the caller started ringing (epoch ms), for the 45s ring
  /// timeout. Null means ring for 45s from when this screen opens.
  final int? createdAtMs;
  const CallScreen({super.key,required this.peerName,this.peerId,this.groupId,
    this.kind='voice',this.meetingId,this.incoming=false,
    this.autoAccept=false,this.createdAtMs});
  @override State<CallScreen> createState()=>_CallScreenState();
}
class _CallScreenState extends State<CallScreen> {
  RealtimekitClient? meeting;
  String? meetingId; String status='Connecting...'; bool ended=false;
  Timer? statusPoll; Timer? elapsedTimer; Timer? ringTimer;
  Timer? connectTimer; bool ringbackOn=false;
  bool acceptStarted=false; bool speakerApplied=false;
  static const _native=MethodChannel('middleschools/calls');
  DateTime? answeredAt; String elapsed='00:00';
  bool muted=false; bool videoOn=true; bool speaker=true;
  bool joined=false; bool mediaFailed=false;
  final CallJoinGate joinGate=CallJoinGate();
  Timer? joinFallbackTimer; Timer? joinRetryTimer;
  RtkRemoteParticipant? remoteVideo;
  StreamSubscription<RtkParticipants>? participantsSub;
  late final _RoomListener roomListener=_RoomListener(
    onInitCompleted:(){
      if(joinGate.onInitCompleted()) joinRoom();
    },
    onInitFailed:(e)=>fail('Call could not connect: ${e.message}'),
    onJoinFailed:handleJoinFailed,
    onJoinCompleted:onJoined);
  late final _SelfListener selfListener=_SelfListener(
    onAudio:(enabled){ if(mounted) setState(()=>muted=!enabled); },
    onVideo:(enabled){ if(mounted) setState(()=>videoOn=enabled); },
    onNoMic:()=>warn('Microphone permission is off, so they cannot '
      'hear you. Allow the microphone for MiddleSchools in your '
      'phone settings, then call again.'),
    onNoCamera:()=>warn('Camera permission is off, so they cannot '
      'see you. Allow the camera for MiddleSchools in your phone '
      'settings, then call again.'));
  @override void initState(){super.initState();meetingId=widget.meetingId;
    videoOn=widget.kind=='video';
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
      if(widget.autoAccept){
        WidgetsBinding.instance.addPostFrameCallback((_)=>accept());
      }
    }
    else { status='Calling...'; start(); } }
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
    Navigator.pop(context);
  }
  /// While ringing, watch the server: caller hang-up, decline on
  /// another device, or expiry closes this screen and stops the
  /// ringtone instead of ringing on over a dead call.
  void pollIncomingStatus(){
    statusPoll?.cancel();
    statusPoll=Timer.periodic(const Duration(seconds:2),(_) async {
      if(meetingId==null || ended || acceptStarted) return;
      try{
        final r=await ApiClient.instance
          .getJson('/api/call/status?meetingId=$meetingId') as Map;
        final s='${r['status']}';
        if(s=='declined' || s=='no_answer' || r['endedAt']!=null ||
            s=='answered'){
          stopRinging(); ended=true; statusPoll?.cancel();
          if(mounted) Navigator.pop(context);
        }
      }catch(_){}
    });
  }
  @override void dispose(){
    stopRinging(); stopRingback(); connectTimer?.cancel();
    _native.invokeMethod('clearCallUi').catchError((_)=>null);
    statusPoll?.cancel(); elapsedTimer?.cancel();
    joinFallbackTimer?.cancel(); joinRetryTimer?.cancel();
    participantsSub?.cancel();
    final m=meeting; meeting=null;
    try{ m?.removeMeetingRoomEventListener(roomListener); }catch(_){}
    try{ m?.removeSelfEventListener(selfListener); }catch(_){}
    // Leave, then clean native listeners as the SDK prescribes, so a
    // later call in the same app session can init again.
    try{
      m?.leaveRoom(onSuccess:(){
        try{ m?.cleanAllNativeListeners(); }catch(_){}
      },onError:(_){
        try{ m?.cleanAllNativeListeners(); }catch(_){}
      });
    }catch(_){
      try{ m?.cleanAllNativeListeners(); }catch(_){}
    }
    super.dispose();
  }
  String get initials {
    final parts=widget.peerName.trim().split(RegExp(r'\s+'));
    return parts.take(2).map((p)=>p.isEmpty?'':p[0].toUpperCase()).join();
  }
  void warn(String msg){ if(mounted) snack(context,msg); }
  void fail(String msg){
    if(mounted){ setState(()=>status=msg); snack(context,msg); }
  }
  /// Ask for the microphone before joining (record plugin prompts
  /// for RECORD_AUDIO). Camera has no permission plugin in this
  /// app, so camera/mic state is also checked on the SDK local
  /// user after init/join and surfaced clearly.
  Future<bool> requestMic() async {
    final recorder=AudioRecorder();
    try{ return await recorder.hasPermission(); }
    catch(_){ return false; }
    finally{ recorder.dispose(); }
  }
  /// Ask for microphone (and camera on video calls) BEFORE joining,
  /// through MainActivity, so RealtimeKit publishes real tracks
  /// instead of joining muted/black when the permission prompt
  /// raced SDK init. Falls back to the record plugin for the mic.
  Future<void> requestCallPermissions() async {
    var mic=false; var camera=widget.kind!='video';
    try{
      final r=await _native.invokeMethod<Map>('requestCallPermissions',
        {'video':widget.kind=='video'});
      mic=r?['mic']==true; camera=camera || r?['camera']==true;
    }catch(_){}
    if(!mic) mic=await requestMic();
    if(!mic) warn('Microphone permission is off, so they cannot '
      'hear you. Allow the microphone for MiddleSchools and call again.');
    if(!camera) selfListener.onNoCamera();
  }
  Future<void> joinWithToken(String token) async {
    if(token.isEmpty || token=='null'){
      fail('Call could not connect. Please call again.');
      return;
    }
    await requestCallPermissions();
    if(ended || !mounted) return;
    final m=RealtimekitClient();
    meeting=m;
    m.addMeetingRoomEventListener(roomListener);
    m.addSelfEventListener(selfListener);
    participantsSub?.cancel();
    participantsSub=m.participantsStream.listen((parts){
      if(!mounted) return;
      final all=[...parts.joined,...parts.active];
      RtkRemoteParticipant? pick;
      for(final r in all){ if(r.videoEnabled){ pick=r; break; } }
      setState(()=>remoteVideo=pick);
      // Audio devices often only list once a remote joins; route
      // to speaker/earpiece then if the join-time attempt found none.
      if(all.isNotEmpty && !speakerApplied) applySpeaker(speaker,quiet:true);
    },onError:(_){});
    m.init(
      RtkMeetingInfo(authToken:token,enableAudio:true,
        enableVideo:widget.kind=='video',
        displayName:ApiClient.instance.myName),
      // NOT a join trigger: this fires before native init completes.
      // Joining here was the silent-call bug. Only the room
      // listener's onMeetingInitCompleted joins (see CallJoinGate),
      // with a long-stop fallback if that listener never fires.
      onSuccess:(){
        joinGate.onInitCallback();
        joinFallbackTimer?.cancel();
        joinFallbackTimer=Timer(const Duration(seconds:10),(){
          if(!ended && mounted && joinGate.onFallbackTimeout()) {
            joinRoom();
          }
        });
      },
      onError:(e)=>fail('Call could not connect: '
        '${e?.message ?? 'unknown error'}'));
  }
  void joinRoom(){
    final m=meeting;
    if(m==null || ended) return;
    m.joinRoom(
      onSuccess:onJoined,
      onError:handleJoinFailed);
  }
  void handleJoinFailed(dynamic e){
    if(ended || joined) return;
    final retry=joinGate.onJoinFailed();
    if(retry){
      joinRetryTimer?.cancel();
      joinRetryTimer=Timer(const Duration(seconds:2),(){
        if(!ended && mounted && joinGate.onRetry()) joinRoom();
      });
      return;
    }
    // No retry left (or init not completed yet, in which case the
    // init-completed signal still joins): only surface a failure
    // once init completed and attempts are exhausted.
    if(joinGate.initCompleted && !mediaFailed) {
      mediaFailed=true;
      fail('Call could not connect: ${e?.message ?? 'unknown error'}');
    }
  }
  void onJoined(){
    if(!mounted || ended) return;
    joinFallbackTimer?.cancel(); joinRetryTimer?.cancel();
    // SDK reports join via callback and room listener: run once.
    if(!joinGate.onJoined()) return;
    mediaFailed=false; connectTimer?.cancel();
    setState(()=>joined=true);
    if(!widget.incoming && answeredAt==null && mounted) {
      setState(()=>status='Ringing...'); }
    if(showAcceptDecline(incoming:widget.incoming,
              acceptStarted:acceptStarted,answered:answeredAt!=null)){
      answeredAt=DateTime.now(); startElapsed();
      if(mounted) setState(()=>status=
        widget.kind=='video'?'Video calling...':'Voice calling...');
    }
    final self=meeting?.localUser;
    if(self!=null){
      if(!self.isMicrophonePermissionGranted) selfListener.onNoMic();
      if(widget.kind=='video' && !self.isCameraPermissionGranted) {
        selfListener.onNoCamera();
      }
      // Publish explicitly: init defaults can land muted/black when
      // the permission prompt raced SDK init, which is one-way
      // silence on the other phone. Only when the student has not
      // muted / turned video off themselves.
      if(!muted && !self.audioEnabled) self.enableAudio(onResult:(e){
        if(e!=null) warn('Microphone: ${e.message}');
      });
      if(widget.kind=='video' && videoOn && !self.videoEnabled) {
        self.enableVideo(onResult:(e){
          if(e!=null) warn('Camera: ${e.message}');
        });
      }
    }
    applySpeaker(speaker,quiet:true);
    // Route again shortly after join; the device list can be empty
    // in the first moments and a silent miss leaves earpiece audio.
    for(final ms in [800,2000]){
      Future.delayed(Duration(milliseconds:ms),(){
        if(mounted && joined && !ended && !speakerApplied) {
          applySpeaker(speaker,quiet:true);
        }
      });
    }
  }
  /// Never sit on Connecting forever: if media has not joined in
  /// 25s, say so plainly and stop ringback (server ring expires
  /// at 45s; the student can end and call again).
  void armConnectTimeout(){
    connectTimer?.cancel();
    connectTimer=Timer(const Duration(seconds:25),(){
      if(ended || joined || !mounted) return;
      stopRingback();
      fail('Call could not connect. Check your connection and call again.');
    });
  }
  Future<void> start() async {
    try{
      final r=await ApiClient.instance.postJson('/api/call/start',
        {if(widget.peerId!=null)'peerId':widget.peerId,
         if(widget.groupId!=null)'groupId':widget.groupId,'kind':widget.kind}) as Map;
      meetingId='${r['meetingId']}';
      if(meetingId=='null' || meetingId!.isEmpty ||
          '${r['token']}'.isEmpty || '${r['token']}'=='null'){
        if(mounted) setState(()=>status='Call could not start. Please try again.');
        return;
      }
      if(mounted) setState(()=>status='Calling...');
      startRingback();
      pollStatus();
      armConnectTimeout();
      await joinWithToken('${r['token']}');
    }catch(e){ if(mounted) setState(()=>status='$e'); }
  }
  void pollStatus(){
    statusPoll?.cancel();
    statusPoll=Timer.periodic(const Duration(seconds:2),(_) async {
      if(meetingId==null||ended) return;
      try{ final r=await ApiClient.instance.getJson('/api/call/status?meetingId=$meetingId') as Map;
        final s='${r['status']}';
        if(s=='answered' && answeredAt==null){
          answeredAt=DateTime.now(); startElapsed(); stopRingback();
        }
        if(s=='declined'||s=='no_answer') stopRingback();
        if(mounted && !mediaFailed) {
          setState(()=>status=outgoingCallStatus(s,widget.kind));
        }
        if(s=='declined'||s=='no_answer'){ statusPoll?.cancel(); }
      }catch(_){}
    });
  }
  void startElapsed(){
    elapsedTimer?.cancel();
    elapsedTimer=Timer.periodic(const Duration(seconds:1),(_){
      if(answeredAt!=null && mounted){
        final d=DateTime.now().difference(answeredAt!);
        setState(()=>elapsed='${d.inMinutes.toString().padLeft(2,'0')}:'
          '${(d.inSeconds%60).toString().padLeft(2,'0')}');
      }
    });
  }
  Future<void> accept() async {
    if(acceptStarted || ended) return;
    acceptStarted=true;
    stopRinging();
    statusPoll?.cancel();
    try{
      final r=await ApiClient.instance.postJson('/api/call/join',{'meetingId':meetingId}) as Map;
      if(mounted) setState(()=>status='Connecting...');
      armConnectTimeout();
      // Timer + in-call controls start in onJoined, once media is
      // really joined, not on the join request alone.
      await joinWithToken('${r['token']}');
    }catch(e){
      acceptStarted=false;
      if(mounted) setState(()=>status='$e');
    }
  }
  Future<void> end(bool decline) async {
    ended=true; stopRinging(); stopRingback(); connectTimer?.cancel();
    statusPoll?.cancel(); elapsedTimer?.cancel();
    joinFallbackTimer?.cancel(); joinRetryTimer?.cancel();
    // dispose() leaves the room and cleans native listeners.
    if(meetingId!=null){
      try{ await ApiClient.instance.postJson(
        decline?'/api/call/decline':'/api/call/end',{'meetingId':meetingId}); }catch(_){}
    }
    if(mounted) Navigator.pop(context);
  }
  bool get ready{
    if(meeting==null || !joined){
      warn('The call is still connecting. Try again in a moment.');
      return false;
    }
    return true;
  }
  void toggleMute(){
    if(!ready) return;
    final self=meeting!.localUser;
    final target=!muted;
    void done(e){
      if(e!=null){ warn('Microphone: ${e.message}'); return; }
      if(mounted) setState(()=>muted=target);
    }
    muted ? self.enableAudio(onResult:done)
          : self.disableAudio(onResult:done);
  }
  void toggleVideo(){
    if(!ready) return;
    final self=meeting!.localUser;
    if(!videoOn && !self.isCameraPermissionGranted){
      selfListener.onNoCamera();
      return;
    }
    final target=!videoOn;
    void done(e){
      if(e!=null){ warn('Camera: ${e.message}'); return; }
      if(mounted) setState(()=>videoOn=target);
    }
    videoOn ? self.disableVideo(onResult:done)
            : self.enableVideo(onResult:done);
  }
  void flipCamera(){
    if(!ready) return;
    if(!videoOn){
      warn('Turn video on first, then flip the camera.');
      return;
    }
    try{ meeting!.localUser.switchCamera(); }
    catch(e){ warn('Camera could not flip: $e'); }
  }
  Future<void> applySpeaker(bool toSpeaker,{bool quiet=false}) async {
    final m=meeting; if(m==null) return;
    try{
      final devices=await m.localUser.getAudioDevices();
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
      await m.localUser.setAudioDevice(target);
      speakerApplied=true;
      if(mounted) setState(()=>speaker=toSpeaker);
    }catch(e){
      if(!quiet) warn('Speaker could not change: $e');
    }
  }
  void toggleSpeaker(){
    if(!ready) return;
    speakerApplied=false;
    applySpeaker(!speaker);
  }
  Widget control(IconData icon,String label,VoidCallback onTap,
      {bool end=false,bool accept=false,bool active=false}) =>
    Column(mainAxisSize:MainAxisSize.min,children:[
      InkWell(onTap:onTap,customBorder:const CircleBorder(),child:Container(
        width:66,height:66,
        decoration:BoxDecoration(shape:BoxShape.circle,
          gradient:end
            ? const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,
                colors:[Color(0xFFFF6B6B),MsColors.red])
            : accept
              ? const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,
                  colors:[Color(0xFF2BD97B),Color(0xFF159947)])
              : active
                ? const LinearGradient(colors:[Colors.white,Color(0xFFEDEDEA)])
                : const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,
                    colors:[Color(0xFF2A2A2C),Color(0xFF151517)]),
          border:Border.all(color:end||accept||active?Colors.transparent:Colors.white24),
          boxShadow:end
            ? const[BoxShadow(color:Color(0x66FF4D4D),blurRadius:22,offset:Offset(0,8))]
            : accept
              ? const[BoxShadow(color:Color(0x5522C55E),blurRadius:22,offset:Offset(0,8))]
              : const[]),
        child:Icon(icon,color:active?MsColors.black:Colors.white,size:29))),
      const SizedBox(height:7),
      Text(label,style:const TextStyle(color:Colors.white,fontSize:13,
        fontWeight:FontWeight.w600)),
    ]);
  @override Widget build(BuildContext c)=>Scaffold(
    backgroundColor:Colors.black,
    body:Stack(children:[
      const Positioned.fill(child:DecoratedBox(decoration:BoxDecoration(
        gradient:RadialGradient(center:Alignment(0,-0.25),radius:1.15,
          colors:[Color(0xFF17251C),Colors.black])))),
      const Positioned(left:0,right:0,bottom:6,
        child:Opacity(opacity:0.55,child:MsArcs(height:64))),
      SafeArea(child:Padding(padding:const EdgeInsets.fromLTRB(20,14,20,18),
      child:Column(children:[
      Row(children:[
        ClipRRect(borderRadius:BorderRadius.circular(10),
          child:Image.asset('assets/icon/icon-512.png',width:46,height:46,fit:BoxFit.cover)),
        const SizedBox(width:12),
        const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('MiddleSchools Premium',
            style:TextStyle(color:Colors.white,fontSize:19,fontWeight:FontWeight.w800)),
          Row(children:[Icon(ExpoIcons.lock,size:14,color:Colors.white70),SizedBox(width:4),
            Text('End-to-end encrypted',style:TextStyle(color:Colors.white70,fontSize:13))]),
        ])),
        Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:6),
          decoration:BoxDecoration(color:MsColors.yellow,borderRadius:BorderRadius.circular(10)),
          child:const Text('PREMIUM',style:TextStyle(fontWeight:FontWeight.w900,fontSize:13))),
      ]),
      const SizedBox(height:18),
      Align(alignment:Alignment.centerRight,child:Container(
        width:118,height:158,
        decoration:BoxDecoration(borderRadius:BorderRadius.circular(18),
          gradient:const LinearGradient(begin:Alignment.topCenter,
            end:Alignment.bottomCenter,
            colors:[Color(0xFF333336),Color(0xFF171719)]),
          border:Border.all(color:Colors.white24),
          boxShadow:const[BoxShadow(color:Color(0x66000000),blurRadius:18,offset:Offset(0,8))]),
        child:Stack(children:[
          if(videoOn && joined)
            Positioned.fill(child:ClipRRect(
              borderRadius:BorderRadius.circular(18),
              child:const VideoView(isSelfParticipant:true)))
          else
            const Center(child:Icon(ExpoIcons.person_rounded,size:78,color:Colors.white38)),
          Positioned(left:8,bottom:8,child:Container(
            padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
            decoration:BoxDecoration(color:Colors.black54,borderRadius:BorderRadius.circular(8)),
            child:const Text('You',style:TextStyle(color:Colors.white,fontSize:13)))),
        ]))),
      if(remoteVideo!=null) ...[
        const SizedBox(height:14),
        Expanded(child:ClipRRect(borderRadius:BorderRadius.circular(20),
          child:VideoView(meetingParticipant:remoteVideo))),
        const SizedBox(height:16),
      ] else const Spacer(),
      if(remoteVideo==null) Container(width:176,height:176,padding:const EdgeInsets.all(5),
        decoration:BoxDecoration(shape:BoxShape.circle,
          border:Border.all(color:MsColors.green.withValues(alpha:0.45),width:2),
          boxShadow:const[BoxShadow(color:Color(0x4422C55E),blurRadius:44,spreadRadius:6)]),
        child:Container(decoration:const BoxDecoration(shape:BoxShape.circle,
            gradient:RadialGradient(center:Alignment(-0.35,-0.4),
              colors:[Color(0xFF11945F),Color(0xFF064E33)])),
          child:Center(child:Text(initials,
            style:const TextStyle(color:Colors.white,fontSize:64,
              fontWeight:FontWeight.w800,letterSpacing:1))))),
      const SizedBox(height:22),
      Text(widget.peerName,textAlign:TextAlign.center,
        style:const TextStyle(color:Colors.white,fontSize:35,fontWeight:FontWeight.w900,letterSpacing:-0.5)),
      const SizedBox(height:8),
      Text(status,style:const TextStyle(color:Colors.white70,fontSize:18)),
      const SizedBox(height:6),
      Text(elapsed,style:const TextStyle(color:Colors.white,fontSize:20)),
      const Spacer(),
      Row(mainAxisAlignment:MainAxisAlignment.center,children:[
        if(widget.kind=='video') ...[
          _pill(ExpoIcons.hd_outlined,'HD Video'),
          const SizedBox(width:10),
        ],
        _pill(ExpoIcons.graphic_eq_rounded,'Voice clear'),
      ]),
      const SizedBox(height:24),
      if(showAcceptDecline(incoming:widget.incoming,
              acceptStarted:acceptStarted,answered:answeredAt!=null))
        Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
          control(ExpoIcons.call_rounded,'Accept',accept,accept:true),
          control(ExpoIcons.call_end,'Decline',()=>end(true),end:true),
        ])
      else
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
          control(speaker?ExpoIcons.volume_up_rounded:ExpoIcons.volume_off_rounded,
            'Speaker',toggleSpeaker,active:speaker),
          control(videoOn?ExpoIcons.videocam_rounded:ExpoIcons.videocam_off_rounded,
            'Video',toggleVideo,active:!videoOn),
          control(muted?ExpoIcons.mic_off_rounded:ExpoIcons.mic_rounded,
            'Mute',toggleMute,active:muted),
          control(ExpoIcons.cameraswitch_outlined,'Flip',flipCamera),
          control(ExpoIcons.call_end,'End',()=>end(false),end:true),
        ]),
    ])))]));
  Widget _pill(IconData icon,String label)=>Container(
    padding:const EdgeInsets.symmetric(horizontal:16,vertical:9),
    decoration:BoxDecoration(borderRadius:BorderRadius.circular(24),
      border:Border.all(color:Colors.white24),color:const Color(0xFF141414)),
    child:Row(mainAxisSize:MainAxisSize.min,children:[
      Icon(icon,color:Colors.white,size:18),const SizedBox(width:8),
      Text(label,style:const TextStyle(color:Colors.white,fontSize:15))]));
}

class _RoomListener extends RtkMeetingRoomEventListener {
  final void Function() onInitCompleted;
  final void Function(MeetingError) onInitFailed;
  final void Function(MeetingError) onJoinFailed;
  final void Function() onJoinCompleted;
  _RoomListener({required this.onInitCompleted,required this.onInitFailed,
    required this.onJoinFailed,required this.onJoinCompleted});
  @override void onMeetingInitCompleted()=>onInitCompleted();
  @override void onMeetingInitFailed(MeetingError error)=>onInitFailed(error);
  @override void onMeetingRoomJoinCompleted()=>onJoinCompleted();
  @override void onMeetingRoomJoinFailed(MeetingError error)=>onJoinFailed(error);
}

class _SelfListener extends RtkSelfEventListener {
  final void Function(bool) onAudio;
  final void Function(bool) onVideo;
  final void Function() onNoMic;
  final void Function() onNoCamera;
  _SelfListener({required this.onAudio,required this.onVideo,
    required this.onNoMic,required this.onNoCamera});
  @override void onAudioUpdate(bool isEnabled)=>onAudio(isEnabled);
  @override void onVideoUpdate(bool isEnabled)=>onVideo(isEnabled);
  @override void onMeetingRoomJoinedWithoutMicPermission()=>onNoMic();
  @override void onMeetingRoomJoinedWithoutCameraPermission()=>onNoCamera();
}
