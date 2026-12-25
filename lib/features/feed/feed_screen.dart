
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../post/post_card.dart';

/// Real feed for home, school and class scopes from /api/posts.
/// Stories on home from /api/stories. Advertisement Sponsored card
/// inside feed, never popup; ad like is the real /api/ad/like.
class FeedScreen extends StatefulWidget {
  final String scope; final String title;
  const FeedScreen({super.key, required this.scope, required this.title});
  @override State<FeedScreen> createState()=>_FeedScreenState();
}
class _FeedScreenState extends State<FeedScreen> {
  List<dynamic> posts=[]; List<dynamic> stories=[];
  bool loading=true; String? error;
  Map<String,dynamic>? community; List<dynamic> timetable=[];
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try {
      final r=await ApiClient.instance.getJson('/api/posts?scope=${widget.scope}');
      posts=((r as Map)['posts'] as List?) ?? [];
      if (widget.scope=='home') {
        try { final s=await ApiClient.instance.getJson('/api/stories');
          stories=((s as Map)['stories'] as List?) ?? []; } catch(_){}
      }
      if (widget.scope!='home') {
        try { final cm=await ApiClient.instance.getJson('/api/communities');
          community=Map<String,dynamic>.from(cm as Map); } catch(_){}
      }
      if (widget.scope=='class') {
        try { final t=await ApiClient.instance.getJson('/api/class/timetable');
          timetable=((t as Map)['timetable'] as List?) ?? []; } catch(_){}
      }
    } catch(e){ error='$e'; }
    if(mounted) setState(()=>loading=false);
  }
  @override Widget build(BuildContext c){
    if (loading||error!=null) return LoadState(loading:loading,error:error,onRetry:load);
    final me=ApiClient.instance.user ?? {};
    final headerName = widget.scope=='home' ? 'Good day, ${ApiClient.instance.myName.split(' ').first}'
      : widget.scope=='school' ? '${community?['school']?['name'] ?? me['school'] ?? 'School'}'
      : '${community?['class']?['name'] ?? me['class_level'] ?? 'Class'}';
    final sub = widget.scope=='home' ? '${me['school'] ?? ''}'
      : widget.scope=='school' ? '${community?['school']?['memberCount'] ?? ''} members - school community'
      : '${community?['class']?['memberCount'] ?? ''} classmates - class community';
    return RefreshIndicator(onRefresh:load,child:ListView(
      padding:const EdgeInsets.fromLTRB(16,8,16,24),children:[
        Text(headerName,style:const TextStyle(fontSize:26,fontWeight:FontWeight.w800)),
        Text(sub,style:const TextStyle(color:MsColors.muted)),
        if (stories.isNotEmpty) ...[const SizedBox(height:16),
          SizedBox(height:96,child:ListView.separated(scrollDirection:Axis.horizontal,
            itemCount:stories.length,separatorBuilder:(_,__)=>const SizedBox(width:14),
            itemBuilder:(_,i){
              final s=Map<String,dynamic>.from(stories[i] as Map);
              final a=Map<String,dynamic>.from((s['author'] as Map?) ?? {});
              return GestureDetector(onTap:() async {
                try{ await ApiClient.instance.postJson('/api/stories/${s['id']}/view'); }catch(_){}
                if(c.mounted) showDialog(context:c,builder:(_)=>Dialog(child:Padding(
                  padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[
                    Text('${a['name'] ?? 'Story'}',style:const TextStyle(fontWeight:FontWeight.w800,fontSize:18)),
                    const SizedBox(height:10),
                    if (ApiClient.instance.mediaUrl(s['image']).isNotEmpty)
                      Image.network(ApiClient.instance.mediaUrl(s['image']),fit:BoxFit.cover),
                    if ('${s['text'] ?? ''}'.isNotEmpty) Padding(padding:const EdgeInsets.only(top:10),
                      child:SelectableText('${s['text']}')),
                  ]))));
              },child:Column(children:[
                Container(padding:const EdgeInsets.all(3),
                  decoration:BoxDecoration(shape:BoxShape.circle,
                    border:Border.all(color:[MsColors.yellow,MsColors.red,MsColors.green][i%3],width:3)),
                  child:MsAvatar(name:'${a['name'] ?? 'S'}',imageUrl:'${a['avatar'] ?? ''}',radius:27)),
                const SizedBox(height:6),
                SizedBox(width:64,child:Text('${a['name'] ?? ''}',maxLines:1,overflow:TextOverflow.ellipsis,
                  textAlign:TextAlign.center,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600))),
              ]));
            }))],
        if (widget.scope=='class' && timetable.isNotEmpty) ...[
          const SectionTitle(title:'Timetable'),
          Card(child:Column(children:[
            for(final raw in timetable) Builder(builder:(_){
              final t=Map<String,dynamic>.from(raw as Map);
              return ListTile(leading:Text('${t['day'] ?? ''}',style:const TextStyle(fontWeight:FontWeight.w800)),
                title:Text('${t['subject'] ?? ''}'),
                subtitle:Text('Period ${t['period'] ?? ''} ${t['teacher'] ?? ''}'));
            })]))],
        const SizedBox(height:14),
        if (posts.isEmpty) LoadState(loading:false,onRetry:load,empty:true,
          emptyText:'No posts here yet. Create the first post.'),
        for (var i=0;i<posts.length;i++) ...[
          PostCard(post:Map<String,dynamic>.from(posts[i] as Map),onChanged:load),
          const SizedBox(height:14),
          if (widget.scope=='home' && i==1) ...[const SponsoredCard(),const SizedBox(height:14)],
        ],
        if (widget.scope=='home' && posts.length<2) const SponsoredCard(),
      ]));
  }
}
class SponsoredCard extends StatefulWidget {
  const SponsoredCard({super.key});
  @override State<SponsoredCard> createState()=>_SponsoredCardState();
}
class _SponsoredCardState extends State<SponsoredCard> {
  int likes=0; bool liked=false;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    try{ final r=await ApiClient.instance.getJson('/api/ad/like');
      if(mounted) setState((){likes=(r as Map)['likes']??0;liked=r['liked']==true;}); }catch(_){}
  }
  @override Widget build(BuildContext c)=>Card(child:Padding(padding:const EdgeInsets.all(14),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Row(children:[CircleAvatar(backgroundColor:MsColors.black,
          child:Icon(Icons.campaign,color:Colors.white,size:18)),SizedBox(width:10),
        Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Advertisement',style:TextStyle(fontWeight:FontWeight.w800)),
          Text('Sponsored',style:TextStyle(color:MsColors.muted,fontSize:12))])]),
      const SizedBox(height:10),
      const Text('Sponsored content appears inside this card in the feed, never as a popup.'),
      const SizedBox(height:6),
      TextButton.icon(onPressed:() async {
          try{ final r=await ApiClient.instance.postJson('/api/ad/like');
            setState((){likes=(r as Map)['likes']??likes;liked=r['liked']==true;}); }
          catch(e){ if(c.mounted) snack(c,'$e'); }
        },icon:Icon(liked?Icons.favorite:Icons.favorite_border,color:liked?MsColors.red:null),
        label:Text('$likes')),
    ])));
}
