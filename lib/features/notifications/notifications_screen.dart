import 'package:flutter/material.dart';
import '../../host/expo_icons.dart';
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
    if(k.contains('like')||k.contains('reaction')) return (ExpoIcons.favorite,MsColors.red);
    if(k.contains('comment')) return (ExpoIcons.mode_comment,MsColors.green);
    if(k.contains('friend')) return (ExpoIcons.person_add,MsColors.green);
    if(k.contains('badge')||k.contains('premium')) return (ExpoIcons.workspace_premium,MsColors.yellow);
    if(k.contains('assignment')) return (ExpoIcons.description,MsColors.red);
    return (ExpoIcons.campaign,MsColors.yellow);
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
    final dark=Theme.of(c).brightness==Brightness.dark;
    final shown=[for(final raw in items)
      if(raw is Map && matches(Map<String,dynamic>.from(raw)))
        Map<String,dynamic>.from(raw)];
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:0),
      body:SafeArea(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Padding(padding:const EdgeInsets.fromLTRB(16,12,16,0),child:Row(children:[
          Container(width:48,height:48,
            decoration:BoxDecoration(borderRadius:BorderRadius.circular(13),
              boxShadow:const[BoxShadow(color:Color(0x26000000),blurRadius:14,offset:Offset(0,6))]),
            child:ClipRRect(borderRadius:BorderRadius.circular(13),
              child:Image.asset('assets/icon/icon-512.png',fit:BoxFit.cover))),
          const SizedBox(width:12),
          const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Notifications',style:TextStyle(fontSize:28,fontWeight:FontWeight.w900,letterSpacing:-0.6)),
            Text('MiddleSchools',style:TextStyle(color:MsColors.muted,fontSize:15,fontWeight:FontWeight.w600)),
          ])),
          MsIconButton(icon:ExpoIcons.search_rounded,
            onTap:()=>setState(()=>searching=!searching)),
          const SizedBox(width:10),
          Stack(children:[
            MsIconButton(icon:ExpoIcons.settings_outlined,
              onTap:()=>snack(c,'Notification settings are in Settings.')),
            Positioned(right:8,top:8,child:Container(width:8,height:8,
              decoration:BoxDecoration(color:MsColors.red,shape:BoxShape.circle,
                border:Border.all(color:Colors.white,width:1.5)))),
          ]),
        ])),
        if(searching) Padding(padding:const EdgeInsets.fromLTRB(16,10,16,0),
          child:Container(decoration:msCardDecoration(c,radius:26,
              color:const Color(0xFFF6F3EC)),
            child:TextField(autofocus:true,style:const TextStyle(color:MsColors.black,fontWeight:FontWeight.w600),
              textInputAction:TextInputAction.search,
              decoration:InputDecoration(hintText:'Search notifications',
                prefixIcon:const Icon(ExpoIcons.search_rounded,color:MsColors.muted),
                suffixIcon:query.isEmpty?null:IconButton(
                  icon:const Icon(ExpoIcons.close_rounded,size:19,color:MsColors.muted),
                  onPressed:()=>setState(()=>query='')),
                filled:false,border:InputBorder.none,
                enabledBorder:InputBorder.none,focusedBorder:InputBorder.none,
                contentPadding:const EdgeInsets.symmetric(vertical:14)),
              onChanged:(v)=>setState(()=>query=v)))),
        SizedBox(height:58,child:ListView(scrollDirection:Axis.horizontal,
          padding:const EdgeInsets.fromLTRB(16,12,16,6),children:[
          for(final f in filters) Padding(padding:const EdgeInsets.only(right:8),
            child:InkWell(onTap:()=>setState(()=>filter=f),
              borderRadius:BorderRadius.circular(999),
              child:Container(
                padding:const EdgeInsets.symmetric(horizontal:20,vertical:10),
                decoration:filter==f
                  ? BoxDecoration(color:MsColors.black,
                      borderRadius:BorderRadius.circular(999),
                      boxShadow:const[BoxShadow(color:Color(0x33000000),blurRadius:14,offset:Offset(0,6))])
                  : msCardDecoration(c,radius:999),
                child:Text(f,style:TextStyle(fontSize:15,
                  fontWeight:FontWeight.w900,
                  color:filter==f?MsColors.yellow:(dark?Colors.white:MsColors.black)))))),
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
                final thumb='${n['image'] ?? n['postImage'] ?? n['thumbnail'] ?? ''}';
                final bodyText='${n['text'] ?? n['message'] ?? kind}';
                return Container(
                  padding:const EdgeInsets.all(15),
                  decoration:msCardDecoration(c,radius:20,
                    color:unread?const Color(0xFFFFF3D6):null),
                  child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Stack(children:[
                        MsAvatar(name:name,imageUrl:'${actor['avatar'] ?? ''}',radius:28),
                        Positioned(right:0,bottom:0,child:Container(
                          width:24,height:24,
                          decoration:BoxDecoration(color:badge.$2,shape:BoxShape.circle,
                            border:Border.all(color:Colors.white,width:2.5),
                            boxShadow:const[BoxShadow(color:Color(0x26000000),blurRadius:6,offset:Offset(0,2))]),
                          child:Icon(badge.$1,size:13,color:Colors.white))),
                      ]),
                      const SizedBox(width:12),
                      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        SelectableText.rich(TextSpan(children:[
                          if(bodyText.startsWith(name)) ...[
                            TextSpan(text:name,style:const TextStyle(
                              fontSize:16,height:1.3,fontWeight:FontWeight.w900)),
                            TextSpan(text:bodyText.substring(name.length),
                              style:const TextStyle(fontSize:16,height:1.3,fontWeight:FontWeight.w600)),
                          ] else
                            TextSpan(text:bodyText,style:const TextStyle(
                              fontSize:16,height:1.3,fontWeight:FontWeight.w600)),
                        ])),
                        if('${actor['school'] ?? ''}'.isNotEmpty)
                          Text('${actor['school']}${actor['class_level']!=null?' - ${actor['class_level']}':''}',
                            style:const TextStyle(color:MsColors.muted,fontSize:13)),
                      ])),
                      if(thumb.isNotEmpty) ...[
                        const SizedBox(width:10),
                        ClipRRect(borderRadius:BorderRadius.circular(12),
                          child:Image.network(ApiClient.instance.mediaUrl(thumb),
                            width:54,height:54,fit:BoxFit.cover,
                            errorBuilder:(_,__,___)=>const SizedBox(width:54,height:54))),
                      ],
                      const SizedBox(width:8),
                      Column(children:[
                        Text(timeAgo(n['createdAt'] ?? n['created_at']),
                          style:const TextStyle(color:MsColors.muted,fontSize:13,fontWeight:FontWeight.w700)),
                        if(unread) Container(width:10,height:10,
                          margin:const EdgeInsets.only(top:9),
                          decoration:const BoxDecoration(color:MsColors.red,shape:BoxShape.circle))
                        else if(!actionable) const Padding(
                          padding:EdgeInsets.only(top:7),
                          child:Icon(ExpoIcons.chevron_right_rounded,
                            color:MsColors.muted,size:20)),
                      ]),
                    ]),
                    if(actionable) Padding(padding:const EdgeInsets.only(top:12,left:66),
                      child:Row(children:[
                        Expanded(child:Container(
                          decoration:BoxDecoration(borderRadius:BorderRadius.circular(999),
                            boxShadow:const[BoxShadow(color:Color(0x33000000),blurRadius:14,offset:Offset(0,6))]),
                          child:FilledButton(
                            style:FilledButton.styleFrom(backgroundColor:MsColors.black,
                              foregroundColor:MsColors.yellow,
                              padding:const EdgeInsets.symmetric(vertical:13),
                              shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(999))),
                            onPressed:()=>respond(n,true),
                            child:const Text('Accept',style:TextStyle(fontWeight:FontWeight.w900))))),
                        const SizedBox(width:10),
                        Expanded(child:OutlinedButton(
                          style:OutlinedButton.styleFrom(foregroundColor:MsColors.black,
                            backgroundColor:Colors.white,
                            padding:const EdgeInsets.symmetric(vertical:13),
                            side:const BorderSide(color:MsColors.line),
                            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(999))),
                          onPressed:()=>respond(n,false),
                          child:const Text('Decline',style:TextStyle(fontWeight:FontWeight.w900)))),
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
