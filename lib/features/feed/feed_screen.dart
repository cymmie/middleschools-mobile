
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../post/post_card.dart';
import '../stories/stories_screen.dart';
import '../create_post/create_post_screen.dart';

/// Real feed for home, school and class scopes from /api/posts.
/// Stories on home from /api/stories. Advertisement Sponsored card
/// inside feed, never popup. Adsterra Smart Link opens only when
/// the student taps Learn More inside this same card; placement
/// is unchanged and it never auto-opens or pops up.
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
        if(widget.scope!='home') ...[
          Text(headerName,style:const TextStyle(fontSize:26,fontWeight:FontWeight.w800)),
          Text(sub,style:const TextStyle(color:MsColors.muted)),
        ],
        if (widget.scope=='home') ...[
          SizedBox(height:96,child:ListView.separated(scrollDirection:Axis.horizontal,
            itemCount:stories.length+1,separatorBuilder:(_,__)=>const SizedBox(width:14),
            itemBuilder:(_,rawIndex){
              if(rawIndex==0){
                return GestureDetector(
                  onTap:()=>Navigator.push(c,MaterialPageRoute(
                    builder:(_)=>const CreatePostScreen(initialMode:'story'))),
                  child:Column(children:[
                    Stack(children:[
                      MsAvatar(name:ApiClient.instance.myName,
                        imageUrl:'${me['avatar'] ?? ''}',radius:30),
                      Positioned(right:0,bottom:0,child:Container(
                        padding:const EdgeInsets.all(2),
                        decoration:const BoxDecoration(color:MsColors.grey,shape:BoxShape.circle),
                        child:const Icon(Icons.add,size:15))),
                    ]),
                    const SizedBox(height:6),
                    const SizedBox(width:64,child:Text('Your Story',
                      textAlign:TextAlign.center,
                      style:TextStyle(fontSize:12,fontWeight:FontWeight.w600))),
                  ]));
              }
              final i=rawIndex-1;
              final s=Map<String,dynamic>.from(stories[i] as Map);
              final a=Map<String,dynamic>.from((s['author'] as Map?) ?? {});
              return GestureDetector(onTap:(){
                Navigator.push(c,MaterialPageRoute(builder:(_)=>StoryViewerScreen(
                  stories:stories.map((e)=>Map<String,dynamic>.from(e as Map)).toList(),
                  initialIndex:i)));
              },child:Column(children:[
                Container(padding:const EdgeInsets.all(3),
                  decoration:BoxDecoration(shape:BoxShape.circle,
                    border:Border.all(color:[MsColors.yellow,MsColors.red,MsColors.green][i%3],width:3)),
                  child:MsAvatar(name:'${a['name'] ?? 'S'}',imageUrl:'${a['avatar'] ?? ''}',radius:27)),
                const SizedBox(height:6),
                SizedBox(width:64,child:Text('${a['name'] ?? ''}'.split(' ').first,maxLines:1,overflow:TextOverflow.ellipsis,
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
          if (widget.scope=='home' && i==0) ...[const SponsoredCard(),const SizedBox(height:14)],
        ],
        if (widget.scope=='home' && posts.isEmpty) const SponsoredCard(),
      ]));
  }
}
class SponsoredCard extends StatefulWidget {
  const SponsoredCard({super.key});
  @override State<SponsoredCard> createState()=>_SponsoredCardState();
}
class _SponsoredCardState extends State<SponsoredCard> {
  int likes=0; bool liked=false; String smartLink='';
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    try{ final r=await ApiClient.instance.getJson('/api/ad/like');
      if(mounted) setState((){likes=(r as Map)['likes']??0;liked=r['liked']==true;smartLink='${r['smartLink'] ?? r['smart_link'] ?? ''}';}); }catch(_){}
  }
  @override Widget build(BuildContext c)=>Card(child:Padding(
    padding:const EdgeInsets.all(14),child:Column(
    crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[
        Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
          decoration:BoxDecoration(color:MsColors.grey,borderRadius:BorderRadius.circular(6)),
          child:const Text('Advertisement',style:TextStyle(fontSize:11,fontWeight:FontWeight.w700))),
        const SizedBox(width:8),
        const Text('Sponsored',style:TextStyle(color:MsColors.muted,fontSize:12)),
        const Spacer(),const Icon(Icons.more_horiz,color:MsColors.muted),
      ]),
      const SizedBox(height:12),
      Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('Back-to-School\nEssentials',style:TextStyle(
            fontSize:21,height:1.1,fontWeight:FontWeight.w900)),
          const SizedBox(height:8),
          const Text('Notebooks, pens, bags\n& more from NGN 500.',
            style:TextStyle(color:MsColors.muted,fontSize:13,height:1.35)),
          const SizedBox(height:14),
          FilledButton(onPressed:() async {
              // Smart Link only from this card tap, never popup/auto.
              final uri=Uri.tryParse(smartLink);
              if(uri!=null && uri.scheme=='https'){
                await launchUrl(uri,mode:LaunchMode.externalApplication);
              } else if(c.mounted) {
                snack(c,'Advertisement link is opening soon.');
              }
            },child:Row(mainAxisSize:MainAxisSize.min,children:[
              const Text('Learn More'),const SizedBox(width:6),
              Icon(liked?Icons.favorite:Icons.arrow_forward,
                size:16,color:liked?MsColors.red:Colors.white),
              const SizedBox(width:5),Text('$likes'),
            ])),
          TextButton.icon(onPressed:() async {
              try{final r=await ApiClient.instance.postJson('/api/ad/like');
                setState((){likes=(r as Map)['likes']??likes;liked=r['liked']==true;});
              }catch(e){if(c.mounted) snack(c,'$e');}
            },icon:Icon(liked?Icons.favorite:Icons.favorite_border,
              size:17,color:liked?MsColors.red:null),
            label:Text(liked?'Liked':'Like')),
        ])),
        const SizedBox(width:12),
        Container(width:132,height:132,decoration:const BoxDecoration(
            color:MsColors.yellow,shape:BoxShape.circle),
          alignment:Alignment.center,
          child:const Column(mainAxisAlignment:MainAxisAlignment.center,children:[
            Text('SCHOOL\nSUPPLIES',textAlign:TextAlign.center,
              style:TextStyle(fontSize:10,fontWeight:FontWeight.w900)),
            SizedBox(height:6),
            Icon(Icons.backpack_outlined,size:58,color:MsColors.black),
            Icon(Icons.menu_book_outlined,size:30,color:MsColors.black),
          ])),
      ]),
    ])));
}
