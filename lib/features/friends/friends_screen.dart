import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
/// Exact Friends inside Profile. Requests Confirm/Remove, never Add Friend.
/// Suggestions Add Friend / Remove.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});
  @override State<FriendsScreen> createState()=>_FriendsScreenState();
}
class _FriendsScreenState extends State<FriendsScreen> {
  List<dynamic> incoming=[]; List<dynamic> suggestions=[];
  final dismissed=<String>{}; bool loading=true; String? error; int tab=0;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{
      final f=await ApiClient.instance.getJson('/api/friends') as Map;
      incoming=(f['incoming'] as List?)??[];
      try{final d=await ApiClient.instance.getJson('/api/discover') as Map;
        suggestions=(d['users'] as List?)??(d['students'] as List?)??(d['results'] as List?)??[];
      }catch(_){suggestions=(f['suggested'] as List?)??[];}
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  Future<void> act(String path,Map<String,dynamic> body,String ok) async {
    try{await ApiClient.instance.postJson(path,body);
      if(mounted) snack(context,ok); load();
    }catch(e){if(mounted) snack(context,'$e');}
  }
  Widget person(Map<String,dynamic> u,{required bool request})=>Card(
    margin:const EdgeInsets.only(bottom:12),
    child:Padding(padding:const EdgeInsets.all(14),child:Column(children:[
      Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        MsAvatar(name:'${u['name'] ?? 'Student'}',imageUrl:'${u['avatar'] ?? ''}',radius:28,online:u['online']==true),
        const SizedBox(width:12),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[Flexible(child:Text('${u['name'] ?? 'Student'}',
            style:const TextStyle(fontWeight:FontWeight.w800,fontSize:16),overflow:TextOverflow.ellipsis)),
            if(u['online']==true) Container(width:8,height:8,margin:const EdgeInsets.only(left:6),
              decoration:const BoxDecoration(color:MsColors.green,shape:BoxShape.circle))]),
          Text('${u['school'] ?? ''}',style:const TextStyle(color:MsColors.muted,fontSize:12)),
          if(u['mutual']!=null||u['mutualFriends']!=null)
            Text('${u['mutual'] ?? u['mutualFriends']} mutual friends',
              style:const TextStyle(color:MsColors.muted,fontSize:12)),
        ])),
        IconButton(icon:const Icon(Icons.close,size:18,color:MsColors.muted),
          onPressed:()=>setState(()=>dismissed.add('${u['id']}'))),
      ]),
      const SizedBox(height:12),
      Row(children:[
        Expanded(child:FilledButton(
          onPressed:()=>request
            ? act('/api/friends/respond',{'userId':u['id'],'accept':true},'Friend confirmed')
            : act('/api/friends/request',{'userId':u['id']},'Request sent'),
          child:Text(request?'Confirm':'Add Friend'))),
        const SizedBox(width:10),
        Expanded(child:OutlinedButton(
          onPressed:()=>request
            ? act('/api/friends/respond',{'userId':u['id'],'accept':false},'Request removed')
            : setState(()=>dismissed.add('${u['id']}')),
          child:const Text('Remove'))),
      ]),
    ])));
  @override Widget build(BuildContext c){
    final req=incoming.where((e)=>!dismissed.contains('${(e as Map)['id']}')).toList();
    final sug=suggestions.where((e)=>!dismissed.contains('${(e as Map)['id']}') &&
      '${(e)['friendStatus'] ?? 'none'}'=='none').toList();
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:4),
      appBar:AppBar(automaticallyImplyLeading:false,title:const MsLogo(),actions:[
        IconButton(icon:const Icon(Icons.notifications_none),onPressed:()=>snack(c,'Notifications')),
        Padding(padding:const EdgeInsets.only(right:14),
          child:MsAvatar(name:ApiClient.instance.myName,imageUrl:'${ApiClient.instance.user?['avatar'] ?? ''}',radius:17)),
      ]),
      body:loading||error!=null
        ? LoadState(loading:loading,error:error,onRetry:load)
        : RefreshIndicator(onRefresh:load,child:ListView(
          padding:const EdgeInsets.fromLTRB(16,8,16,24),children:[
            Row(children:[const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text('Friends',style:TextStyle(fontSize:30,fontWeight:FontWeight.w900)),
                Text('Connect with classmates from your school.',style:TextStyle(color:MsColors.muted)),
              ])),
              CircleAvatar(backgroundColor:MsColors.black,
                child:IconButton(icon:const Icon(Icons.person_add_alt_outlined,color:Colors.white),
                  onPressed:()=>setState(()=>tab=0))),
            ]),
            const SizedBox(height:18),
            Row(children:[
              Expanded(child:FilledButton(onPressed:()=>setState(()=>tab=0),
                style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(40),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(20)),backgroundColor:tab==0?MsColors.black:MsColors.grey,
                  foregroundColor:tab==0?Colors.white:MsColors.black),
                child:const Text('Suggestions'))),
              const SizedBox(width:10),
              Expanded(child:TextButton(onPressed:()=>setState(()=>tab=1),
                child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                  const Text('Requests',style:TextStyle(color:MsColors.black)),
                  if(req.isNotEmpty) Container(margin:const EdgeInsets.only(left:6),
                    padding:const EdgeInsets.symmetric(horizontal:7,vertical:2),
                    decoration:BoxDecoration(color:MsColors.red,borderRadius:BorderRadius.circular(10)),
                    child:Text('${req.length}',style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.w800))),
                ]))),
            ]),
            const SizedBox(height:20),
            if(tab==0||req.isNotEmpty) ...[
              Row(children:[const Expanded(child:Text('Friend Requests',
                style:TextStyle(fontSize:17,fontWeight:FontWeight.w900))),
                TextButton(onPressed:()=>setState(()=>tab=1),child:const Text('See all'))]),
              if(req.isEmpty) const Padding(padding:EdgeInsets.all(16),
                child:Text('No friend requests.',style:TextStyle(color:MsColors.muted))),
              for(final raw in req) person(Map<String,dynamic>.from(raw as Map),request:true),
            ],
            if(tab==0) ...[
              const SizedBox(height:8),
              Row(children:[const Expanded(child:Text('People you may know',
                style:TextStyle(fontSize:17,fontWeight:FontWeight.w900))),
                TextButton(onPressed:load,child:const Text('See all'))]),
              if(sug.isEmpty) const Padding(padding:EdgeInsets.all(16),
                child:Text('No suggestions right now.',style:TextStyle(color:MsColors.muted))),
              for(final raw in sug) person(Map<String,dynamic>.from(raw as Map),request:false),
            ],
          ])));
  }
}
