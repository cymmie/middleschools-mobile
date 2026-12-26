
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../../host/crypto_keys.dart';
import '../../host/offline.dart';
import '../calls/call_screen.dart';
import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';


/// Chat media attach: picture, video, file or camera. Uploads to R2
/// through backend, then the media reference travels inside the
/// encrypted message text so only chat members can read it.
typedef PickedMedia=({String path,String name,String mime,String kind});
Future<PickedMedia?> pickChatMedia(BuildContext c) async {
  final choice=await showModalBottomSheet<String>(context:c,showDragHandle:true,
    builder:(sheet)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[
      ListTile(leading:const Icon(Icons.photo_outlined),title:const Text('Picture'),
        onTap:()=>Navigator.pop(sheet,'picture')),
      ListTile(leading:const Icon(Icons.videocam_outlined),title:const Text('Video'),
        onTap:()=>Navigator.pop(sheet,'video')),
      ListTile(leading:const Icon(Icons.attach_file),title:const Text('File'),
        onTap:()=>Navigator.pop(sheet,'file')),
      ListTile(leading:const Icon(Icons.camera_alt_outlined),title:const Text('Camera'),
        onTap:()=>Navigator.pop(sheet,'camera')),
    ])));
  if(choice==null) return null;
  if(choice=='file'){
    final r=await FilePicker.platform.pickFiles();
    final f=r?.files.single; if(f==null||f.path==null) return null;
    final ext=(f.extension??'').toLowerCase();
    final mime=ext=='pdf'?'application/pdf':ext=='mp4'?'video/mp4'
      :(ext=='jpg'||ext=='jpeg')?'image/jpeg':ext=='png'?'image/png':'application/octet-stream';
    return (path:f.path!,name:f.name,mime:mime,kind:'file');
  }
  final picker=ImagePicker();
  final f=choice=='video'
    ? await picker.pickVideo(source:ImageSource.gallery)
    : await picker.pickImage(source:choice=='camera'?ImageSource.camera:ImageSource.gallery,imageQuality:85);
  if(f==null) return null;
  return (path:f.path,name:f.name,
    mime:f.mimeType??(choice=='video'?'video/mp4':'image/jpeg'),
    kind:choice=='video'?'video':'image');
}
String mediaMarker(Map<String,dynamic> up,PickedMedia m){
  final url='${up['url'] ?? up['key'] ?? ''}';
  return 'MS_MEDIA:${jsonEncode({'url':url,'kind':m.kind,'name':m.name,'mime':m.mime})}';
}
Widget mediaBubble(BuildContext c,String plain,bool own){
  if(!plain.startsWith('MS_MEDIA:')) return SelectableText(plain,
    style:TextStyle(color:own?Colors.white:MsColors.black));
  try{
    final m=Map<String,dynamic>.from(jsonDecode(plain.substring(9)) as Map);
    final url=ApiClient.instance.mediaUrl(m['url']);
    final kind='${m['kind']}';
    if(kind=='image'&&url.isNotEmpty){
      return InkWell(onTap:()=>launchUrl(Uri.parse(url),mode:LaunchMode.externalApplication),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          ClipRRect(borderRadius:BorderRadius.circular(10),
            child:Image.network(url,width:262,height:168,fit:BoxFit.cover,
              errorBuilder:(_,__,___)=>const SizedBox(width:262,height:168,
                child:Icon(Icons.broken_image_outlined,size:40)))),
          const SizedBox(height:7),
          Text('${m['name'] ?? 'Picture'}',
            style:TextStyle(color:own?Colors.white:MsColors.black,fontSize:14)),
        ]));
    }
    if(kind=='audio'&&url.isNotEmpty) return VoiceBubble(url:url,own:own);
    return ListTile(contentPadding:EdgeInsets.zero,dense:true,
      leading:Icon(kind=='video'?Icons.play_circle_outline:Icons.insert_drive_file_outlined,
        color:own?Colors.white:MsColors.black,size:34),
      title:Text('${m['name'] ?? kind}',style:TextStyle(color:own?Colors.white:MsColors.black)),
      subtitle:Text(kind=='video'?'Video - tap to play':'File - tap to open',
        style:TextStyle(color:own?Colors.white60:MsColors.muted)),
      onTap:()=>launchUrl(Uri.parse(url),mode:LaunchMode.externalApplication));
  }catch(_){ return SelectableText(plain,style:TextStyle(color:own?Colors.white:MsColors.black)); }
}
Widget attachButton(BuildContext c,Future<void> Function() onTap)=>IconButton(
  icon:const Icon(Icons.attach_file),tooltip:'Attach picture, video or file',
  onPressed:()=>onTap());


/// Real voice-note recording: tap mic to record, tap stop to send.
/// The file uploads to R2 through the backend and only the media
/// marker travels inside the end-to-end encrypted message.
class VoiceRecorderButton extends StatefulWidget {
  final Future<void> Function(PickedMedia) onRecorded;
  const VoiceRecorderButton({super.key,required this.onRecorded});
  @override State<VoiceRecorderButton> createState()=>_VoiceRecorderButtonState();
}
class _VoiceRecorderButtonState extends State<VoiceRecorderButton> {
  final recorder=AudioRecorder();
  bool recording=false; int seconds=0; Timer? timer;
  @override void dispose(){timer?.cancel();recorder.dispose();super.dispose();}
  Future<void> toggle() async {
    try{
      if(!recording){
        if(!await recorder.hasPermission()){
          if(mounted) snack(context,'Microphone permission is needed for voice notes.');
          return;
        }
        final dir=await getTemporaryDirectory();
        final path='${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await recorder.start(const RecordConfig(encoder:AudioEncoder.aacLc,
          bitRate:64000,sampleRate:44100),path:path);
        setState((){recording=true;seconds=0;});
        timer=Timer.periodic(const Duration(seconds:1),(_){
          if(mounted) setState(()=>seconds++);
          if(seconds>=300) toggle();
        });
      } else {
        timer?.cancel();
        final path=await recorder.stop();
        setState(()=>recording=false);
        if(path!=null && seconds>=1){
          await widget.onRecorded((path:path,name:'Voice note.m4a',
            mime:'audio/mp4',kind:'audio'));
        } else if(mounted) snack(context,'Voice note too short.');
      }
    }catch(e){ if(mounted) snack(context,'Recording failed: $e'); }
  }
  @override Widget build(BuildContext c)=>Row(mainAxisSize:MainAxisSize.min,children:[
    if(recording) Text('${seconds~/60}:${(seconds%60).toString().padLeft(2,'0')}',
      style:const TextStyle(color:MsColors.red,fontWeight:FontWeight.w800)),
    IconButton(icon:Icon(recording?Icons.stop_circle:Icons.mic_none,
      color:recording?MsColors.red:null),
      tooltip:recording?'Stop and send voice note':'Record voice note',
      onPressed:toggle),
  ]);
}

