
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';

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

/// Encrypted DM. Ciphertext is fetched from the real backend.
/// Decryption needs the student key restore flow, which is not in
/// Phase 1 mobile yet, so messages show the honest restoring state
/// and sending is disabled with the reason. Keys are never touched.
class DmScreen extends StatefulWidget {
  final String userId; final String name;
  const DmScreen({super.key,required this.userId,required this.name});
  @override State<DmScreen> createState()=>_DmScreenState();
}
class _DmScreenState extends State<DmScreen> {
  List<dynamic> messages=[]; bool loading=true; String? error;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{ final r=await ApiClient.instance.getJson('/api/messages/${widget.userId}');
      messages=((r as Map)['messages'] as List?)??[];
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:Text(widget.name,style:const TextStyle(fontWeight:FontWeight.w800))),
    body:Column(children:[
      Container(width:double.infinity,padding:const EdgeInsets.all(10),color:MsColors.grey,
        child:const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
          Icon(Icons.lock_outline,size:14,color:MsColors.muted),SizedBox(width:6),
          Flexible(child:Text('End-to-end encrypted. Mobile key restore is coming; use the web app to read and send for now.',
            style:TextStyle(color:MsColors.muted,fontSize:12),textAlign:TextAlign.center)),
        ])),
      Expanded(child: loading||error!=null||messages.isEmpty
        ? LoadState(loading:loading,error:error,onRetry:load,empty:messages.isEmpty,emptyText:'No messages yet.')
        : ListView(padding:const EdgeInsets.all(16),children:[
            for(final raw in messages) Builder(builder:(_){
              final m=Map<String,dynamic>.from(raw as Map);
              final own='${m['sender_id']}'==ApiClient.instance.myId;
              return Align(alignment:own?Alignment.centerRight:Alignment.centerLeft,
                child:Container(margin:const EdgeInsets.only(bottom:10),
                  padding:const EdgeInsets.all(12),
                  constraints:BoxConstraints(maxWidth:MediaQuery.of(c).size.width*0.78),
                  decoration:BoxDecoration(color:own?MsColors.black:MsColors.grey,
                    borderRadius:BorderRadius.circular(16)),
                  child:Row(mainAxisSize:MainAxisSize.min,children:[
                    Icon(Icons.schedule,size:15,color:own?Colors.white70:MsColors.muted),
                    const SizedBox(width:6),
                    Flexible(child:Text('Message unavailable, restoring in a moment',
                      style:TextStyle(color:own?Colors.white:MsColors.black))),
                  ])));
            })])),
      const SafeArea(child:Padding(padding:EdgeInsets.all(12),
        child:TextField(enabled:false,decoration:InputDecoration(
          hintText:'Sending unlocks after mobile key restore',
          prefixIcon:Icon(Icons.lock_outline))))),
    ]));
}
class GroupScreen extends StatelessWidget {
  final String groupId; final String name;
  const GroupScreen({super.key,required this.groupId,required this.name});
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:Text(name,style:const TextStyle(fontWeight:FontWeight.w800))),
    body:const Padding(padding:EdgeInsets.all(24),child:Center(child:Text(
      'Group messages are end-to-end encrypted. Mobile group key restore is coming; use the web app for group chat for now. Your keys are kept safe and untouched.',
      textAlign:TextAlign.center,style:TextStyle(color:MsColors.muted)))));
}
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});
  @override State<AssistantScreen> createState()=>_AssistantScreenState();
}
class _AssistantScreenState extends State<AssistantScreen> {
  final ctl=TextEditingController();
  final msgs=<Map<String,dynamic>>[];
  bool busy=false;
  Future<void> send() async {
    final text=ctl.text.trim(); if(text.isEmpty||busy) return;
    setState((){msgs.add({'text':text,'own':true});ctl.clear();busy=true;});
    try{
      final r=await ApiClient.instance.postJson('/api/assistant/chat',{'message':text});
      setState(()=>msgs.add({'text':'${(r as Map)['reply'] ?? ''}','own':false}));
    }catch(e){ setState(()=>msgs.add({'text':'$e','own':false})); }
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
                child:SelectableText('${m['text']}',
                  style:TextStyle(color:m['own']==true?Colors.white:MsColors.black))))])),
      if(busy) const LinearProgressIndicator(color:MsColors.yellow),
      SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[
        Expanded(child:TextField(controller:ctl,decoration:const InputDecoration(hintText:'Ask Assistant'),
          onSubmitted:(_)=>send())),
        const SizedBox(width:8),
        FilledButton(onPressed:busy?null:send,child:const Text('Send')),
      ]))),
    ]));
}
