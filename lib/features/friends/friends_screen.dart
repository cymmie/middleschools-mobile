import 'package:flutter/material.dart';
import '../../host/expo_icons.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../notifications/notifications_screen.dart';
import '../profile/profile_screen.dart';
import '../menu/menu_screens.dart';
import '../chats/chats_screen.dart';
/// Correction 15: one entry per student. The same student
/// arriving three times (same id, or identical name and
/// school under different ids) shows once. Display only:
/// no account or friendship data is deleted.
List<dynamic> msDedupePeople(List<dynamic> people){
  String norm(dynamic v)=>'${v ?? ''}'.trim().toLowerCase()
    .replaceAll(RegExp(r'\s+'),' ');
  final seenIds=<String>{}; final seenNameSchool=<String>{};
  final out=<dynamic>[];
  for(final raw in people){
    if(raw is! Map){ out.add(raw); continue; }
    final id=norm(raw['id'] ?? raw['uid'] ?? raw['user_id']);
    final nameSchool='${norm(raw['name'])}|${norm(raw['school'])}';
    if(id.isNotEmpty && seenIds.contains(id)) continue;
    if(norm(raw['name']).isNotEmpty &&
        seenNameSchool.contains(nameSchool)) continue;
    if(id.isNotEmpty) seenIds.add(id);
    if(norm(raw['name']).isNotEmpty) {
      seenNameSchool.add(nameSchool);
    }
    out.add(raw);
  }
  return out;
}

