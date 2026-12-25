import 'dart:async';
import 'package:flutter/material.dart';
import 'package:realtimekit_core/realtimekit_core.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';

/// Premium call screen. Signalling is the real backend
/// (/api/call/start, join, end, decline, status, invite); media is
/// Cloudflare RealtimeKit via realtimekit_core with the participant
/// token issued by the backend. No secret ever reaches the app.
class CallScreen extends StatefulWidget {
  final String peerName; final String? peerId; final String? groupId;
  final String kind; final String? meetingId; final bool incoming;
  const CallScreen({super.key,required this.peerName,this.peerId,this.groupId,
    this.kind='voice',this.meetingId,this.incoming=false});
  @override State<CallScreen> createState()=>_CallScreenState();
}
class _CallScreenState extends State<CallScreen> {
  RealtimeKitClient? meeting;
  String? meetingId; String status='Connecting...'; bool ended=false;
  Timer? poll; DateTime? answeredAt; String elapsed='';
  @override void initState(){super.initState();meetingId=widget.meetingId;
    if(widget.incoming){ setState(()=>status='Incoming ${widget.kind} call'); }
    else { start(); } }
  @override void dispose(){ poll?.cancel(); super.dispose(); }
  Future<void> joinWithToken(String token) async {
    meeting=RealtimeKitClient();
    meeting!.init(RtkMeetingInfo(authToken:token));
    await meeting!.joinRoom();
    answeredAt=DateTime.now();
    poll?.cancel();
    poll=Timer.periodic(const Duration(seconds:1),(_){
      if(answeredAt!=null && mounted) setState(()=>
        elapsed='${DateTime.now().difference(answeredAt!).inMinutes}:'
        '${(DateTime.now().difference(answeredAt!).inSeconds%60).toString().padLeft(2,'0')}');
    });
  }
  Future<void> start() async {
    try{
      final r=await ApiClient.instance.postJson('/api/call/start',
        {if(widget.peerId!=null)'peerId':widget.peerId,
         if(widget.groupId!=null)'groupId':widget.groupId,'kind':widget.kind}) as Map;
      meetingId='${r['meetingId']}';
      setState(()=>status='Ringing...');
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
        if(s=='answered' && answeredAt==null){ answeredAt=DateTime.now(); }
        if(mounted) setState(()=>status=s=='answered'?'Connected $elapsed'
          :s=='declined'?'Call declined':s=='no_answer'?'No answer':'Ringing...');
        if(s=='declined'||s=='no_answer'){ poll?.cancel(); }
      }catch(_){}
    });
  }
  Future<void> accept() async {
    try{
      final r=await ApiClient.instance.postJson('/api/call/join',{'meetingId':meetingId}) as Map;
      setState(()=>status='Connecting...');
      await joinWithToken('${r['token']}');
      if(mounted) setState(()=>status='Connected');
    }catch(e){ if(mounted) setState(()=>status='$e'); }
  }
  Future<void> end(bool decline) async {
    ended=true; poll?.cancel();
    try{ await meeting?.leaveRoom(); }catch(_){}
    if(meetingId!=null){
      try{ await ApiClient.instance.postJson(
        decline?'/api/call/decline':'/api/call/end',{'meetingId':meetingId}); }catch(_){}
    }
    if(mounted) Navigator.pop(context);
  }
  Future<void> invite() async {
    final ctl=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Add friend to call'),
      content:TextField(controller:ctl,decoration:const InputDecoration(
        hintText:'Friend user ID from their profile')),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Invite'))]));
    if(ok==true && ctl.text.trim().isNotEmpty){
      try{ await ApiClient.instance.postJson('/api/call/invite',
        {'meetingId':meetingId,'userId':ctl.text.trim()});
        if(mounted) snack(context,'Invite ringing');
      }catch(e){ if(mounted) snack(context,'$e'); }
    }
  }
  @override Widget build(BuildContext c)=>Scaffold(
    backgroundColor:MsColors.black,
    body:SafeArea(child:Column(children:[
      const Spacer(),
      MsAvatar(name:widget.peerName,radius:52),
      const SizedBox(height:16),
      Text(widget.peerName,style:const TextStyle(color:Colors.white,fontSize:26,fontWeight:FontWeight.w800)),
      const SizedBox(height:8),
      Text(status,style:const TextStyle(color:Colors.white70)),
      const Spacer(),
      Row(mainAxisAlignment:MainAxisAlignment.center,children:[
        if(widget.incoming && answeredAt==null) ...[
          FloatingActionButton.large(backgroundColor:MsColors.green,
            onPressed:accept,child:const Icon(Icons.call,color:Colors.white)),
          const SizedBox(width:28),
          FloatingActionButton.large(backgroundColor:MsColors.red,
            onPressed:()=>end(true),child:const Icon(Icons.call_end,color:Colors.white)),
        ] else ...[
          FloatingActionButton(backgroundColor:Colors.white24,
            onPressed:meetingId==null?null:invite,
            child:const Icon(Icons.person_add_alt_outlined,color:Colors.white)),
          const SizedBox(width:28),
          FloatingActionButton.large(backgroundColor:MsColors.red,
            onPressed:()=>end(false),child:const Icon(Icons.call_end,color:Colors.white)),
        ],
      ]),
      const SizedBox(height:40),
    ])));
}