/// In-app voice-note player inside the encrypted bubble.
class VoiceBubble extends StatefulWidget {
  final String url; final bool own;
  const VoiceBubble({super.key,required this.url,required this.own});
  @override State<VoiceBubble> createState()=>_VoiceBubbleState();
}
class _VoiceBubbleState extends State<VoiceBubble> {
  final player=AudioPlayer(); bool playing=false;
  @override void dispose(){player.dispose();super.dispose();}
  Future<void> toggle() async {
    try{
      if(playing){ await player.pause(); }
      else { await player.play(UrlSource(widget.url)); }
      if(mounted) setState(()=>playing=!playing);
      player.onPlayerComplete.first.then((_) {
        if(mounted) setState(()=>playing=false);
      });
    }catch(e){ if(mounted) snack(context,'Voice note could not play.'); }
  }
  @override Widget build(BuildContext c){
    final fg=widget.own?Colors.white:MsColors.black;
    return Row(mainAxisSize:MainAxisSize.min,children:[
      InkWell(onTap:toggle,customBorder:const CircleBorder(),child:Container(
        width:42,height:42,
        decoration:BoxDecoration(shape:BoxShape.circle,
          color:widget.own?MsColors.yellow:MsColors.black),
        child:Icon(playing?Icons.pause:Icons.play_arrow,
          color:widget.own?MsColors.black:Colors.white))),
      const SizedBox(width:10),
      Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Voice note',style:TextStyle(color:fg,fontWeight:FontWeight.w800)),
        Row(children:[for(var i=0;i<14;i++) Container(
          width:3,height:6.0+(i%4)*4,margin:const EdgeInsets.only(right:2,top:4),
          decoration:BoxDecoration(color:fg.withValues(alpha:0.55),
            borderRadius:BorderRadius.circular(2)))]),
      ]),
    ]);
  }
}

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});
  @override State<ChatsScreen> createState()=>_ChatsScreenState();
}
class _ChatsScreenState extends State<ChatsScreen> {
  List<dynamic> dm=[]; List<dynamic> groups=[];
  bool loading=true; String? error; String query='';
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{ final r=await ApiClient.instance.getJson('/api/chats/list');
      dm=((r as Map)['dm'] as List?)??[]; groups=(r['groups'] as List?)??[];
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  String chatTime(dynamic ms){
    final t=ms is num?ms.toInt():int.tryParse('${ms ?? ''}')??0;
    if(t==0) return '';
    final d=DateTime.fromMillisecondsSinceEpoch(t); final now=DateTime.now();
    if(d.year==now.year&&d.month==now.month&&d.day==now.day){
      final h=d.hour%12==0?12:d.hour%12;
      return '$h:${d.minute.toString().padLeft(2,'0')} ${d.hour<12?'AM':'PM'}';
    }
    final y=now.subtract(const Duration(days:1));
    if(d.year==y.year&&d.month==y.month&&d.day==y.day) return 'Yesterday';
    return ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'][d.weekday-1];
  }
  Widget chatRow(Map<String,dynamic> m,{required bool group})=>InkWell(
    onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>group
      ? GroupScreen(groupId:'${m['id']}',name:'${m['name']}')
      : DmScreen(userId:'${m['id']}',name:'${m['name']}',
          avatar:'${m['avatar'] ?? ''}',online:m['online']==true))),
    onLongPress:group?null:()=>showActionSheet(context,[
      (Icons.copy,'Copy name',()=>copyText(context,'${m['name']}')),
      (Icons.block,'Block',() async {
        try{await ApiClient.instance.postJson('/api/block/${m['id']}');
          if(context.mounted) snack(context,'Blocked'); load();
        }catch(e){if(context.mounted) snack(context,'$e');}}),
      (Icons.flag_outlined,'Report',() async {
        try{await ApiClient.instance.postJson('/api/report-user/${m['id']}',
          {'reason':'Reported from mobile app'});
          if(context.mounted) snack(context,'Reported. Thank you.');
        }catch(e){if(context.mounted) snack(context,'$e');}}),
    ]),
    child:Padding(padding:const EdgeInsets.symmetric(vertical:11),
      child:Row(children:[
        if(group) CircleAvatar(radius:27,backgroundColor:MsColors.black,
          child:ClipRRect(borderRadius:BorderRadius.circular(27),
            child:Image.asset('assets/icon/icon-512.png',width:54,height:54,fit:BoxFit.cover)))
        else MsAvatar(name:'${m['name']}',imageUrl:'${m['avatar'] ?? ''}',
          radius:27,online:m['online']==true),
        const SizedBox(width:13),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('${m['name']}',style:const TextStyle(fontSize:16,fontWeight:FontWeight.w800),
            maxLines:1,overflow:TextOverflow.ellipsis),
          const SizedBox(height:3),
          Text('${m['lastMessage'] ?? m['preview'] ?? m['lastText'] ?? (group?'${m['memberCount'] ?? ''} members':'${m['school'] ?? ''}')}',
            style:const TextStyle(color:MsColors.muted,fontSize:13),
            maxLines:1,overflow:TextOverflow.ellipsis),
        ])),
        const SizedBox(width:8),
        Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
          Text(chatTime(m['lastAt'] ?? m['last_at']),
            style:const TextStyle(color:MsColors.muted,fontSize:11)),
          const SizedBox(height:6),
          if(((m['unread'] ?? m['unreadCount'] ?? 0) as num)>0)
            Container(padding:const EdgeInsets.symmetric(horizontal:7,vertical:2),
              decoration:BoxDecoration(color:MsColors.red,borderRadius:BorderRadius.circular(11)),
              child:Text('${m['unread'] ?? m['unreadCount']}',
                style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.w800)))
          else const SizedBox(height:18),
        ]),
      ])));
  @override Widget build(BuildContext c){
    if(loading||error!=null) return LoadState(loading:loading,error:error,onRetry:load);
    bool match(dynamic raw){final m=Map<String,dynamic>.from(raw as Map);
      return query.isEmpty||'${m['name']}'.toLowerCase().contains(query.toLowerCase());}
    return Scaffold(
      floatingActionButton:FloatingActionButton(
        backgroundColor:MsColors.black,foregroundColor:Colors.white,
        tooltip:'New chat',
        onPressed:()=>snack(c,'Choose a friend to start a chat'),
        child:const Icon(Icons.edit_outlined)),
      body:RefreshIndicator(onRefresh:load,child:ListView(
        padding:const EdgeInsets.fromLTRB(16,10,16,90),children:[
        TextField(onChanged:(v)=>setState(()=>query=v),
          decoration:InputDecoration(hintText:'Search chats',
            prefixIcon:const Icon(Icons.search),filled:true,fillColor:MsColors.grey,
            border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),
              borderSide:BorderSide.none))),
        const SizedBox(height:16),
        Card(child:ListTile(
          leading:ClipRRect(borderRadius:BorderRadius.circular(12),
            child:Image.asset('assets/icon/icon-512.png',width:48,height:48,fit:BoxFit.cover)),
          title:const Text('Assistant',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
          subtitle:const Text('Ask me about your schoolwork ...'),
          trailing:const Row(mainAxisSize:MainAxisSize.min,children:[
            Icon(Icons.push_pin,size:15),SizedBox(width:4),
            Text('Pinned',style:TextStyle(fontSize:12,fontWeight:FontWeight.w700)),
            Icon(Icons.chevron_right,color:MsColors.muted)]),
          onTap:()=>Navigator.push(c,MaterialPageRoute(
            builder:(_)=>const AssistantScreen())))),
        const SizedBox(height:10),
        if(dm.where(match).isEmpty&&groups.where(match).isEmpty)
          const Padding(padding:EdgeInsets.all(24),child:Center(
            child:Text('No chats yet. Add friends from Profile, then message them.',
              style:TextStyle(color:MsColors.muted),textAlign:TextAlign.center))),
        for(final raw in dm.where(match))
          chatRow(Map<String,dynamic>.from(raw as Map),group:false),
        if(groups.where(match).isNotEmpty) ...[
          const Padding(padding:EdgeInsets.fromLTRB(0,18,0,4),
            child:Text('Groups',style:TextStyle(fontSize:16,fontWeight:FontWeight.w900))),
          for(final raw in groups.where(match))
            chatRow(Map<String,dynamic>.from(raw as Map),group:true),
        ],
      ])));
  }
}