/// Exact Friends inside Profile. Requests Confirm/Remove, never Add Friend.
/// Suggestions Add Friend / Remove.
class FriendsScreen extends StatefulWidget {
  /// 0 Suggestions, 1 Requests, 2 Friends list.
  final int initialTab;
  const FriendsScreen({super.key,this.initialTab=0});
  @override State<FriendsScreen> createState()=>_FriendsScreenState();
}
class _FriendsScreenState extends State<FriendsScreen> {
  List<dynamic> incoming=[]; List<dynamic> suggestions=[]; List<dynamic> friends=[];
  final dismissed=<String>{}; bool loading=true; String? error; late int tab=widget.initialTab;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{
      final f=await ApiClient.instance.getJson('/api/friends') as Map;
      incoming=msDedupePeople((f['incoming'] as List?)??[]);
      friends=msDedupePeople((f['friends'] as List?)??[]);
      try{final d=await ApiClient.instance.getJson('/api/discover') as Map;
        suggestions=msDedupePeople((d['users'] as List?)??(d['students'] as List?)??(d['results'] as List?)??[]);
      }catch(_){suggestions=msDedupePeople((f['suggested'] as List?)??[]);}
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  /// Officials never get Add Friend: Follow / Get Verified / Promote.
  Future<void> officialAct(Map<String,dynamic> u) async {
    final name='${u['name'] ?? ''}';
    if(name=='MiddleSchools Premium'){
      Navigator.push(context,MaterialPageRoute(
        builder:(_)=>const PremiumScreen())); return;
    }
    if(name=='Promote'){
      Navigator.push(context,MaterialPageRoute(
        builder:(_)=>const PromoteScreen()));
      return;
    }
    try{
      final r=await ApiClient.instance.postJson('/api/follow/${u['id']}') as Map;
      if(mounted) snack(context,r['following']==true
        ? 'Followed - announcements will reach you.'
        : 'Unfollowed MiddleSchools.');
      load();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> act(String path,Map<String,dynamic> body,String ok) async {
    try{await ApiClient.instance.postJson(path,body);
      if(mounted) snack(context,ok); load();
    }catch(e){if(mounted) snack(context,'$e');}
  }
  Widget person(Map<String,dynamic> u,{required bool request,bool friend=false})=>Padding(
    padding:const EdgeInsets.only(bottom:9),
    child:InkWell(onTap:()=>openUserProfile(context,u),
      borderRadius:BorderRadius.circular(16),
      child:MsCard(padding:const EdgeInsets.all(11),child:Column(children:[
      Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        MsAvatar(name:'${u['name'] ?? 'Student'}',imageUrl:ApiClient.instance.userMedia(u,'avatar'),
          radius:25,online:u['online']==true),
        const SizedBox(width:10),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[
            Flexible(child:VerifiedName(name:'${u['name'] ?? 'Student'}',size:15,
              badge:hasVerifiedBadge(u),pink:isPinkBadge('${u['name']}'))),
            if(u['online']==true) Container(width:9,height:9,
              margin:const EdgeInsets.only(left:7),
              decoration:const BoxDecoration(color:MsColors.green,shape:BoxShape.circle)),
          ]),
          const SizedBox(height:2),
          if('${u['school'] ?? ''}'.isNotEmpty) Row(children:[
            const Icon(ExpoIcons.school_outlined,size:13,color:MsColors.muted),
            const SizedBox(width:5),
            Expanded(child:Text('${u['school']}',
              style:const TextStyle(color:MsColors.muted,fontSize:11.5,
                fontWeight:FontWeight.w600),overflow:TextOverflow.ellipsis,maxLines:1,softWrap:false)),
          ]),
          if(u['mutual']!=null||u['mutualFriends']!=null) ...[
            const SizedBox(height:2),
            Row(children:[
              const Icon(ExpoIcons.people_alt_outlined,size:13,color:MsColors.muted),
              const SizedBox(width:5),
              Text('${u['mutual'] ?? u['mutualFriends']} mutual friends',
                style:const TextStyle(color:MsColors.muted,fontSize:11.5)),
            ]),
          ],
        ])),
        if(friend) const Icon(ExpoIcons.chevron_right_rounded,
            color:MsColors.muted)
        else InkWell(onTap:()=>setState(()=>dismissed.add('${u['id']}')),
          customBorder:const CircleBorder(),
          child:const Padding(padding:EdgeInsets.all(3),
            child:Icon(ExpoIcons.close_rounded,size:17,color:MsColors.muted))),
      ]),
      const SizedBox(height:10),
      if(friend)
        SizedBox(height:36,width:double.infinity,child:FilledButton.icon(
          style:FilledButton.styleFrom(backgroundColor:MsColors.black,
            foregroundColor:Colors.white,
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10)),
            padding:EdgeInsets.zero),
          onPressed:()=>Navigator.push(context,MaterialPageRoute(
            builder:(_)=>DmScreen(userId:'${u['id']}',
              name:'${u['name'] ?? 'Student'}',
              avatar:ApiClient.instance.userMedia(u,'avatar'),
              online:u['online']==true,verified:hasVerifiedBadge(u),
              pinkBadge:isPinkBadge('${u['name']}')))),
          icon:const Icon(ExpoIcons.chatbubble_ellipses_outline,size:16),
          label:const Text('Message',
            style:TextStyle(fontWeight:FontWeight.w900,fontSize:13.5))))
      else Row(children:[
        Expanded(child:SizedBox(height:36,child:FilledButton(
          style:FilledButton.styleFrom(backgroundColor:MsColors.black,
            foregroundColor:Colors.white,
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10)),
            padding:EdgeInsets.zero),
          onPressed:()=>request
            ? act('/api/friends/respond',{'userId':u['id'],'accept':true},'Friend confirmed')
            : isOfficialAccount('${u['name']}')
              ? officialAct(u)
              : act('/api/friends/request',{'userId':u['id']},'Request sent'),
          child:Text(request?'Confirm'
              : isOfficialAccount('${u['name']}')
                ? ('${u['name']}'=='MiddleSchools' && u['following']==true
                    ? 'Followed' : msOfficialActionLabel('${u['name']}')!)
                : 'Add Friend',
            style:const TextStyle(fontWeight:FontWeight.w900,fontSize:13.5))))),
        const SizedBox(width:8),
        Expanded(child:SizedBox(height:36,child:OutlinedButton(
          style:OutlinedButton.styleFrom(side:const BorderSide(color:MsColors.line),
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10)),
            padding:EdgeInsets.zero),
          onPressed:()=>request
            ? act('/api/friends/respond',{'userId':u['id'],'accept':false},'Request removed')
            : setState(()=>dismissed.add('${u['id']}')),
          child:const Text('Remove',style:TextStyle(fontWeight:FontWeight.w800,fontSize:13.5))))),
      ]),
    ]))));
  @override Widget build(BuildContext c){
    final req=msDedupePeople(incoming.where((e)=>!dismissed.contains('${(e as Map)['id']}')).toList());
    final sug=msDedupePeople(suggestions.where((e)=>!dismissed.contains('${(e as Map)['id']}') &&
      '${(e)['friendStatus'] ?? 'none'}'=='none').toList());
    final friendList=msDedupePeople(friends);
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:4),
      appBar:AppBar(automaticallyImplyLeading:false,title:const MsLogo(),actions:[
        MsBellButton(onTap:()=>Navigator.push(c,MaterialPageRoute(
          builder:(_)=>const NotificationsScreen()))),
        const SizedBox(width:8),
        Padding(padding:const EdgeInsets.only(right:12),
          child:MsAvatar(name:ApiClient.instance.myName,imageUrl:ApiClient.instance.userMedia(ApiClient.instance.user,'avatar'),radius:15)),
      ]),
      body:loading||error!=null
        ? LoadState(loading:loading,error:error,onRetry:load)
        : RefreshIndicator(onRefresh:load,child:ListView(
          padding:const EdgeInsets.fromLTRB(14,6,14,16),children:[
            Row(children:[const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text('Friends',style:TextStyle(fontSize:27,fontWeight:FontWeight.w900,letterSpacing:-0.8)),
                SizedBox(height:3),
                Text('Connect with classmates from your school.',
                  style:TextStyle(color:MsColors.muted,fontSize:12.5)),
              ])),
              InkWell(onTap:()=>setState(()=>tab=0),customBorder:const CircleBorder(),
                child:Container(width:40,height:40,
                  decoration:const BoxDecoration(color:MsColors.black,shape:BoxShape.circle,
                    boxShadow:[BoxShadow(color:Color(0x33000000),blurRadius:14,offset:Offset(0,6))]),
                  child:const Icon(ExpoIcons.person_add_alt_1_rounded,color:Colors.white,size:20))),
            ]),
            const SizedBox(height:12),
            Container(padding:const EdgeInsets.all(3),
              decoration:msCardDecoration(c,radius:22),
              child:Row(children:[
                Expanded(child:InkWell(onTap:()=>setState(()=>tab=0),
                  borderRadius:BorderRadius.circular(19),
                  child:Container(height:35,alignment:Alignment.center,
                    decoration:BoxDecoration(
                      color:tab==0?MsColors.black:Colors.transparent,
                      borderRadius:BorderRadius.circular(19)),
                    child:Text('Suggestions',style:TextStyle(
                      fontWeight:FontWeight.w900,fontSize:13.5,
                      color:tab==0?Colors.white:MsColors.muted))))),
                Expanded(child:InkWell(onTap:()=>setState(()=>tab=2),
                  borderRadius:BorderRadius.circular(19),
                  child:Container(height:35,alignment:Alignment.center,
                    decoration:BoxDecoration(
                      color:tab==2?MsColors.black:Colors.transparent,
                      borderRadius:BorderRadius.circular(19)),
                    child:Text('Friends',style:TextStyle(
                      fontWeight:FontWeight.w900,fontSize:13.5,
                      color:tab==2?Colors.white:MsColors.muted))))),
                Expanded(child:InkWell(onTap:()=>setState(()=>tab=1),
                  borderRadius:BorderRadius.circular(19),
                  child:Container(height:35,alignment:Alignment.center,
                    decoration:BoxDecoration(
                      color:tab==1?MsColors.black:Colors.transparent,
                      borderRadius:BorderRadius.circular(19)),
                    child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                      Text('Requests',style:TextStyle(fontWeight:FontWeight.w900,
                        fontSize:13.5,color:tab==1?Colors.white:MsColors.muted)),
                      if(req.isNotEmpty) Container(margin:const EdgeInsets.only(left:7),
                        padding:const EdgeInsets.symmetric(horizontal:7,vertical:2),
                        decoration:BoxDecoration(color:MsColors.red,
                          borderRadius:BorderRadius.circular(10)),
                        child:Text('${req.length}',style:const TextStyle(
                          color:Colors.white,fontSize:11,fontWeight:FontWeight.w900))),
                    ])))),
              ])),
            const SizedBox(height:12),
            if(tab!=2) ...[
              Row(children:[const Expanded(child:Text('Friend Requests',
                style:TextStyle(fontSize:16,fontWeight:FontWeight.w900))),
                TextButton(onPressed:()=>setState(()=>tab=1),style:TextButton.styleFrom(padding:EdgeInsets.zero,minimumSize:Size(0,28),tapTargetSize:MaterialTapTargetSize.shrinkWrap),child:const Text('See all',style:TextStyle(fontWeight:FontWeight.w800,color:MsColors.muted)))]),
              if(req.isEmpty) const Padding(padding:EdgeInsets.all(10),
                child:Text('No friend requests.',style:TextStyle(color:MsColors.muted))),
              for(final raw in req) person(Map<String,dynamic>.from(raw as Map),request:true),
            ],
            if(tab==2) ...[
              Row(children:[const Expanded(child:Text('Your Friends',
                style:TextStyle(fontSize:16,fontWeight:FontWeight.w900))),
                Text('${friendList.length}',style:const TextStyle(
                  color:MsColors.muted,fontWeight:FontWeight.w800))]),
              const SizedBox(height:8),
              if(friendList.isEmpty) const Padding(padding:EdgeInsets.all(10),
                child:Text('No friends yet.',style:TextStyle(color:MsColors.muted))),
              for(final raw in friendList)
                person(Map<String,dynamic>.from(raw as Map),
                  request:false,friend:true),
            ],
            if(tab==0) ...[
              const SizedBox(height:4),
              Row(children:[const Expanded(child:Text('People you may know',
                style:TextStyle(fontSize:16,fontWeight:FontWeight.w900))),
                TextButton(onPressed:load,style:TextButton.styleFrom(padding:EdgeInsets.zero,minimumSize:Size(0,28),tapTargetSize:MaterialTapTargetSize.shrinkWrap),child:const Text('See all',style:TextStyle(fontWeight:FontWeight.w800,color:MsColors.muted)))]),
              if(sug.isEmpty) const Padding(padding:EdgeInsets.all(10),
                child:Text('No suggestions right now.',style:TextStyle(color:MsColors.muted))),
              for(final raw in sug) person(Map<String,dynamic>.from(raw as Map),request:false),
            ],
          ])));
  }
}
