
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
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      if(kind=='image'&&url.isNotEmpty) ClipRRect(borderRadius:BorderRadius.circular(12),
        child:Image.network(url,width:220,fit:BoxFit.cover,
          errorBuilder:(_,__,___)=>const Icon(Icons.broken_image_outlined))),
      ListTile(contentPadding:EdgeInsets.zero,dense:true,
        leading:Icon(kind=='video'?Icons.play_circle_outline
          :kind=='image'?Icons.photo_outlined:Icons.insert_drive_file_outlined,
          color:own?Colors.white:MsColors.black),
        title:Text('${m['name'] ?? kind}',style:TextStyle(color:own?Colors.white:MsColors.black)),
        subtitle:Text('Tap to open',style:TextStyle(color:own?Colors.white60:MsColors.muted)),
        onTap:()=>launchUrl(Uri.parse(url),mode:LaunchMode.externalApplication)),
    ]);
  }catch(_){ return SelectableText(plain,style:TextStyle(color:own?Colors.white:MsColors.black)); }
}
Widget attachButton(BuildContext c,Future<void> Function() onTap)=>IconButton(
  icon:const Icon(Icons.attach_file),tooltip:'Attach picture, video or file',
  onPressed:()=>onTap());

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
  @override Widget build(BuildContext c){
    if(loading||error!=null) return LoadState(loading:loading,error:error,onRetry:load);
    bool match(dynamic raw){ final m=Map<String,dynamic>.from(raw as Map);
      return query.isEmpty || '${m['name']}'.toLowerCase().contains(query.toLowerCase()); }
    return RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.fromLTRB(16,8,16,24),children:[
      const Text('Chats',style:TextStyle(fontSize:28,fontWeight:FontWeight.w800)),
      const SizedBox(height:12),
      TextField(onChanged:(v)=>setState(()=>query=v),
        decoration:const InputDecoration(hintText:'Search chats',prefixIcon:Icon(Icons.search))),
      const SizedBox(height:14),
      Card(child:ListTile(
        leading:const CircleAvatar(backgroundColor:MsColors.black,child:Icon(Icons.smart_toy_outlined,color:Colors.white)),
        title:const Text('Assistant',style:TextStyle(fontWeight:FontWeight.w800)),
        subtitle:const Text('Pinned - schoolwork help'),
        trailing:const Icon(Icons.chevron_right),
        onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>const AssistantScreen())),
      )),
      const SizedBox(height:10),
      if(dm.where(match).isEmpty && groups.where(match).isEmpty)
        const Padding(padding:EdgeInsets.all(24),child:Center(
          child:Text('No chats yet. Add friends from Profile, then message them.',
            style:TextStyle(color:MsColors.muted),textAlign:TextAlign.center))),
      for(final raw in dm.where(match)) ...[
        Builder(builder:(_){ final m=Map<String,dynamic>.from(raw as Map);
          return Card(child:ListTile(
            leading:MsAvatar(name:'${m['name']}',imageUrl:'${m['avatar'] ?? ''}'),
            title:Text('${m['name']}',style:const TextStyle(fontWeight:FontWeight.w800)),
            subtitle:Text('${m['school'] ?? ''} ${m['class_level'] ?? m['classLevel'] ?? ''}'),
            trailing:Text(timeAgo(m['lastAt']),style:const TextStyle(color:MsColors.muted,fontSize:12)),
            onTap:()=>Navigator.push(c,MaterialPageRoute(
              builder:(_)=>DmScreen(userId:'${m['id']}',name:'${m['name']}'))),
            onLongPress:()=>showActionSheet(c,[
              (Icons.copy,'Copy name',()=>copyText(c,'${m['name']}')),
              (Icons.block,'Block',() async {
                try{ await ApiClient.instance.postJson('/api/block/${m['id']}');
                  if(c.mounted) snack(c,'Blocked'); load();
                }catch(e){ if(c.mounted) snack(c,'$e'); }
              }),
              (Icons.flag_outlined,'Report',() async {
                try{ await ApiClient.instance.postJson('/api/report-user/${m['id']}',{'reason':'Reported from mobile app'});
                  if(c.mounted) snack(c,'Reported. Thank you.');
                }catch(e){ if(c.mounted) snack(c,'$e'); }
              }),
            ]),
          ));}),
        const SizedBox(height:10),
      ],
      if(groups.isNotEmpty) const SectionTitle(title:'Groups'),
      for(final raw in groups.where(match)) ...[
        Builder(builder:(_){ final m=Map<String,dynamic>.from(raw as Map);
          return Card(child:ListTile(
            leading:const CircleAvatar(backgroundColor:MsColors.grey,child:Icon(Icons.groups,color:MsColors.black)),
            title:Text('${m['name']}',style:const TextStyle(fontWeight:FontWeight.w800)),
            subtitle:Text('${m['memberCount'] ?? ''} members'),
            trailing:Text(timeAgo(m['lastAt']),style:const TextStyle(color:MsColors.muted,fontSize:12)),
            onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>GroupScreen(
              groupId:'${m['id']}',name:'${m['name']}'))),
          ));}),
        const SizedBox(height:10),
      ],
    ]));
  }
}


