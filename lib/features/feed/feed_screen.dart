
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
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

  Future<void> openCreate({String? type,String text=''}) async {
    final done=await Navigator.push(context,MaterialPageRoute(builder:(_)=>
      CreatePostScreen(initialScope:widget.scope,initialType:type,initialText:text)));
    if(done==true) load();
  }
  Widget typeChip(String label,IconData icon,Color bg,String type,String prefix)=>
    ActionChip(avatar:Icon(icon,size:17),label:Text(label),
      backgroundColor:bg,side:BorderSide.none,
      onPressed:()=>openCreate(type:type,text:prefix));
  Widget schoolHeader(Map<String,dynamic> me){
    final school=Map<String,dynamic>.from((community?['school'] as Map?)??{});
    final name='${school['name'] ?? me['school'] ?? 'School'}';
    final members=school['memberCount'] ?? '';
    final online=school['onlineCount'] ?? school['online'];
    final photos=posts.where((e)=>'${(e as Map)['image'] ?? e['imageKey'] ?? ''}'.isNotEmpty).toList();
    final cover=photos.isEmpty?'':ApiClient.instance.mediaUrl('${(photos.first as Map)['image'] ?? ''}');
    return Card(clipBehavior:Clip.antiAlias,child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        Stack(children:[
          Container(height:170,width:double.infinity,color:MsColors.black,
            child:cover.isEmpty?const Center(child:Icon(Icons.school_outlined,color:MsColors.yellow,size:72))
              :Image.network(cover,fit:BoxFit.cover)),
          Positioned(left:16,bottom:12,child:ClipRRect(
            borderRadius:BorderRadius.circular(14),
            child:Image.asset('assets/icon/icon-512.png',width:72,height:72,fit:BoxFit.cover))),
          if(photos.isNotEmpty) Positioned(right:12,bottom:12,child:Container(
            padding:const EdgeInsets.symmetric(horizontal:9,vertical:5),
            decoration:BoxDecoration(color:Colors.black87,borderRadius:BorderRadius.circular(20)),
            child:Row(mainAxisSize:MainAxisSize.min,children:[
              const Icon(Icons.photo_camera_outlined,color:Colors.white,size:16),
              const SizedBox(width:5),
              Text('${photos.length} photos',style:const TextStyle(color:Colors.white,fontSize:12,fontWeight:FontWeight.w700)),
            ]))),
        ]),
        Padding(padding:const EdgeInsets.all(16),child:Column(
          crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[Expanded(child:Text(name,style:const TextStyle(fontSize:24,fontWeight:FontWeight.w900))),
              const Icon(Icons.verified,size:21)]),
            const SizedBox(height:4),
            const Row(children:[Icon(Icons.location_on_outlined,size:17,color:MsColors.muted),
              SizedBox(width:4),Text('Saki, Oyo State',style:TextStyle(color:MsColors.muted))]),
            const SizedBox(height:14),
            Row(children:[
              Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text('$members',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
                const Text('Members',style:TextStyle(color:MsColors.muted,fontSize:12))]),
              if(online!=null) ...[const SizedBox(width:28),
                Container(width:10,height:10,decoration:const BoxDecoration(color:MsColors.green,shape:BoxShape.circle)),
                const SizedBox(width:7),
                Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text('$online',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
                  const Text('Online now',style:TextStyle(color:MsColors.muted,fontSize:12))])],
              const Spacer(),const Icon(Icons.people_outline,color:MsColors.muted),
            ]),
            const SizedBox(height:14),
            // Auto joined and followed from school/class on signup:
            // no Join or Follow button here, Share only.
            OutlinedButton.icon(onPressed:() async {
                await Clipboard.setData(ClipboardData(text:'$name on MiddleSchools - https://middleschools.pages.dev'));
                if(mounted) snack(context,'School link copied');
              },icon:const Icon(Icons.share_outlined,size:18),label:const Text('Share'),
              style:OutlinedButton.styleFrom(minimumSize:const Size(double.infinity,46))),
          ])),
      ]));
  }
  Widget classHeader(Map<String,dynamic> me){
    final klass=Map<String,dynamic>.from((community?['class'] as Map?)??{});
    final name='${klass['name'] ?? me['class_level'] ?? 'Class'}';
    final members=klass['memberCount'] ?? '';
    final online=klass['onlineCount'] ?? klass['online'];
    final rep=klass['rep'] as Map?;
    return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          ClipRRect(borderRadius:BorderRadius.circular(14),
            child:Image.asset('assets/icon/icon-512.png',width:72,height:72,fit:BoxFit.cover)),
          const SizedBox(width:14),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[Text(name,style:const TextStyle(fontSize:27,fontWeight:FontWeight.w900)),
              const SizedBox(width:8),
              Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:4),
                decoration:BoxDecoration(color:MsColors.black,borderRadius:BorderRadius.circular(20)),
                child:const Row(mainAxisSize:MainAxisSize.min,children:[
                  Icon(Icons.circle,color:MsColors.yellow,size:8),SizedBox(width:5),
                  Text('Class',style:TextStyle(color:Colors.white,fontSize:12,fontWeight:FontWeight.w800))]))]),
            const SizedBox(height:5),
            Row(children:[const Icon(Icons.location_on_outlined,size:16,color:MsColors.muted),
              const SizedBox(width:4),Expanded(child:Text('${me['school'] ?? ''}',
                style:const TextStyle(fontWeight:FontWeight.w700)))]),
            if(rep!=null) Padding(padding:const EdgeInsets.only(top:4),
              child:Text('Class rep: ${rep['name'] ?? ''}',style:const TextStyle(color:MsColors.muted))),
          ])),
          FilledButton(onPressed:load,child:const Text('View Class >')),
        ]),
        const SizedBox(height:14),
        Row(children:[const Icon(Icons.people_outline,size:19),const SizedBox(width:6),
          Text('$members Members',style:const TextStyle(fontWeight:FontWeight.w800)),
          if(online!=null) ...[const SizedBox(width:18),
            Container(width:10,height:10,decoration:const BoxDecoration(color:MsColors.green,shape:BoxShape.circle)),
            const SizedBox(width:6),Text('$online Online',style:const TextStyle(fontWeight:FontWeight.w800))],
          const Spacer(),const Icon(Icons.more_horiz,color:MsColors.muted)]),
      ])));
  }
  Widget scopedComposer(Map<String,dynamic> me){
    final school=widget.scope=='school';
    return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[MsAvatar(name:ApiClient.instance.myName,imageUrl:'${me['avatar'] ?? ''}',radius:22),
          const SizedBox(width:10),
          Expanded(child:InkWell(onTap:()=>openCreate(),child:Container(
            padding:const EdgeInsets.symmetric(horizontal:14,vertical:13),
            decoration:BoxDecoration(color:MsColors.grey,borderRadius:BorderRadius.circular(10)),
            child:Text(school?'Share with your school':'Share with your class...',
              style:const TextStyle(color:MsColors.muted))))),
          IconButton(onPressed:()=>openCreate(),icon:const Icon(Icons.image_outlined)),
          if(!school) IconButton.filled(onPressed:()=>openCreate(),
            icon:const Icon(Icons.send,size:18)),
        ]),
        const SizedBox(height:12),
        if(school) Wrap(spacing:8,runSpacing:8,children:[
          typeChip('Announcement',Icons.campaign_outlined,const Color(0xFFFFF0B8),'Announcement','Announcement: '),
          typeChip('Big news',Icons.bolt_outlined,const Color(0xFFE9DFF7),'Achievement','Big news! '),
          typeChip('School news',Icons.newspaper_outlined,const Color(0xFFDCEEFF),'School News','School news: '),
          typeChip('Upcoming event',Icons.event_outlined,const Color(0xFFFFE0DE),'Event','Upcoming event: '),
          typeChip('School activity',Icons.groups_outlined,const Color(0xFFDDF3E4),'Activity','School activity: '),
        ]) else Row(children:[
          for(final t in [
            ('Announcement',Icons.campaign_outlined,const Color(0xFFFFF0B8),'Class Announcement','Class announcement: '),
            ('Assignment',Icons.assignment_outlined,const Color(0xFFFFE0DE),'Assignment','Assignment: '),
            ('Lesson update',Icons.menu_book_outlined,const Color(0xFFDCEEFF),'Lesson Update','Lesson update: '),
            ('Study material',Icons.layers_outlined,const Color(0xFFDDF3E4),'Study Material','Study material: '),
            ('Quick question',Icons.help_outline,const Color(0xFFE9DFF7),'Question','Quick question: '),
          ]) Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:3),
            child:InkWell(onTap:()=>openCreate(type:t.$4,text:t.$5),
              child:Container(padding:const EdgeInsets.symmetric(vertical:12,horizontal:2),
                decoration:BoxDecoration(color:t.$3,borderRadius:BorderRadius.circular(12)),
                child:Column(children:[Icon(t.$2,size:24),const SizedBox(height:6),
                  Text(t.$1,textAlign:TextAlign.center,style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700))]))))),
        ]),
      ])));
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
        if(widget.scope=='school') ...[schoolHeader(me),const SizedBox(height:14),scopedComposer(me)],
        if(widget.scope=='class') ...[classHeader(me),const SizedBox(height:14)],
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
          Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
            crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[const Expanded(child:Text('Timetable',
                style:TextStyle(fontSize:20,fontWeight:FontWeight.w900))),
                Chip(avatar:const Icon(Icons.calendar_today_outlined,size:16),
                  label:Text('${timetable.first['day'] ?? 'Today'} >'))]),
              const SizedBox(height:10),
              for(var i=0;i<timetable.length;i++) Builder(builder:(_){
                final t=Map<String,dynamic>.from(timetable[i] as Map);
                return Padding(padding:const EdgeInsets.symmetric(vertical:8),
                  child:Row(children:[
                    Container(width:4,height:46,color:[MsColors.yellow,MsColors.red,MsColors.green][i%3]),
                    const SizedBox(width:10),
                    Container(width:58,padding:const EdgeInsets.symmetric(vertical:7),
                      decoration:BoxDecoration(color:MsColors.grey,borderRadius:BorderRadius.circular(8)),
                      child:Text('Period\n${t['period'] ?? ''}',textAlign:TextAlign.center,
                        style:const TextStyle(fontWeight:FontWeight.w800,fontSize:12))),
                    const SizedBox(width:12),
                    Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Text('${t['subject'] ?? ''}',style:const TextStyle(fontWeight:FontWeight.w900)),
                      if('${t['teacher'] ?? ''}'.isNotEmpty)
                        Text('${t['teacher']}',style:const TextStyle(color:MsColors.muted,fontSize:12)),
                    ])),
                    CircleAvatar(backgroundColor:[const Color(0xFFFFF0B8),const Color(0xFFFFE0DE),const Color(0xFFDDF3E4)][i%3],
                      child:Icon([Icons.calculate_outlined,Icons.menu_book_outlined,Icons.eco_outlined][i%3],color:MsColors.black)),
                  ]));
              }),
            ]))),
          const SizedBox(height:14),
        ],
        if(widget.scope=='class') ...[
          Builder(builder:(_){
            final assignments=posts.where((e)=>'${(e as Map)['type'] ?? ''}'=='Assignment').toList();
            if(assignments.isEmpty) return const SizedBox.shrink();
            final a=Map<String,dynamic>.from(assignments.first as Map);
            return Padding(padding:const EdgeInsets.only(bottom:14),
              child:Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
                crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Row(children:[Container(padding:const EdgeInsets.all(10),
                      decoration:BoxDecoration(color:const Color(0xFFFFE0DE),borderRadius:BorderRadius.circular(10)),
                      child:const Icon(Icons.description_outlined,color:MsColors.red)),
                    const SizedBox(width:12),
                    Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      const Text('Assignment',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
                      Text('${a['text'] ?? ''}',maxLines:2,overflow:TextOverflow.ellipsis,
                        style:const TextStyle(color:MsColors.muted)),
                    ])),const Icon(Icons.more_vert,color:MsColors.red)]),
                  const SizedBox(height:14),
                  FilledButton(onPressed:load,style:FilledButton.styleFrom(
                    minimumSize:const Size(double.infinity,48)),
                    child:const Text('View Assignment  ->')),
                ]))));
          }),
          scopedComposer(me),
          const SizedBox(height:16),
          Row(children:[const Expanded(child:Text('Class Posts',
            style:TextStyle(fontSize:20,fontWeight:FontWeight.w900))),
            TextButton(onPressed:load,child:const Text('See All >'))]),
        ],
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
  int likes=0; bool liked=false;
  // Adsterra Smart Link, opened only from Learn More inside this card.
  String smartLink='https://full-measure.org/4/4162804160d7424f0df76e48c546cc29';
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    try{ final r=await ApiClient.instance.getJson('/api/ad/like');
      if(mounted) setState((){likes=(r as Map)['likes']??0;liked=r['liked']==true;final backendLink='${r['smartLink'] ?? r['smart_link'] ?? ''}';
        if(backendLink.startsWith('https://')) smartLink=backendLink;}); }catch(_){}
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