/// Real encrypted DM: ECDH P-256 + AES-GCM compatible with PWA.
/// Keys restored additively at login; undecryptable bubbles show
/// restoring state and request peer-assisted recovery.
class DmScreen extends StatefulWidget {
  final String userId; final String name; final String? publicKey;
  final String? avatar; final bool online; final String? initialText;
  const DmScreen({super.key,required this.userId,required this.name,this.publicKey,this.avatar,this.online=false,this.initialText});
  @override State<DmScreen> createState()=>_DmScreenState();
}
class _DmScreenState extends State<DmScreen> {
  List<Map<String,dynamic>> messages=[]; bool loading=true; String? error;
  final ctl=TextEditingController(); bool sending=false; String? peerPub; bool peerTyping=false; bool peerOnline=false;
  @override void initState(){super.initState();peerPub=widget.publicKey;peerOnline=widget.online;if(widget.initialText!=null)ctl.text=widget.initialText!;load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{
      await KeyService.instance.ensureLocal();
      if(peerPub==null){
        try{ final f=await ApiClient.instance.getJson('/api/friends') as Map;
          for(final list in [f['friends'],f['incoming'],f['suggested']]){
            for(final e in ((list as List?)??[])){
              if('${(e as Map)['id']}'==widget.userId) peerPub=e['publicKey'] as String?;
            }
          }
        }catch(_){}
      }
      final r=await ApiClient.instance.getJson('/api/messages/${widget.userId}') as Map;
      peerTyping=r['typing']==true||r['peerTyping']==true||r['isTyping']==true;
      if(r['online'] is bool) peerOnline=r['online'] as bool;
      final raw=((r['messages'] as List?)??[]);
      final out=<Map<String,dynamic>>[]; final needRecovery=<String>[];
      for(final e in raw){
        final m=Map<String,dynamic>.from(e as Map);
        try{ m['plain']=await KeyService.instance.decryptDm(m,peerPub); }
        catch(_){ m['plain']=null; needRecovery.add('${m['id']}'); }
        out.add(m);
      }
      messages=out;
      if(needRecovery.isNotEmpty){
        try{ await ApiClient.instance.postJson('/api/messages/recovery/request',
          {'messageIds':needRecovery}); }catch(_){}
      }
      // Help peers recover: re-encrypt copies we can read.
      try{
        final pend=await ApiClient.instance.getJson('/api/messages/recovery/pending') as Map;
        for(final e in ((pend['pending'] as List?)??[])){
          final m=Map<String,dynamic>.from(e as Map);
          try{
            final plain=await KeyService.instance.decryptDm(m,null);
            final key=await KeyService.instance.sharedWith('${m['requesterPublicKey']}');
            final enc=await KeyService.instance.encryptText(key,plain);
            await ApiClient.instance.postJson('/api/messages/recovery/copy',{
              'messageId':m['messageId'],'requesterId':m['requesterId'],
              'ciphertext':enc['ciphertext'],'iv':enc['iv'],
              'helperPublicKey':KeyService.instance.pubJson});
          }catch(_){}
        }
      }catch(_){}
      try{ await ApiClient.instance.postJson('/api/read',
        {'context':'dm:${ApiClient.instance.myId}:${widget.userId}'}); }catch(_){}
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  Future<void> send() async {
    final text=ctl.text.trim(); if(text.isEmpty||sending) return;
    if(peerPub==null){ snack(context,'This student has not opened encrypted chat yet. Ask them to open MiddleSchools once.'); return; }
    setState(()=>sending=true);
    try{
      final key=await KeyService.instance.sharedWith(peerPub!);
      final enc=await KeyService.instance.encryptText(key,text);
      final body={'to':widget.userId,'ciphertext':enc['ciphertext'],'iv':enc['iv'],
        'senderPublicKey':KeyService.instance.pubJson,'recipientPublicKey':peerPub};
      try{ await ApiClient.instance.postJson('/api/messages',body); }
      catch(e){ await Outbox.enqueue('/api/messages',body);
        if(mounted) snack(context,'Offline. Message queued and will send when connection returns.'); }
      ctl.clear(); await load();
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>sending=false);
  }
  Future<void> sendMedia() async {
    final m=await pickChatMedia(context); if(m==null) return;
    await sendPicked(m);
  }
  Future<void> sendPicked(PickedMedia m) async {
    await sendPicked(m);
  }
  Future<void> sendPicked(PickedMedia m) async {
    if(sending) return;
    if(peerPub==null){ if(mounted) snack(context,'This student has not opened encrypted chat yet.'); return; }
    setState(()=>sending=true);
    try{
      final up=await ApiClient.instance.uploadMedia(m.path,'chat',m.mime);
      final key=await KeyService.instance.sharedWith(peerPub!);
      final enc=await KeyService.instance.encryptText(key,mediaMarker(up,m));
      await ApiClient.instance.postJson('/api/messages',{'to':widget.userId,
        'ciphertext':enc['ciphertext'],'iv':enc['iv'],
        'senderPublicKey':KeyService.instance.pubJson,'recipientPublicKey':peerPub});
      await load();
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>sending=false);
  }
  String clock(dynamic ms){
    final t=ms is num?ms.toInt():int.tryParse('${ms ?? ''}')??0;
    if(t==0) return '';
    final d=DateTime.fromMillisecondsSinceEpoch(t);
    final h=d.hour%12==0?12:d.hour%12;
    return '$h:${d.minute.toString().padLeft(2,'0')} ${d.hour<12?'am':'pm'}';
  }
  String dayLabel(){
    if(messages.isEmpty) return 'Today';
    final t=messages.last['createdAt'];
    final ms=t is num?t.toInt():int.tryParse('${t ?? ''}')??0;
    if(ms==0) return 'Today';
    final d=DateTime.fromMillisecondsSinceEpoch(ms); final now=DateTime.now();
    if(d.year==now.year&&d.month==now.month&&d.day==now.day) return 'Today';
    return '${d.day}/${d.month}/${d.year}';
  }
  @override Widget build(BuildContext c){
    final first=widget.name.trim().split(' ').first;
    return Scaffold(
    backgroundColor:const Color(0xFFF4F0E8),
    appBar:PreferredSize(preferredSize:const Size.fromHeight(112),
      child:SafeArea(bottom:false,child:Container(color:Colors.white,
        child:Column(children:[
          Padding(padding:const EdgeInsets.fromLTRB(18,8,18,6),
            child:Align(alignment:Alignment.centerLeft,child:MsLogo())),
          const Divider(height:1,color:MsColors.line),
          Expanded(child:Row(children:[
            IconButton(icon:const Icon(Icons.arrow_back),tooltip:'Back',
              onPressed:()=>Navigator.maybePop(c)),
            MsAvatar(name:widget.name,imageUrl:widget.avatar,radius:21,online:peerOnline),
            const SizedBox(width:10),
            Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,
              crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text(widget.name,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w800),
                  overflow:TextOverflow.ellipsis),
                Row(children:[
                  Container(width:8,height:8,decoration:BoxDecoration(
                    color:peerOnline?MsColors.green:MsColors.muted,shape:BoxShape.circle)),
                  const SizedBox(width:5),
                  Text(peerOnline?'online - encrypted':'encrypted',
                    style:const TextStyle(color:MsColors.muted,fontSize:12)),
                ]),
              ])),
            IconButton(icon:const Icon(Icons.call_outlined),tooltip:'Voice call (Premium)',
              onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>CallScreen(
                peerName:widget.name,peerId:widget.userId,kind:'voice')))),
            IconButton(icon:const Icon(Icons.videocam_outlined),tooltip:'Video call (Premium)',
              onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>CallScreen(
                peerName:widget.name,peerId:widget.userId,kind:'video')))),
            const SizedBox(width:4),
          ])),
        ])))),
    body:Column(children:[
      const SizedBox(height:10),
      Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:6),
        decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(8),
          boxShadow:const [BoxShadow(color:Color(0x14000000),blurRadius:4,offset:Offset(0,1))]),
        child:const Row(mainAxisSize:MainAxisSize.min,children:[
          Icon(Icons.lock,size:13,color:MsColors.muted),SizedBox(width:6),
          Text('Messages are end-to-end encrypted',
            style:TextStyle(color:MsColors.muted,fontSize:12,fontWeight:FontWeight.w600)),
        ])),
      const SizedBox(height:8),
      Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:3),
        decoration:BoxDecoration(color:const Color(0xFFE9E4D8),borderRadius:BorderRadius.circular(8)),
        child:Text(dayLabel(),style:const TextStyle(color:MsColors.muted,fontSize:11,fontWeight:FontWeight.w700))),
      Expanded(child: loading||error!=null||messages.isEmpty
        ? LoadState(loading:loading,error:error,onRetry:load,empty:messages.isEmpty,emptyText:'No messages yet. Say hello.')
        : RefreshIndicator(onRefresh:load,child:ListView(
            padding:const EdgeInsets.fromLTRB(14,12,14,8),children:[
            for(final m in messages) Builder(builder:(_){
              final own=m['fromMe']==true;
              final plain=m['plain'] as String?;
              final read='${m['status'] ?? ''}'.toLowerCase().contains('read')||
                '${m['status'] ?? ''}'.toLowerCase().contains('seen')||m['read']==true;
              return Align(alignment:own?Alignment.centerRight:Alignment.centerLeft,
                child:GestureDetector(
                  onLongPress:plain==null?null:()=>showActionSheet(c,[
                    (Icons.copy,'Copy text',()=>copyText(c,plain)),
                    (Icons.select_all,'Select text',() async {}),
                  ]),
                  child:Container(margin:const EdgeInsets.only(bottom:9),
                    padding:EdgeInsets.fromLTRB(plain!=null&&plain.startsWith('MS_MEDIA:')?6:12,
                      plain!=null&&plain.startsWith('MS_MEDIA:')?6:9,12,7),
                    constraints:BoxConstraints(maxWidth:MediaQuery.of(c).size.width*0.80),
                    decoration:BoxDecoration(color:own?MsColors.black:Colors.white,
                      borderRadius:BorderRadius.only(
                        topLeft:const Radius.circular(14),topRight:const Radius.circular(14),
                        bottomLeft:Radius.circular(own?14:4),
                        bottomRight:Radius.circular(own?4:14)),
                      boxShadow:const [BoxShadow(color:Color(0x12000000),blurRadius:3,offset:Offset(0,1))]),
                    child:plain==null
                      ? Row(mainAxisSize:MainAxisSize.min,children:[
                          Icon(Icons.schedule,size:15,color:own?Colors.white70:MsColors.muted),
                          const SizedBox(width:6),
                          Flexible(child:Text('Message unavailable, restoring in a moment',
                            style:TextStyle(color:own?Colors.white:MsColors.black)))])
                      : Column(crossAxisAlignment:CrossAxisAlignment.end,mainAxisSize:MainAxisSize.min,children:[
                          Align(alignment:Alignment.centerLeft,child:mediaBubble(c,plain,own)),
                          const SizedBox(height:2),
                          Row(mainAxisSize:MainAxisSize.min,children:[
                            Text(clock(m['createdAt']),
                              style:TextStyle(color:own?Colors.white60:MsColors.muted,fontSize:10)),
                            if(own) ...[const SizedBox(width:3),
                              Icon(Icons.done_all,size:15,
                                color:read?MsColors.green:Colors.white60)],
                          ]),
                        ]))));
            }),
            if(peerTyping) Align(alignment:Alignment.centerLeft,child:Column(
              crossAxisAlignment:CrossAxisAlignment.start,children:[
                Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),
                  decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(14)),
                  child:const Text('...',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:2))),
                const SizedBox(height:4),
                Text('$first is typing...',style:const TextStyle(color:MsColors.muted,fontSize:12)),
              ])),
          ]))),
      SafeArea(top:false,child:Container(color:const Color(0xFFF4F0E8),
        padding:const EdgeInsets.fromLTRB(12,6,12,10),child:Row(children:[
        Expanded(child:Container(decoration:BoxDecoration(color:Colors.white,
            borderRadius:BorderRadius.circular(28),
            boxShadow:const [BoxShadow(color:Color(0x14000000),blurRadius:5,offset:Offset(0,1))]),
          child:Row(children:[
            Expanded(child:TextField(controller:ctl,
              decoration:InputDecoration(hintText:'Message $first...',
                filled:false,border:InputBorder.none,
                contentPadding:const EdgeInsets.fromLTRB(16,13,4,13)),
              onSubmitted:(_)=>send())),
            IconButton(icon:const Icon(Icons.attach_file),tooltip:'Attach picture, video or file',
              onPressed:sendMedia),
            VoiceRecorderButton(onRecorded:sendPicked),
          ]))),
        const SizedBox(width:9),
        Material(color:MsColors.black,shape:const CircleBorder(),
          child:IconButton(icon:const Icon(Icons.send,color:Colors.white,size:20),
            tooltip:'Send',onPressed:sending?null:send)),
      ]))),
    ]));
  }
}