/// Real encrypted DM: ECDH P-256 + AES-GCM compatible with PWA.
/// Keys restored additively at login; undecryptable bubbles show
/// restoring state and request peer-assisted recovery.
class DmScreen extends StatefulWidget {
  final String userId; final String name; final String? publicKey;
  const DmScreen({super.key,required this.userId,required this.name,this.publicKey});
  @override State<DmScreen> createState()=>_DmScreenState();
}
class _DmScreenState extends State<DmScreen> {
  List<Map<String,dynamic>> messages=[]; bool loading=true; String? error;
  final ctl=TextEditingController(); bool sending=false; String? peerPub;
  @override void initState(){super.initState();peerPub=widget.publicKey;load();}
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
    final m=await pickChatMedia(context); if(m==null||sending) return;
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
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:Text(widget.name,style:const TextStyle(fontWeight:FontWeight.w800)),
      actions:[
        IconButton(icon:const Icon(Icons.call_outlined),tooltip:'Voice call (Premium)',
          onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>CallScreen(
            peerName:widget.name,peerId:widget.userId,kind:'voice')))),
        IconButton(icon:const Icon(Icons.videocam_outlined),tooltip:'Video call (Premium)',
          onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>CallScreen(
            peerName:widget.name,peerId:widget.userId,kind:'video')))),
      ]),
    body:Column(children:[
      Container(width:double.infinity,padding:const EdgeInsets.all(10),color:MsColors.grey,
        child:const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
          Icon(Icons.lock_outline,size:14,color:MsColors.muted),SizedBox(width:6),
          Flexible(child:Text('End-to-end encrypted. Only you and this student can read these messages.',
            style:TextStyle(color:MsColors.muted,fontSize:12),textAlign:TextAlign.center)),
        ])),
      Expanded(child: loading||error!=null||messages.isEmpty
        ? LoadState(loading:loading,error:error,onRetry:load,empty:messages.isEmpty,emptyText:'No messages yet. Say hello.')
        : RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
            for(final m in messages) Builder(builder:(_){
              final own=m['fromMe']==true;
              final plain=m['plain'] as String?;
              return Align(alignment:own?Alignment.centerRight:Alignment.centerLeft,
                child:GestureDetector(
                  onLongPress:plain==null?null:()=>showActionSheet(c,[
                    (Icons.copy,'Copy text',()=>copyText(c,plain)),
                    (Icons.select_all,'Select text',() async {}),
                  ]),
                  child:Container(margin:const EdgeInsets.only(bottom:10),
                    padding:const EdgeInsets.all(12),
                    constraints:BoxConstraints(maxWidth:MediaQuery.of(c).size.width*0.78),
                    decoration:BoxDecoration(color:own?MsColors.black:MsColors.grey,
                      borderRadius:BorderRadius.circular(16)),
                    child:plain==null
                      ? Row(mainAxisSize:MainAxisSize.min,children:[
                          Icon(Icons.schedule,size:15,color:own?Colors.white70:MsColors.muted),
                          const SizedBox(width:6),
                          Flexible(child:Text('Message unavailable, restoring in a moment',
                            style:TextStyle(color:own?Colors.white:MsColors.black)))])
                      : Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
                          mediaBubble(c,plain,own),
                          Text('${timeAgo(m['createdAt'])} ${own?(m['status']??''):''}',
                            style:TextStyle(color:own?Colors.white60:MsColors.muted,fontSize:11)),
                        ]))));
            })]))),
      SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[
        attachButton(c,sendMedia),
        Expanded(child:TextField(controller:ctl,decoration:const InputDecoration(hintText:'Message'),
          onSubmitted:(_)=>send())),
        const SizedBox(width:8),
        FilledButton(onPressed:sending?null:send,child:const Text('Send')),
      ]))),
    ]));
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
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Assistant',style:TextStyle(fontWeight:FontWeight.w800))),
    body:Column(children:[
      Expanded(child: msgs.isEmpty
        ? const Center(child:Padding(padding:EdgeInsets.all(24),child:Text(
            'Ask a schoolwork question. Assistant explains step by step.',
            textAlign:TextAlign.center,style:TextStyle(color:MsColors.muted))))
        : ListView(padding:const EdgeInsets.all(16),children:[
            for(final m in msgs) Align(
              alignment:m['own']==true?Alignment.centerRight:Alignment.centerLeft,
              child:Container(margin:const EdgeInsets.only(bottom:10),padding:const EdgeInsets.all(12),
                constraints:BoxConstraints(maxWidth:MediaQuery.of(c).size.width*0.82),
                decoration:BoxDecoration(color:m['own']==true?MsColors.black:MsColors.grey,
                  borderRadius:BorderRadius.circular(16)),
                child:mediaBubble(c,'${m['text']}',m['own']==true))))])),
      if(busy) const LinearProgressIndicator(color:MsColors.yellow),
      SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[
        attachButton(c,sendMedia),
        Expanded(child:TextField(controller:ctl,decoration:const InputDecoration(hintText:'Ask Assistant'),
          onSubmitted:(_)=>send())),
        const SizedBox(width:8),
        FilledButton(onPressed:busy?null:send,child:const Text('Send')),
      ]))),
    ]));
}
