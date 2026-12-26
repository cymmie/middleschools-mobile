import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';

/// Approved Notifications UI, unchanged: logo header, filter chips
/// All Likes Comments Friends School, pale yellow unread cards with
/// avatar plus kind badge, red unread dot, Accept/Decline on friend
/// requests, caught-up footer, bottom Home School Class Chats
/// Profile. Data is the real /api/notifications feed.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override State<NotificationsScreen> createState()=>_NotificationsScreenState();
}
class _NotificationsScreenState extends State<NotificationsScreen> {
  List<dynamic> items=[]; bool loading=true; String? error;
  String filter='All'; String query=''; bool searching=false;
  static const filters=['All','Likes','Comments','Friends','School'];
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{ final r=await ApiClient.instance.getJson('/api/notifications');
      items=((r as Map)['notifications'] as List?) ?? (r['items'] as List?) ?? [];
      try{ await ApiClient.instance.postJson('/api/notifications/read'); }catch(_){}
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  bool matches(Map<String,dynamic> n){
    final kind='${n['kind'] ?? ''}'.toLowerCase();
    final text='${n['text'] ?? ''}'.toLowerCase();
    if(query.isNotEmpty && !text.contains(query.toLowerCase())) return false;
    switch(filter){
      case 'Likes': return kind.contains('like')||kind.contains('reaction');
      case 'Comments': return kind.contains('comment');
      case 'Friends': return kind.contains('friend');
      case 'School': return kind.contains('school')||kind.contains('announce')
        ||kind.contains('event')||kind.contains('assignment')||kind.contains('badge');
      default: return true;
    }
  }
  (IconData,Color) badgeFor(String kind){
    final k=kind.toLowerCase();
    if(k.contains('like')||k.contains('reaction')) return (Icons.favorite,MsColors.red);
    if(k.contains('comment')) return (Icons.mode_comment,MsColors.green);
    if(k.contains('friend')) return (Icons.person_add,MsColors.green);
    if(k.contains('badge')||k.contains('premium')) return (Icons.workspace_premium,MsColors.yellow);
    if(k.contains('assignment')) return (Icons.description,MsColors.red);
    return (Icons.campaign,MsColors.yellow);
  }
  Future<void> respond(Map<String,dynamic> n,bool accept) async {
    final actor=n['actor'] is Map?Map<String,dynamic>.from(n['actor'] as Map):{};
    try{
      await ApiClient.instance.postJson('/api/friends/respond',
        {'userId':actor['id'],'accept':accept});
      if(mounted){ snack(context,accept?'Friend confirmed':'Request removed'); load(); }
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  @override Widget build(BuildContext c){
    final shown=[for(final raw in items)
      if(raw is Map && matches(Map<String,dynamic>.from(raw)))
        Map<String,dynamic>.from(raw)];
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:0),
      body:SafeArea(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Padding(padding:const EdgeInsets.fromLTRB(16,12,16,0),child:Row(children:[
          ClipRRect(borderRadius:BorderRadius.circular(10),
            child:Image.asset('assets/icon/icon-512.png',width:46,height:46,fit:BoxFit.cover)),
          const SizedBox(width:12),
          const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Notifications',style:TextStyle(fontSize:27,fontWeight:FontWeight.w900)),
            Text('MiddleSchools',style:TextStyle(color:MsColors.muted,fontSize:15)),
          ])),
          IconButton(icon:const Icon(Icons.search,size:28),
            onPressed:()=>setState(()=>searching=!searching)),
          IconButton(icon:const Icon(Icons.settings_outlined,size:28),
            onPressed:()=>snack(c,'Notification settings are in Settings.')),
        ])),
        if(searching) Padding(padding:const EdgeInsets.fromLTRB(16,8,16,0),
          child:TextField(autofocus:true,
            decoration:const InputDecoration(hintText:'Search notifications',
              prefixIcon:Icon(Icons.search)),
            onChanged:(v)=>setState(()=>query=v))),
        SizedBox(height:58,child:ListView(scrollDirection:Axis.horizontal,
          padding:const EdgeInsets.fromLTRB(16,12,16,6),children:[
          for(final f in filters) Padding(padding:const EdgeInsets.only(right:8),
            child:ChoiceChip(label:Text(f,style:TextStyle(
                fontWeight:FontWeight.w700,
                color:filter==f?MsColors.yellow:MsColors.black)),
              selected:filter==f,showCheckmark:false,
              selectedColor:MsColors.black,backgroundColor:Colors.white,
              side:const BorderSide(color:MsColors.line),
              shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24)),
              onSelected:(_)=>setState(()=>filter=f))),
        ])),
        Expanded(child: loading||error!=null
          ? LoadState(loading:loading,error:error,onRetry:load)
          : RefreshIndicator(onRefresh:load,child:ListView(
              padding:const EdgeInsets.fromLTRB(16,8,16,20),children:[
              if(shown.isEmpty) const Padding(padding:EdgeInsets.all(32),
                child:Text('No notifications yet.',textAlign:TextAlign.center,
                  style:TextStyle(color:MsColors.muted))),
              for(final n in shown) ...[Builder(builder:(_){
                final actor=n['actor'] is Map
                  ?Map<String,dynamic>.from(n['actor'] as Map):<String,dynamic>{};
                final name='${actor['name'] ?? 'MiddleSchools'}';
                final kind='${n['kind'] ?? ''}';
                final unread=n['read']!=true;
                final badge=badgeFor(kind);
                final actionable=n['actionable']==true;
                return Container(
                  padding:const EdgeInsets.all(14),
                  decoration:BoxDecoration(
                    color:unread?const Color(0xFFFFF3D6):Colors.white,
                    borderRadius:BorderRadius.circular(20),
                    border:Border.all(color:MsColors.line)),
                  child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Stack(children:[
                        MsAvatar(name:name,imageUrl:'${actor['avatar'] ?? ''}',radius:27),
                        Positioned(right:0,bottom:0,child:Container(
                          width:22,height:22,
                          decoration:BoxDecoration(color:badge.$2,shape:BoxShape.circle,
                            border:Border.all(color:Colors.white,width:2)),
                          child:Icon(badge.$1,size:12,color:Colors.white))),
                      ]),
                      const SizedBox(width:12),
                      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        SelectableText('${n['text'] ?? n['message'] ?? kind}',
                          style:const TextStyle(fontSize:16,height:1.3)),
                        if('${actor['school'] ?? ''}'.isNotEmpty)
                          Text('${actor['school']}${actor['class_level']!=null?' - ${actor['class_level']}':''}',
                            style:const TextStyle(color:MsColors.muted,fontSize:13)),
                      ])),
                      Column(children:[
                        Text(timeAgo(n['createdAt'] ?? n['created_at']),
                          style:const TextStyle(color:MsColors.muted,fontSize:13)),
                        if(unread) Container(width:10,height:10,
                          margin:const EdgeInsets.only(top:8),
                          decoration:const BoxDecoration(color:MsColors.red,shape:BoxShape.circle)),
                      ]),
                    ]),
                    if(actionable) Padding(padding:const EdgeInsets.only(top:12,left:66),
                      child:Row(children:[
                        Expanded(child:FilledButton(
                          style:FilledButton.styleFrom(backgroundColor:MsColors.black,
                            foregroundColor:MsColors.yellow,
                            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24))),
                          onPressed:()=>respond(n,true),child:const Text('Accept'))),
                        const SizedBox(width:10),
                        Expanded(child:OutlinedButton(
                          style:OutlinedButton.styleFrom(foregroundColor:MsColors.black,
                            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24))),
                          onPressed:()=>respond(n,false),child:const Text('Decline'))),
                      ])),
                  ]));
              }),const SizedBox(height:12)],
              const SizedBox(height:10),
              const Center(child:Text("You're all caught up",
                style:TextStyle(color:MsColors.muted,fontSize:15))),
              Center(child:Container(width:44,height:4,margin:const EdgeInsets.only(top:8),
                decoration:BoxDecoration(color:MsColors.yellow,
                  borderRadius:BorderRadius.circular(2)))),
            ]))),
      ])));
  }
}
