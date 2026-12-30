import 'package:flutter/material.dart';
import '../../host/expo_icons.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../menu/menu_screens.dart';
import '../post/post_card.dart';
import '../notifications/notifications_screen.dart';
import '../profile/profile_screen.dart';
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override State<SearchScreen> createState()=>_SearchScreenState();
}
class _SearchScreenState extends State<SearchScreen> {
  List<dynamic> students=[]; List<dynamic> posts=[]; List<dynamic> schools=[]; List<dynamic> clubs=[];
  bool loading=false; String? error; int tab=0; String query='';
  @override void initState(){super.initState();initial();}
  Future<void> initial() async {
    setState(()=>loading=true);
    try{
      final d=await ApiClient.instance.getJson('/api/discover') as Map;
      students=(d['users'] as List?)??(d['students'] as List?)??(d['results'] as List?)??[];
    }catch(_){}
    try{final r=await ApiClient.instance.getJson('/api/clubs') as Map;
      clubs=(r['clubs'] as List?)??[];
    }catch(_){}
    final me=ApiClient.instance.user??{};
    if('${me['school'] ?? ''}'.isNotEmpty) schools=[{'name':me['school'],'sub':'Saki, Oyo State'}];
    if(mounted) setState(()=>loading=false);
  }
  Future<void> run(String q) async {
    query=q;
    if(q.trim().length<2){initial();return;}
    setState((){loading=true;error=null;});
    try{final r=await ApiClient.instance.getJson('/api/search?q=${Uri.encodeQueryComponent(q.trim())}') as Map;
      students=(r['students'] as List?)??[];
      posts=(r['posts'] as List?)??[]; schools=(r['schools'] as List?)??schools;
      clubs=(r['clubs'] as List?)??clubs;
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  Widget heading(String t,[int? seeAllTab])=>Padding(
    padding:const EdgeInsets.fromLTRB(2,14,0,8),
    child:Row(children:[
      Expanded(child:Text(t,style:const TextStyle(fontSize:16.5,
        fontWeight:FontWeight.w900,letterSpacing:-0.3))),
      if(seeAllTab!=null) InkWell(onTap:()=>setState(()=>tab=seeAllTab),
        child:const Padding(padding:EdgeInsets.symmetric(vertical:2),
          child:Text('See all',style:TextStyle(color:MsColors.muted,
            fontSize:12,fontWeight:FontWeight.w700)))),
    ]));
  (IconData,Color) clubIcon(String name){
    final n=name.toLowerCase();
    if(n.contains('science')) return (ExpoIcons.science_outlined,MsColors.green);
    if(n.contains('football')||n.contains('sport')) return (ExpoIcons.sports_soccer,MsColors.red);
    if(n.contains('press')) return (ExpoIcons.newspaper_outlined,MsColors.red);
    if(n.contains('drama')) return (ExpoIcons.theater_comedy_outlined,MsColors.green);
    if(n.contains('choir')||n.contains('music')) return (ExpoIcons.music_note,MsColors.red);
    if(n.contains('debate')) return (ExpoIcons.forum_outlined,MsColors.yellow);
    return (ExpoIcons.groups_outlined,MsColors.yellow);
  }
  String actionLabel(String name)=>
    msOfficialActionLabel(name) ?? 'Add Friend';
  /// Officials never get Add Friend (and never a friend request):
  /// MiddleSchools Follow toggle, Premium Get Verified, Promote.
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
      run(query);
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  @override Widget build(BuildContext c)=>Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:0),
    appBar:AppBar(automaticallyImplyLeading:false,title:const MsLogo(),actions:[
      Padding(padding:const EdgeInsets.only(right:12),
        child:MsBellButton(onTap:()=>Navigator.push(c,MaterialPageRoute(
          builder:(_)=>const NotificationsScreen()))))]),
    body:ListView(padding:const EdgeInsets.fromLTRB(14,8,14,16),children:[
      Container(decoration:msCardDecoration(c,radius:15),
        child:TextField(onChanged:run,textInputAction:TextInputAction.search,
          decoration:InputDecoration(hintText:'Search students, schools, clubs',
            prefixIcon:const Icon(ExpoIcons.search_rounded,size:21),
            suffixIcon:InkWell(onTap:()=>setState(()=>tab=(tab+1)%4),
              child:Container(margin:const EdgeInsets.all(5),width:34,
                decoration:BoxDecoration(color:const Color(0xFFFFF0C2),
                  borderRadius:BorderRadius.circular(9)),
                child:const Icon(ExpoIcons.tune_rounded,size:18,color:MsColors.black))),
            filled:false,border:InputBorder.none,
            enabledBorder:InputBorder.none,focusedBorder:InputBorder.none,
            contentPadding:const EdgeInsets.symmetric(vertical:11)))),
      const SizedBox(height:10),
      Row(children:[for(var i=0;i<4;i++) Expanded(child:InkWell(
        onTap:()=>setState(()=>tab=i),
        child:Column(children:[
          Text(['All','People','Schools','Clubs'][i],
            style:TextStyle(fontWeight:tab==i?FontWeight.w900:FontWeight.w600,
              color:tab==i?MsColors.black:MsColors.muted,fontSize:13.5)),
          // Zenas rectification: no underline, no line under the
          // All/People/Schools/Clubs filter. Selected tab is bold.
          const SizedBox(height:8),
        ])))]),
      if(loading) const Padding(padding:EdgeInsets.all(20),
        child:Center(child:CircularProgressIndicator(color:MsColors.black))),
      if(error!=null) LoadState(loading:false,error:error,onRetry:()=>run(query)),
      if(tab==0||tab==1) ...[
        heading('People',1),
        if(students.isEmpty&&!loading) const Text('No people found.',
          style:TextStyle(color:MsColors.muted)),
        if(students.isNotEmpty) MsCard(padding:const EdgeInsets.symmetric(
            horizontal:12,vertical:4),child:Column(children:[
          for(var i=0;i<students.length;i++) Builder(builder:(_){
            final u=Map<String,dynamic>.from(students[i] as Map);
            final status='${u['friendStatus'] ?? 'none'}';
            final name='${u['name'] ?? 'Student'}';
            final official=isOfficialAccount(name);
            return Column(children:[
              InkWell(onTap:()=>openUserProfile(c,u),
                child:Padding(padding:const EdgeInsets.symmetric(vertical:8),
                child:Row(children:[
                MsAvatar(name:name,
                  imageUrl:ApiClient.instance.userMedia(u,'avatar'),radius:23,
                  online:u['online']==true),
                const SizedBox(width:10),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  VerifiedName(name:name,size:14.5,
                    badge:hasVerifiedBadge(u),pink:isPinkBadge(name)),
                  const SizedBox(height:1),
                  if('${u['school'] ?? ''}'.isNotEmpty) Row(children:[
                    const Icon(ExpoIcons.school_outlined,size:12,color:MsColors.muted),
                    const SizedBox(width:4),
                    Expanded(child:Text('${u['school']}',overflow:TextOverflow.ellipsis,maxLines:1,softWrap:false,
                      style:const TextStyle(color:MsColors.muted,fontSize:11.5))),
                  ]),
                ])),
                const SizedBox(width:8),
                if(status=='none'||official) SizedBox(height:34,child:official
                  ? FilledButton(onPressed:()=>officialAct(u),style:FilledButton.styleFrom(backgroundColor:MsColors.black,
                      foregroundColor:Colors.white,
                      padding:const EdgeInsets.symmetric(horizontal:11),
                      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18))),
                    child:Row(mainAxisSize:MainAxisSize.min,children:[
                      Text(name=='MiddleSchools'&&u['following']==true
                          ? 'Followed' : actionLabel(name),
                        maxLines:1,softWrap:false,
                        style:const TextStyle(fontWeight:FontWeight.w900,fontSize:12.5)),
                      const SizedBox(width:4),const Icon(ExpoIcons.add_rounded,size:15)]))
                  : OutlinedButton(onPressed:() async {
                      try{await ApiClient.instance.postJson(
                          '/api/friends/request',{'userId':u['id']});
                        if(c.mounted) snack(c,'Request sent'); run(query);
                      }catch(e){if(c.mounted) snack(c,'$e');}
                    },style:OutlinedButton.styleFrom(side:const BorderSide(color:MsColors.line),
                      padding:const EdgeInsets.symmetric(horizontal:11),
                      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18))),
                    child:const Row(mainAxisSize:MainAxisSize.min,children:[
                      Text('Add Friend',maxLines:1,softWrap:false,
                        style:TextStyle(fontWeight:FontWeight.w900,fontSize:12.5)),
                      SizedBox(width:4),Icon(ExpoIcons.add_rounded,size:15)])))
                else Container(padding:const EdgeInsets.symmetric(horizontal:11,vertical:8),
                  decoration:BoxDecoration(color:MsColors.grey,
                    borderRadius:BorderRadius.circular(18)),
                  child:Text(status=='friends'?'Friends'
                      :status=='requested'?'Requested':status,
                    style:const TextStyle(fontWeight:FontWeight.w800,
                      color:MsColors.muted,fontSize:12))),
              ]))),
              if(i<students.length-1)
                const Divider(height:1,indent:56,color:MsColors.line),
            ]);
          }),
        ])),
      ],
      if(tab==0||tab==2) ...[
        heading('Schools',2),
        if(schools.isEmpty&&!loading) const Text('No schools found.',
          style:TextStyle(color:MsColors.muted)),
        for(final raw in schools) Builder(builder:(_){
          final sch=raw is Map?Map<String,dynamic>.from(raw):{'name':'$raw'};
          return Padding(padding:const EdgeInsets.only(bottom:8),
            child:MsCard(padding:const EdgeInsets.all(11),child:Row(children:[
              Container(width:42,height:42,
                decoration:BoxDecoration(color:const Color(0xFFFFF0C2),
                  borderRadius:BorderRadius.circular(12)),
                child:const Icon(ExpoIcons.school_outlined,size:23,color:MsColors.black)),
              const SizedBox(width:10),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text('${sch['name'] ?? ''}',overflow:TextOverflow.ellipsis,maxLines:1,softWrap:false,
                  style:const TextStyle(fontWeight:FontWeight.w900,fontSize:14.5)),
                const SizedBox(height:1),
                Text('${sch['sub'] ?? sch['location'] ?? 'Saki, Oyo State'}',overflow:TextOverflow.ellipsis,maxLines:1,softWrap:false,
                  style:const TextStyle(color:MsColors.muted,fontSize:11.5)),
              ])),
              const Icon(ExpoIcons.chevron_right_rounded,color:MsColors.muted),
            ])));
        }),
      ],
      if(tab==0||tab==3) ...[
        heading('Clubs',3),
        if(clubs.isEmpty&&!loading) const Text('No clubs found.',
          style:TextStyle(color:MsColors.muted)),
        for(var i=0;i<clubs.length;i++) Builder(builder:(_){
          final club=Map<String,dynamic>.from(clubs[i] as Map);
          final ic=clubIcon('${club['name'] ?? ''}');
          final members=club['memberCount'] ?? club['members'];
          return Padding(padding:const EdgeInsets.only(bottom:8),
            child:InkWell(onTap:()=>Navigator.push(c,MaterialPageRoute(
                builder:(_)=>ClubDetailScreen(
                  clubId:'${club['id']}',initialClub:club))),
              borderRadius:BorderRadius.circular(16),
              child:MsCard(padding:const EdgeInsets.all(11),child:Row(children:[
                Container(width:42,height:42,
                  decoration:BoxDecoration(color:ic.$2.withValues(alpha:0.18),
                    borderRadius:BorderRadius.circular(12)),
                  child:Icon(ic.$1,size:23,color:MsColors.black)),
                const SizedBox(width:10),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text('${club['name'] ?? 'Club'}',overflow:TextOverflow.ellipsis,maxLines:1,softWrap:false,
                    style:const TextStyle(fontWeight:FontWeight.w900,fontSize:14.5)),
                  const SizedBox(height:1),
                  Text(members==null?'${club['description'] ?? 'School club'}'
                      :'$members members',
                    style:const TextStyle(color:MsColors.muted,fontSize:11.5),
                    overflow:TextOverflow.ellipsis,maxLines:1,softWrap:false),
                ])),
                const Icon(ExpoIcons.chevron_right_rounded,color:MsColors.muted),
              ]))));
        }),
      ],
      if(posts.isNotEmpty&&tab==0) ...[
        heading('Posts'),
        for(final raw in posts) ...[
          PostCard(post:Map<String,dynamic>.from(raw as Map)),
          const SizedBox(height:10)],
      ],
    ]));
}
