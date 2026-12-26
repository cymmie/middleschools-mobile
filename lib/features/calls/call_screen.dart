import 'dart:async';
import 'package:flutter/material.dart';
import 'package:realtimekit_core/realtimekit_core.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';

/// Approved Premium call UI: black screen, MiddleSchools Premium
/// header with PREMIUM pill, end-to-end encrypted, You preview card,
/// big green initials circle, name, calling status and timer,
/// HD Video and Voice clear pills, Speaker Video Mute Flip End.
/// Signalling is the real backend; media is RealtimeKit with the
/// backend-issued participant token. No secret reaches the app.
class CallScreen extends StatefulWidget {
  final String peerName; final String? peerId; final String? groupId;
  final String kind; final String? meetingId; final bool incoming;
  const CallScreen({super.key,required this.peerName,this.peerId,this.groupId,
    this.kind='voice',this.meetingId,this.incoming=false});
  @override State<CallScreen> createState()=>_CallScreenState();
}
class _CallScreenState extends State<CallScreen> {
  RealtimekitClient? meeting;
  String? meetingId; String status='Connecting...'; bool ended=false;
  Timer? poll; DateTime? answeredAt; String elapsed='00:00';
  bool muted=false; bool videoOn=true; bool speaker=true;
  @override void initState(){super.initState();meetingId=widget.meetingId;
    videoOn=widget.kind=='video';
    if(widget.incoming){ status='Incoming ${widget.kind} call'; }
    else { start(); } }
  @override void dispose(){ poll?.cancel(); super.dispose(); }
  String get initials {
    final parts=widget.peerName.trim().split(RegExp(r'\s+'));
    return parts.take(2).map((p)=>p.isEmpty?'':p[0].toUpperCase()).join();
  }
  Future<void> joinWithToken(String token) async {
    meeting=RealtimekitClient();
    meeting!.init(RtkMeetingInfo(authToken:token));
    meeting!.joinRoom();
    poll?.cancel();
    poll=Timer.periodic(const Duration(seconds:1),(_){
      if(answeredAt!=null && mounted){
        final d=DateTime.now().difference(answeredAt!);
        setState(()=>elapsed='${d.inMinutes.toString().padLeft(2,'0')}:'
          '${(d.inSeconds%60).toString().padLeft(2,'0')}');
      }
    });
  }
  Future<void> start() async {
    try{
      final r=await ApiClient.instance.postJson('/api/call/start',
        {if(widget.peerId!=null)'peerId':widget.peerId,
         if(widget.groupId!=null)'groupId':widget.groupId,'kind':widget.kind}) as Map;
      meetingId='${r['meetingId']}';
      setState(()=>status=widget.kind=='video'?'Video calling...':'Voice calling...');
      await joinWithToken('${r['token']}');
      pollStatus();
    }catch(e){ if(mounted) setState(()=>status='$e'); }
  }
  void pollStatus(){
    poll?.cancel();
    poll=Timer.periodic(const Duration(seconds:2),(_) async {
      if(meetingId==null||ended) return;
      try{ final r=await ApiClient.instance.getJson('/api/call/status?meetingId=$meetingId') as Map;
        final s='${r['status']}';
        if(s=='answered' && answeredAt==null){ answeredAt=DateTime.now(); joinWithTokenTick(); }
        if(mounted) setState(()=>status=s=='answered'
          ?(widget.kind=='video'?'Video calling...':'Voice calling...')
          :s=='declined'?'Call declined':s=='no_answer'?'No answer'
          :(widget.kind=='video'?'Video calling...':'Voice calling...'));
        if(s=='declined'||s=='no_answer'){ poll?.cancel(); }
      }catch(_){}
    });
  }
  void joinWithTokenTick(){
    poll?.cancel();
    poll=Timer.periodic(const Duration(seconds:1),(_){
      if(answeredAt!=null && mounted){
        final d=DateTime.now().difference(answeredAt!);
        setState(()=>elapsed='${d.inMinutes.toString().padLeft(2,'0')}:'
          '${(d.inSeconds%60).toString().padLeft(2,'0')}');
      }
    });
  }
  Future<void> accept() async {
    try{
      final r=await ApiClient.instance.postJson('/api/call/join',{'meetingId':meetingId}) as Map;
      setState(()=>status='Connecting...');
      await joinWithToken('${r['token']}');
      answeredAt=DateTime.now(); joinWithTokenTick();
      if(mounted) setState(()=>status=widget.kind=='video'?'Video calling...':'Voice calling...');
    }catch(e){ if(mounted) setState(()=>status='$e'); }
  }
  Future<void> end(bool decline) async {
    ended=true; poll?.cancel();
    try{ meeting?.leaveRoom(); }catch(_){}
    if(meetingId!=null){
      try{ await ApiClient.instance.postJson(
        decline?'/api/call/decline':'/api/call/end',{'meetingId':meetingId}); }catch(_){}
    }
    if(mounted) Navigator.pop(context);
  }
  /// Real media toggles through the RealtimeKit client when the
  /// installed SDK exposes them; state only changes on success.
  Future<bool> tryMedia(String action) async {
    if(meeting==null) return false;
    try{
      final dynamic m=meeting;
      final dynamic self=m.localUser ?? m.self;
      switch(action){
        case 'mute': muted?await self.enableAudio():await self.disableAudio(); break;
        case 'video': videoOn?await self.disableVideo():await self.enableVideo(); break;
        case 'flip': await self.switchCamera(); break;
        case 'speaker': await self.setSpeaker(speaker); break;
      }
      return true;
    }catch(_){ return false; }
  }
  Future<void> toggle(String action) async {
    final ok=await tryMedia(action);
    if(!mounted) return;
    if(!ok){ snack(context,'That control is not available on this device yet.'); return; }
    setState((){
      if(action=='mute') muted=!muted;
      if(action=='video') videoOn=!videoOn;
      if(action=='speaker') speaker=!speaker;
    });
  }
  Widget control(IconData icon,String label,VoidCallback onTap,{bool end=false}) =>
    Column(mainAxisSize:MainAxisSize.min,children:[
      InkWell(onTap:onTap,customBorder:const CircleBorder(),child:Container(
        width:64,height:64,
        decoration:BoxDecoration(shape:BoxShape.circle,
          color:end?MsColors.red:const Color(0xFF1C1C1E),
          border:Border.all(color:Colors.white24)),
        child:Icon(icon,color:Colors.white,size:28))),
      const SizedBox(height:6),
      Text(label,style:const TextStyle(color:Colors.white,fontSize:13)),
    ]);
  @override Widget build(BuildContext c)=>Scaffold(
    backgroundColor:Colors.black,
    body:SafeArea(child:Padding(padding:const EdgeInsets.fromLTRB(20,14,20,18),
      child:Column(children:[
      Row(children:[
        ClipRRect(borderRadius:BorderRadius.circular(10),
          child:Image.asset('assets/icon/icon-512.png',width:46,height:46,fit:BoxFit.cover)),
        const SizedBox(width:12),
        const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('MiddleSchools Premium',
            style:TextStyle(color:Colors.white,fontSize:19,fontWeight:FontWeight.w800)),
          Row(children:[Icon(Icons.lock,size:14,color:Colors.white70),SizedBox(width:4),
            Text('End-to-end encrypted',style:TextStyle(color:Colors.white70,fontSize:13))]),
        ])),
        Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:6),
          decoration:BoxDecoration(color:MsColors.yellow,borderRadius:BorderRadius.circular(10)),
          child:const Text('PREMIUM',style:TextStyle(fontWeight:FontWeight.w900,fontSize:13))),
      ]),
      const SizedBox(height:18),
      Align(alignment:Alignment.centerRight,child:Container(
        width:118,height:158,
        decoration:BoxDecoration(color:const Color(0xFF1C1C1E),
          borderRadius:BorderRadius.circular(18),
          border:Border.all(color:Colors.white24)),
        child:Stack(children:[
          const Center(child:Icon(Icons.person,size:72,color:Colors.white38)),
          Positioned(left:8,bottom:8,child:Container(
            padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
            decoration:BoxDecoration(color:Colors.black54,borderRadius:BorderRadius.circular(8)),
            child:const Text('You',style:TextStyle(color:Colors.white,fontSize:13)))),
        ]))),
      const Spacer(),
      Container(width:168,height:168,
        decoration:const BoxDecoration(shape:BoxShape.circle,
          gradient:RadialGradient(colors:[Color(0xFF0E7A4A),Color(0xFF064E33)])),
        child:Center(child:Text(initials,
          style:const TextStyle(color:Colors.white,fontSize:64,fontWeight:FontWeight.w800)))),
      const SizedBox(height:22),
      Text(widget.peerName,textAlign:TextAlign.center,
        style:const TextStyle(color:Colors.white,fontSize:34,fontWeight:FontWeight.w800)),
      const SizedBox(height:8),
      Text(status,style:const TextStyle(color:Colors.white70,fontSize:18)),
      const SizedBox(height:6),
      Text(elapsed,style:const TextStyle(color:Colors.white,fontSize:20)),
      const Spacer(),
      Row(mainAxisAlignment:MainAxisAlignment.center,children:[
        _pill(Icons.hd_outlined,widget.kind=='video'?'HD Video':'Voice call'),
        const SizedBox(width:10),
        _pill(Icons.graphic_eq,'Voice clear'),
      ]),
      const SizedBox(height:24),
      if(widget.incoming && answeredAt==null)
        Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
          control(Icons.call,'Accept',accept),
          control(Icons.call_end,'Decline',()=>end(true),end:true),
        ])
      else
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
          control(speaker?Icons.volume_up:Icons.volume_off,'Speaker',()=>toggle('speaker')),
          control(videoOn?Icons.videocam:Icons.videocam_off,'Video',()=>toggle('video')),
          control(muted?Icons.mic_off:Icons.mic,'Mute',()=>toggle('mute')),
          control(Icons.flip_camera_ios_outlined,'Flip',()=>toggle('flip')),
          control(Icons.call_end,'End',()=>end(false),end:true),
        ]),
    ]))));
  Widget _pill(IconData icon,String label)=>Container(
    padding:const EdgeInsets.symmetric(horizontal:16,vertical:9),
    decoration:BoxDecoration(borderRadius:BorderRadius.circular(24),
      border:Border.all(color:Colors.white24),color:const Color(0xFF141414)),
    child:Row(mainAxisSize:MainAxisSize.min,children:[
      Icon(icon,color:Colors.white,size:18),const SizedBox(width:8),
      Text(label,style:const TextStyle(color:Colors.white,fontSize:15))]));
}
