import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../menu/menu_screens.dart';
import '../post/post_card.dart';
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
    if('${me['school'] ?? ''}'.isNotEmpty) schools=[{'name':me['school'],'sub':'Public - Saki, Oyo'}];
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
  Widget heading(String t)=>Padding(padding:const EdgeInsets.fromLTRB(0,20,0,10),
    child:Row(children:[Expanded(child:Text(t,
      style:const TextStyle(fontSize:18,fontWeight:FontWeight.w900))),
      const Text('See all',style:TextStyle(color:MsColors.muted,fontSize:12))]));
  @override Widget build(BuildContext c)=>Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:0),
    appBar:AppBar(automaticallyImplyLeading:false,title:const MsLogo(),actions:[
      IconButton(icon:const Icon(Icons.notifications_none),
        onPressed:()=>snack(c,'Notifications'))]),
    body:ListView(padding:const EdgeInsets.fromLTRB(16,8,16,24),children:[
      TextField(onChanged:run,textInputAction:TextInputAction.search,
        decoration:InputDecoration(hintText:'Search students, schools, clubs',
          prefixIcon:const Icon(Icons.search),
          suffixIcon:Container(margin:const EdgeInsets.all(7),
            decoration:BoxDecoration(color:const Color(0xFFFFF3C4),
              borderRadius:BorderRadius.circular(10)),
            child:const Icon(Icons.tune,size:19)),
          filled:true,fillColor:Colors.white,
          border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),
            borderSide:const BorderSide(color:MsColors.line)),
          enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),
            borderSide:const BorderSide(color:MsColors.line)))),
      const SizedBox(height:14),
      Row(children:[for(var i=0;i<4;i++) Expanded(child:InkWell(
        onTap:()=>setState(()=>tab=i),
        child:Column(children:[
          Text(['All','People','Schools','Clubs'][i],
            style:TextStyle(fontWeight:tab==i?FontWeight.w900:FontWeight.w600,
              color:tab==i?MsColors.black:MsColors.muted)),
          const SizedBox(height:7),
          Container(height:3,width:42,color:tab==i?MsColors.yellow:Colors.transparent),
        ])))]),
      const Divider(height:1),
      if(loading) const Padding(padding:EdgeInsets.all(28),
        child:Center(child:CircularProgressIndicator(color:MsColors.black))),
      if(error!=null) LoadState(loading:false,error:error,onRetry:()=>run(query)),
      if(tab==0||tab==1) ...[
        heading('People'),
        if(students.isEmpty&&!loading) const Text('No people found.',
          style:TextStyle(color:MsColors.muted)),
        for(final raw in students) Builder(builder:(_){
          final u=Map<String,dynamic>.from(raw as Map);
          final status='${u['friendStatus'] ?? 'none'}';
          return Padding(padding:const EdgeInsets.only(bottom:16),child:Row(children:[
            MsAvatar(name:'${u['name'] ?? 'Student'}',imageUrl:'${u['avatar'] ?? ''}',radius:25),
            const SizedBox(width:12),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              VerifiedName(name:'${u['name'] ?? 'Student'}',size:15,
                badge:u['verified']==true||u['badge']!=null,
                pink:isPinkBadge('${u['name']}')),
              Text('${u['school'] ?? ''}',style:const TextStyle(
                color:MsColors.muted,fontSize:12)),
            ])),
            if(status=='none') FilledButton(onPressed:() async {
                try{await ApiClient.instance.postJson('/api/friends/request',{'userId':u['id']});
                  if(c.mounted) snack(c,'Request sent'); run(query);
                }catch(e){if(c.mounted) snack(c,'$e');}
              },child:Row(mainAxisSize:MainAxisSize.min,children:[
                Text('${u['name']}'=='MiddleSchools'?'Follow'
                  :'${u['name']}'=='Promote'?'Promote'
                  :'${u['name']}'=='MiddleSchools Premium'?'Get Verified'
                  :'Add Friend'),
                const SizedBox(width:5),const Icon(Icons.add,size:16)]))
            else OutlinedButton(onPressed:null,child:Text(
              status=='friends'?'Friends':status=='requested'?'Requested':status)),
          ]));
        }),
      ],
      if(tab==0||tab==2) ...[
        heading('Schools'),
        for(final raw in schools) Builder(builder:(_){
          final s=raw is Map?Map<String,dynamic>.from(raw):{'name':'$raw'};
          return Card(margin:const EdgeInsets.only(bottom:10),child:ListTile(
            leading:Container(width:42,height:42,decoration:BoxDecoration(
              color:const Color(0xFFFFF3C4),borderRadius:BorderRadius.circular(11)),
              child:const Icon(Icons.school_outlined)),
            title:Text('${s['name'] ?? ''}',style:const TextStyle(fontWeight:FontWeight.w800)),
            subtitle:Text('${s['sub'] ?? 'Public - Saki, Oyo'}',
              style:const TextStyle(color:MsColors.muted,fontSize:12)),
            trailing:const Icon(Icons.chevron_right)));
        }),
      ],
      if(tab==0||tab==3) ...[
        heading('Clubs'),
        if(clubs.isEmpty&&!loading) const Text('No clubs found.',
          style:TextStyle(color:MsColors.muted)),
        for(var i=0;i<clubs.length;i++) Builder(builder:(_){
          final club=Map<String,dynamic>.from(clubs[i] as Map);
          return Card(margin:const EdgeInsets.only(bottom:10),child:ListTile(
            leading:Container(width:42,height:42,decoration:BoxDecoration(
              color:(i.isEven?MsColors.green:MsColors.red).withValues(alpha:0.18),
              borderRadius:BorderRadius.circular(11)),
              child:Icon(i.isEven?Icons.science_outlined:Icons.sports_soccer_outlined)),
            title:Text('${club['name'] ?? 'Club'}',
              style:const TextStyle(fontWeight:FontWeight.w800)),
            subtitle:Text('${club['memberCount'] ?? club['members'] ?? ''} members - Very active',
              style:const TextStyle(color:MsColors.muted,fontSize:12)),
            trailing:const Icon(Icons.chevron_right),
            onTap:()=>Navigator.push(c,MaterialPageRoute(
              builder:(_)=>const ClubsScreen()))));
        }),
      ],
      if(posts.isNotEmpty&&tab==0) ...[
        heading('Posts'),
        for(final raw in posts) ...[
          PostCard(post:Map<String,dynamic>.from(raw as Map)),
          const SizedBox(height:14)],
      ],
    ]));
}