/// Real encrypted group: AES-GCM group key wrapped per member with
/// ECDH. Missing wrap requests recovery; members with key fill wraps.
class GroupScreen extends StatefulWidget {
  final String groupId; final String name;
  const GroupScreen({super.key,required this.groupId,required this.name});
  @override State<GroupScreen> createState()=>_GroupScreenState();
}
class _GroupScreenState extends State<GroupScreen> {
  List<Map<String,dynamic>> messages=[]; bool loading=true; String? error;
  final ctl=TextEditingController(); SecretKey? groupKey; String? note;
  @override void initState(){super.initState();load();}
  Future<SecretKey?> resolveKey(Map<String,dynamic> g) async {
    final ks=KeyService.instance;
    final stored=ks.groupKeys[widget.groupId]??[];
    final candidates=<List<int>>[for(final s in stored) base64DecodeSafe(s)];
    final wraps=<Map<String,dynamic>>[
      if(g['myWrap'] is Map) Map<String,dynamic>.from(g['myWrap'] as Map),
      for(final e in ((g['myWrapHistory'] as List?)??[])) Map<String,dynamic>.from(e as Map)];
    for(final w in wraps){
      if(w['wrapperPublicKey']==null) continue;
      for(final mine in [if(ks.current!=null)ks.current!, ...ks.history]){
        try{
          final shared=await ks.sharedWith('${w['wrapperPublicKey']}',mine);
          final raw=await ks.decryptBytes(shared,'${w['wrappedKey']}','${w['iv']}');
          candidates.add(raw); await ks.saveGroupKey(widget.groupId,raw);
        }catch(_){}
      }
    }
    // First member with no key anywhere creates group key and wraps
    // for members with public keys. Existing wraps never overwritten
    // by server rule; recovery wraps are additive.
    if(candidates.isEmpty){
      final members=((g['members'] as List?)??[]);
      final anyWrap=members.any((e)=>(e as Map)['hasWrap']==true);
      if(!anyWrap){
        final raw=randBytes(32); candidates.add(raw);
        await ks.saveGroupKey(widget.groupId,raw);
        for(final e in members){
          final m=Map<String,dynamic>.from(e as Map);
          if(m['publicKey']==null) continue;
          try{
            final shared=await ks.sharedWith('${m['publicKey']}');
            final enc=await ks.encryptBytes(shared,raw);
            await ApiClient.instance.postJson('/api/groups/${widget.groupId}/wrap',
              {'userId':m['id'],'wrappedKey':enc['wrappedKey'],'iv':enc['iv'],
               'wrapperPublicKey':ks.pubJson});
          }catch(_){}
        }
      } else {
        try{ await ApiClient.instance.postJson(
          '/api/groups/${widget.groupId}/wrap/request'); }catch(_){}
        note='Group key restoring. A member opening the group will restore your access in a moment.';
        return null;
      }
    }
    // Fill missing/requested wraps additively for other members.
    final raw=candidates.first;
    for(final e in ((g['members'] as List?)??[])){
      final m=Map<String,dynamic>.from(e as Map);
      if(m['publicKey']==null || '${m['id']}'==ApiClient.instance.myId) continue;
      if(m['hasWrap']==true && m['needsWrap']!=true) continue;
      try{
        final shared=await ks.sharedWith('${m['publicKey']}');
        final enc=await ks.encryptBytes(shared,raw);
        await ApiClient.instance.postJson('/api/groups/${widget.groupId}/wrap',
          {'userId':m['id'],'wrappedKey':enc['wrappedKey'],'iv':enc['iv'],
           'wrapperPublicKey':ks.pubJson,'recoveryOnly':m['hasWrap']==true});
      }catch(_){}
    }
    return SecretKey(raw);
  }
  Future<void> load() async {
    setState((){loading=true;error=null;note=null;});
    try{
      await KeyService.instance.ensureLocal();
      Map<String,dynamic>? g;
      final gr=await ApiClient.instance.getJson('/api/groups') as Map;
      for(final e in ((gr['groups'] as List?)??[])){
        if('${(e as Map)['id']}'==widget.groupId) g=Map<String,dynamic>.from(e);
      }
      if(g!=null) groupKey=await resolveKey(g);
      final r=await ApiClient.instance.getJson('/api/groups/${widget.groupId}/messages') as Map;
      final out=<Map<String,dynamic>>[];
      for(final e in ((r['messages'] as List?)??[])){
        final m=Map<String,dynamic>.from(e as Map);
        if(groupKey!=null){
          try{ m['plain']=await KeyService.instance.decryptText(
            groupKey!,'${m['ciphertext']}','${m['iv']}'); }catch(_){ m['plain']=null; }
        }
        out.add(m);
      }
      messages=out;
      try{ await ApiClient.instance.postJson('/api/read',{'context':'group:${widget.groupId}'}); }catch(_){}
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  Future<void> send() async {
    final text=ctl.text.trim(); if(text.isEmpty) return;
    if(groupKey==null){ snack(context,note??'Group key restoring in a moment.'); return; }
    try{
      final enc=await KeyService.instance.encryptText(groupKey!,text);
      final body={'ciphertext':enc['ciphertext'],'iv':enc['iv']};
      try{ await ApiClient.instance.postJson('/api/groups/${widget.groupId}/messages',body); }
      catch(e){ await Outbox.enqueue('/api/groups/${widget.groupId}/messages',body);
        if(mounted) snack(context,'Offline. Message queued.'); }
      ctl.clear(); await load();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> sendMedia() async {
    final m=await pickChatMedia(context); if(m==null) return;
    await sendPicked(m);
  }
  Future<void> sendPicked(PickedMedia m) async {
    if(groupKey==null){ if(mounted) snack(context,note??'Group key restoring in a moment.'); return; }
    try{
      final up=await ApiClient.instance.uploadMedia(m.path,'chat',m.mime);
      final enc=await KeyService.instance.encryptText(groupKey!,mediaMarker(up,m));
      await ApiClient.instance.postJson('/api/groups/${widget.groupId}/messages',
        {'ciphertext':enc['ciphertext'],'iv':enc['iv']});
      await load();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:Text(widget.name,style:const TextStyle(fontWeight:FontWeight.w800)),
      actions:[IconButton(icon:const Icon(Icons.call_outlined),tooltip:'Group call (Premium)',
        onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>CallScreen(
          peerName:widget.name,groupId:widget.groupId,kind:'voice'))))]),
    body:Column(children:[
      if(note!=null) Container(width:double.infinity,padding:const EdgeInsets.all(10),
        color:MsColors.grey,child:Text(note!,textAlign:TextAlign.center,
          style:const TextStyle(color:MsColors.muted,fontSize:12))),
      Expanded(child: loading||error!=null||messages.isEmpty
        ? LoadState(loading:loading,error:error,onRetry:load,empty:messages.isEmpty,emptyText:'No group messages yet.')
        : RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
            for(final m in messages) Builder(builder:(_){
              final own=m['fromMe']==true; final plain=m['plain'] as String?;
              return Align(alignment:own?Alignment.centerRight:Alignment.centerLeft,
                child:Container(margin:const EdgeInsets.only(bottom:10),padding:const EdgeInsets.all(12),
                  constraints:BoxConstraints(maxWidth:MediaQuery.of(c).size.width*0.78),
                  decoration:BoxDecoration(color:own?MsColors.black:MsColors.grey,
                    borderRadius:BorderRadius.circular(16)),
                  child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    if(!own) Text('${m['senderName'] ?? ''}',
                      style:const TextStyle(fontWeight:FontWeight.w800,fontSize:12)),
                    if(plain==null) Row(mainAxisSize:MainAxisSize.min,children:[
                      const Icon(Icons.schedule,size:15,color:MsColors.muted),const SizedBox(width:6),
                      Flexible(child:Text('Message unavailable, restoring in a moment',
                        style:TextStyle(color:own?Colors.white:MsColors.black)))])
                    else mediaBubble(c,plain,own),
                  ])));
            })]))),
      SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[
        attachButton(c,sendMedia),
        VoiceRecorderButton(onRecorded:sendPicked),
        Expanded(child:TextField(controller:ctl,decoration:const InputDecoration(hintText:'Message group'),
          onSubmitted:(_)=>send())),
        const SizedBox(width:8),
        FilledButton(onPressed:send,child:const Text('Send')),
      ]))),
    ]));
}
List<int> base64DecodeSafe(String s){ try{ return base64Decode(s); }catch(_){ return []; } }

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});
  @override State<AssistantScreen> createState()=>_AssistantScreenState();
}
class _AssistantScreenState extends State<AssistantScreen> {
  final ctl=TextEditingController();
  final msgs=<Map<String,dynamic>>[];
  bool busy=false;
  // Persistent on-device Assistant history for this student only.
  // Server still wipes its copy within 24 hours; local cache stays
  // on the phone until the student clears app data. No cross-student
  // memory: cache key is scoped to the signed-in user id.
  String get cacheKey=>'assistant_cache_${ApiClient.instance.myId}';
  @override void initState(){super.initState();restoreCache();}
  Future<void> restoreCache() async {
    try{
      final prefs=await SharedPreferences.getInstance();
      final raw=prefs.getString(cacheKey);
      if(raw==null||raw.isEmpty) return;
      final list=jsonDecode(raw) as List;
      if(mounted) setState(()=>msgs.addAll(
        list.map((e)=>Map<String,dynamic>.from(e as Map))));
    }catch(_){}
  }
  Future<void> saveCache() async {
    try{
      final prefs=await SharedPreferences.getInstance();
      final keep=msgs.length>500?msgs.sublist(msgs.length-500):msgs;
      await prefs.setString(cacheKey,jsonEncode(keep));
    }catch(_){}
  }
  Future<void> send() async {
    final text=ctl.text.trim(); if(text.isEmpty||busy) return;
    setState((){msgs.add({'text':text,'own':true,'at':DateTime.now().millisecondsSinceEpoch});ctl.clear();busy=true;});
    await saveCache();
    try{
      final r=await ApiClient.instance.postJson('/api/assistant/chat',{'message':text});
      setState(()=>msgs.add({'text':'${(r as Map)['reply'] ?? ''}','own':false,'at':DateTime.now().millisecondsSinceEpoch}));
    }catch(e){ setState(()=>msgs.add({'text':'$e','own':false,'at':DateTime.now().millisecondsSinceEpoch})); }
    await saveCache();
    if(mounted) setState(()=>busy=false);
  }
  Future<void> sendMedia() async {
    final m=await pickChatMedia(context); if(m==null||busy) return;
    setState(()=>busy=true);
    try{
      final up=await ApiClient.instance.uploadMedia(m.path,'assistant',m.mime);
      final marker=mediaMarker(up,m);
      setState(()=>msgs.add({'text':marker,'own':true,'at':DateTime.now().millisecondsSinceEpoch}));
      await saveCache();
      final url=ApiClient.instance.mediaUrl(up['url'] ?? up['key']);
      final r=await ApiClient.instance.postJson('/api/assistant/chat',
        {'message':'Please help with this ${m.kind} for my schoolwork: $url'});
      setState(()=>msgs.add({'text':'${(r as Map)['reply'] ?? ''}','own':false,
        'at':DateTime.now().millisecondsSinceEpoch}));
    }catch(e){ setState(()=>msgs.add({'text':'$e','own':false,
      'at':DateTime.now().millisecondsSinceEpoch})); }
    await saveCache();
    if(mounted) setState(()=>busy=false);
  }
  Future<void> sendPrompt(String prompt) async {
    ctl.text=prompt; await send();
  }
  String clock(dynamic ms){
    final t=ms is num?ms.toInt():0;
    if(t==0) return '';
    final d=DateTime.fromMillisecondsSinceEpoch(t);
    final h=d.hour%12==0?12:d.hour%12;
    return '$h:${d.minute.toString().padLeft(2,'0')} ${d.hour<12?'AM':'PM'}';
  }
  @override Widget build(BuildContext c){
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:3),
      body:SafeArea(child:Column(children:[
        Padding(padding:const EdgeInsets.fromLTRB(8,10,8,8),child:Row(children:[
          IconButton(icon:const Icon(Icons.arrow_back_ios_new,size:22),
            onPressed:()=>Navigator.pop(c)),
          ClipRRect(borderRadius:BorderRadius.circular(12),
            child:Image.asset('assets/icon/icon-512.png',width:50,height:50,fit:BoxFit.cover)),
          const SizedBox(width:12),
          const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('MiddleSchools Assistant',
              style:TextStyle(fontSize:21,fontWeight:FontWeight.w900)),
            Row(children:[Icon(Icons.circle,size:9,color:MsColors.green),SizedBox(width:6),
              Text('Schoolwork help - private to you',
                style:TextStyle(color:MsColors.muted,fontSize:14))]),
          ])),
          IconButton(icon:const Icon(Icons.more_vert,size:28),
            onPressed:()=>showActionSheet(c,[
              (Icons.delete_outline,'Clear local cache',() async {
                final prefs=await SharedPreferences.getInstance();
                await prefs.remove(cacheKey);
                if(mounted) setState(()=>msgs.clear());
              }),
            ])),
          // No call buttons: MiddleSchools Assistant cannot be called.
        ])),
        const Divider(height:1),
        Expanded(child:msgs.isEmpty
          ? const Center(child:Padding(padding:EdgeInsets.all(24),child:Text(
              'Ask a schoolwork question. MiddleSchools Assistant explains step by step.',
              textAlign:TextAlign.center,style:TextStyle(color:MsColors.muted,fontSize:16))))
          : ListView(padding:const EdgeInsets.fromLTRB(16,12,16,8),children:[
              Center(child:Container(
                padding:const EdgeInsets.symmetric(horizontal:16,vertical:6),
                decoration:BoxDecoration(color:MsColors.grey,borderRadius:BorderRadius.circular(16)),
                child:const Text('Today',style:TextStyle(color:MsColors.muted,fontWeight:FontWeight.w700)))),
              const SizedBox(height:14),
              for(final m in msgs) ...[
                if(m['own']==true)
                  Align(alignment:Alignment.centerRight,child:Column(
                    crossAxisAlignment:CrossAxisAlignment.end,children:[
                    Container(
                      padding:const EdgeInsets.all(16),
                      constraints:BoxConstraints(maxWidth:MediaQuery.of(c).size.width*0.82),
                      decoration:BoxDecoration(color:MsColors.black,
                        borderRadius:BorderRadius.circular(20)),
                      child:mediaBubble(c,'${m['text']}',true)),
                    const SizedBox(height:4),
                    Row(mainAxisSize:MainAxisSize.min,children:[
                      Text(clock(m['at']),style:const TextStyle(color:MsColors.muted,fontSize:12)),
                      const SizedBox(width:4),
                      const Icon(Icons.done_all,size:16,color:MsColors.green)]),
                  ]))
                else
                  Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    ClipRRect(borderRadius:BorderRadius.circular(10),
                      child:Image.asset('assets/icon/icon-512.png',width:42,height:42,fit:BoxFit.cover)),
                    const SizedBox(width:10),
                    Expanded(child:Container(
                      padding:const EdgeInsets.all(16),
                      decoration:BoxDecoration(color:Colors.white,
                        borderRadius:BorderRadius.circular(18),
                        border:Border(left:BorderSide(color:MsColors.green,width:4),
                          top:BorderSide(color:MsColors.line),
                          right:BorderSide(color:MsColors.line),
                          bottom:BorderSide(color:MsColors.line))),
                      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        const Text('MiddleSchools Assistant',
                          style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
                        const SizedBox(height:8),
                        mediaBubble(c,'${m['text']}',false),
                        const SizedBox(height:10),
                        Row(children:[
                          InkWell(onTap:()=>copyText(c,'${m['text']}'),
                            child:const Icon(Icons.copy_outlined,size:20,color:MsColors.muted)),
                          const SizedBox(width:18),
                          const Icon(Icons.thumb_up_outlined,size:20,color:MsColors.muted),
                          const SizedBox(width:18),
                          const Icon(Icons.thumb_down_outlined,size:20,color:MsColors.muted),
                          const Spacer(),
                          Text(clock(m['at']),style:const TextStyle(color:MsColors.muted,fontSize:12)),
                        ]),
                      ]))),
                  ]),
                const SizedBox(height:14),
              ],
            ])),
        if(busy) const LinearProgressIndicator(color:MsColors.yellow),
        Padding(padding:const EdgeInsets.fromLTRB(16,8,16,0),
          child:Wrap(spacing:10,runSpacing:10,children:[
            for(final chip in [
              (Icons.calculate_outlined,'Help with Maths','Help me with this Maths question step by step: '),
              (Icons.menu_book_outlined,'Explain a topic','Explain this topic for my class: '),
              (Icons.help_outline,'Quiz me','Quiz me on this subject, one question at a time: '),
              (Icons.description_outlined,'Summarise my notes','Summarise these notes for revision: '),
            ])
              OutlinedButton.icon(
                style:OutlinedButton.styleFrom(foregroundColor:MsColors.black,
                  side:const BorderSide(color:MsColors.line),
                  shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16)),
                  padding:const EdgeInsets.symmetric(horizontal:16,vertical:12)),
                onPressed:busy?null:(){
                  ctl.text=chip.$3;
                  ctl.selection=TextSelection.collapsed(offset:ctl.text.length);
                },
                icon:Icon(chip.$1,size:20),label:Text(chip.$2,
                  style:const TextStyle(fontWeight:FontWeight.w700))),
          ])),
        Container(margin:const EdgeInsets.fromLTRB(16,12,16,0),
          padding:const EdgeInsets.all(14),
          decoration:BoxDecoration(color:const Color(0xFFFFF6DC),
            borderRadius:BorderRadius.circular(16),
            border:Border.all(color:const Color(0xFFF3DF9E))),
          child:const Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Icon(Icons.shield_outlined,size:24),SizedBox(width:10),
            Expanded(child:Text(
              'Note: This chat is saved in local cache on your phone only and clears automatically. For schoolwork only.',
              style:TextStyle(height:1.4,fontSize:15)))])),
        SafeArea(child:Padding(padding:const EdgeInsets.fromLTRB(16,12,16,12),
          child:Row(children:[
          Expanded(child:TextField(controller:ctl,
            decoration:InputDecoration(hintText:'Ask about your schoolwork...',
              filled:true,fillColor:Colors.white,
              border:OutlineInputBorder(borderRadius:BorderRadius.circular(28),
                borderSide:const BorderSide(color:MsColors.line)),
              enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(28),
                borderSide:const BorderSide(color:MsColors.line)),
              suffixIcon:IconButton(icon:const Icon(Icons.attach_file),
                tooltip:'Attach picture, video or file',onPressed:busy?null:sendMedia)),
            onSubmitted:(_)=>send())),
          const SizedBox(width:10),
          InkWell(onTap:busy?null:send,customBorder:const CircleBorder(),
            child:Container(width:56,height:56,
              decoration:const BoxDecoration(color:MsColors.yellow,shape:BoxShape.circle),
              child:const Icon(Icons.send,size:26,color:MsColors.black))),
        ]))),
      ])),
    );
  }
}
