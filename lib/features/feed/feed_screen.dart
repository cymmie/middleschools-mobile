import 'dart:async';
import 'package:flutter/material.dart';
import '../../host/expo_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../post/post_card.dart';
import '../stories/stories_screen.dart';
import '../create_post/create_post_screen.dart';
import '../stories/create_story_screen.dart';
import '../../host/push_calls.dart';

/// Real feed for home, school and class scopes from /api/posts.
/// Stories on home from /api/stories. Advertisement Sponsored card
/// inside feed, never popup. Adsterra Smart Link opens only when
/// the student taps Learn More inside this same card; placement
/// is unchanged and it never auto-opens or pops up.
///
/// Premium approved layout (ui-approved/home, school, class):
/// warm white background, 12px gutters, tight 12px card spacing,
/// white 20px-radius cards with layered soft shadow (MsCard /
/// msCardDecoration), Nunito hierarchy - 900 headings, 800 names,
/// 600 body, muted 12.5 meta lines.
class FeedScreen extends StatefulWidget {
  final String scope; final String title;
  const FeedScreen({super.key, required this.scope, required this.title});
  @override State<FeedScreen> createState()=>_FeedScreenState();
}
class _FeedScreenState extends State<FeedScreen> {
  List<dynamic> posts=[]; List<dynamic> stories=[];
  bool loading=true; String? error;
  Map<String,dynamic>? community; List<dynamic> timetable=[];
  StreamSubscription<Map<String,dynamic>>? _pushSub;
  @override void initState(){super.initState();load();
    // Correction 7 realtime: Firebase push syncs the feed silently
    // in the background. No refresh, no blink, no scroll jump -
    // the student keeps reading while new posts/likes merge in.
    _pushSub=PushCalls.events.stream.listen((_)=>load(silent:true));}
  @override void dispose(){_pushSub?.cancel();super.dispose();}
  Future<void> load({bool silent=false}) async {
    // Only the very first load shows the loading state. Every
    // later sync (push, return from Create Post, delete) merges
    // silently over what is already on screen.
    if(!silent && posts.isEmpty) setState((){loading=true;error=null;});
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
    } catch(e){ if(posts.isEmpty) error='$e'; }
    if(mounted) setState(()=>loading=false);
  }

  Future<void> openCreate({String? type,String text=''}) async {
    final done=await Navigator.push(context,MaterialPageRoute(builder:(_)=>
      CreatePostScreen(initialScope:widget.scope,initialType:type,initialText:text)));
    if(done==true) load(silent:true);
  }

  /// Approved create-post type chip: tinted rounded pill,
  /// coloured icon, bold label. Tints stay yellow/red/green.
  Widget typeChip(String label,IconData icon,Color bg,Color iconColor,
      String type,String prefix)=>Material(color:bg,
    borderRadius:BorderRadius.circular(12),clipBehavior:Clip.antiAlias,
    child:InkWell(onTap:()=>openCreate(type:type,text:prefix),
      child:Padding(padding:const EdgeInsets.symmetric(
          horizontal:11,vertical:7),
        child:Row(mainAxisSize:MainAxisSize.min,children:[
          Icon(icon,size:16,color:iconColor),const SizedBox(width:6),
          Text(label,style:const TextStyle(fontSize:12,
            fontWeight:FontWeight.w800,color:MsColors.black)),
        ]))));

  /// Distinct real post authors, for the school members avatar stack.
  List<Map<String,dynamic>> memberAvatars(){
    final seen=<String>{}; final out=<Map<String,dynamic>>[];
    for(final raw in posts){
      final e=Map<String,dynamic>.from(raw as Map);
      final a=e['author'] is Map
        ? Map<String,dynamic>.from(e['author'] as Map)
        : {'id':e['uid'],'name':e['name'],'avatar':e['avatar']};
      final key='${a['id'] ?? a['name'] ?? ''}';
      if(key.isEmpty || !seen.add(key)) continue;
      out.add(a);
      if(out.length==4) break;
    }
    return out;
  }

  Widget statBlock(String value,String label)=>Column(
    crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(value,style:const TextStyle(fontSize:18,fontWeight:FontWeight.w900,
        letterSpacing:-0.4,height:1.1)),
      const SizedBox(height:1),
      Text(label,style:const TextStyle(color:MsColors.muted,fontSize:11.5,
        fontWeight:FontWeight.w600)),
    ]);

  Widget schoolHeader(Map<String,dynamic> me){
    final school=Map<String,dynamic>.from((community?['school'] as Map?)??{});
    final name='${school['name'] ?? me['school'] ?? 'School'}';
    final members=school['memberCount'] ?? '';
    final online=school['onlineCount'] ?? school['online'];
    final photos=posts.where((e)=>'${(e as Map)['image'] ?? e['imageKey'] ?? ''}'.isNotEmpty).toList();
    final cover=photos.isEmpty?'':ApiClient.instance.mediaUrl('${(photos.first as Map)['image'] ?? ''}');
    final avatars=memberAvatars();
    final dark=Theme.of(context).brightness==Brightness.dark;
    return Container(decoration:msCardDecoration(context),
      child:ClipRRect(borderRadius:BorderRadius.circular(20),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Stack(children:[
            Container(height:148,width:double.infinity,color:MsColors.black,
              child:cover.isEmpty
                ? const Center(child:Icon(ExpoIcons.school_outlined,
                    color:MsColors.yellow,size:56))
                : Image.network(cover,headers:ApiClient.instance.mediaHeadersFor(cover),fit:BoxFit.cover,
                    errorBuilder:(_,__,___)=>const Center(child:Icon(
                      ExpoIcons.school_outlined,color:MsColors.yellow,size:56)))),
            const Positioned.fill(child:DecoratedBox(
              decoration:BoxDecoration(gradient:LinearGradient(
                begin:Alignment.topCenter,end:Alignment.bottomCenter,
                colors:[Colors.transparent,Color(0x33000000)],
                stops:[0.55,1])))),
            Positioned(left:14,bottom:12,child:Container(
              decoration:BoxDecoration(
                borderRadius:BorderRadius.circular(15),
                border:Border.all(color:Colors.white,width:3),
                boxShadow:const[BoxShadow(color:Color(0x33000000),
                  blurRadius:14,offset:Offset(0,5))]),
              child:ClipRRect(borderRadius:BorderRadius.circular(12),
                child:Image.asset('assets/icon/icon-512.png',
                  width:58,height:58,fit:BoxFit.cover)))),
            if(photos.isNotEmpty) Positioned(right:12,bottom:12,child:Container(
              padding:const EdgeInsets.symmetric(horizontal:8,vertical:5),
              decoration:BoxDecoration(color:const Color(0xB3000000),
                borderRadius:BorderRadius.circular(20)),
              child:Row(mainAxisSize:MainAxisSize.min,children:[
                const Icon(ExpoIcons.photo_camera_outlined,
                  color:Colors.white,size:13),
                const SizedBox(width:5),
                Text('${photos.length} photos',
                  style:const TextStyle(color:Colors.white,fontSize:11,
                    fontWeight:FontWeight.w800)),
              ]))),
          ]),
          Padding(padding:const EdgeInsets.fromLTRB(14,12,14,13),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[
                Flexible(child:Text(name,maxLines:2,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900,
                    letterSpacing:-0.5,height:1.12))),
                const SizedBox(width:6),
                Icon(ExpoIcons.verified,size:18,
                  color:dark?Colors.white:MsColors.black),
              ]),
              const SizedBox(height:5),
              const Row(children:[
                Icon(ExpoIcons.location_on_outlined,size:14,color:MsColors.muted),
                SizedBox(width:4),
                Text('Saki, Oyo State',style:TextStyle(color:MsColors.muted,
                  fontSize:12.5,fontWeight:FontWeight.w600)),
              ]),
              const SizedBox(height:12),
              Row(children:[
                statBlock('$members','Members'),
                if(avatars.isNotEmpty) ...[
                  const SizedBox(width:12),
                  SizedBox(width:26.0+(avatars.length-1)*15,height:26,
                    child:Stack(children:[
                      for(var i=0;i<avatars.length;i++)
                        Positioned(left:i*15.0,child:Container(
                          decoration:BoxDecoration(shape:BoxShape.circle,
                            border:Border.all(
                              color:dark?const Color(0xFF171717):Colors.white,
                              width:2)),
                          child:MsAvatar(name:'${avatars[i]['name'] ?? 'S'}',
                            imageUrl:'${avatars[i]['avatar'] ?? ''}',
                            radius:11.5))),
                    ])),
                ],
                if(online!=null) ...[
                  const SizedBox(width:14),
                  Container(width:1,height:28,
                    color:dark?const Color(0xFF2A2A2A):MsColors.line),
                  const SizedBox(width:14),
                  Container(width:8,height:8,decoration:const BoxDecoration(
                    color:MsColors.green,shape:BoxShape.circle)),
                  const SizedBox(width:8),
                  statBlock('$online','Online now'),
                ],
                const Spacer(),
                const Icon(ExpoIcons.people_outline,color:MsColors.muted,size:19),
              ]),
              const SizedBox(height:12),
              // Auto joined and followed from school/class on signup:
              // no Join or Follow button here, Share only.
              Material(color:Colors.transparent,
                borderRadius:BorderRadius.circular(14),
                clipBehavior:Clip.antiAlias,
                child:InkWell(onTap:() async {
                    await Clipboard.setData(ClipboardData(
                      text:'$name on MiddleSchools - https://middleschools.pages.dev'));
                    if(mounted) snack(context,'School link copied');
                  },
                  child:Container(height:42,alignment:Alignment.center,
                    decoration:BoxDecoration(
                      borderRadius:BorderRadius.circular(14),
                      border:Border.all(
                        color:dark?const Color(0xFF2A2A2A):MsColors.line)),
                    child:const Row(mainAxisAlignment:MainAxisAlignment.center,
                      children:[
                        Icon(ExpoIcons.share_outlined,size:16),
                        SizedBox(width:8),
                        Text('Share',style:TextStyle(fontSize:13.5,
                          fontWeight:FontWeight.w900)),
                      ])))),
            ])),
        ])));
  }

  Widget classHeader(Map<String,dynamic> me){
    final klass=Map<String,dynamic>.from((community?['class'] as Map?)??{});
    final name='${klass['name'] ?? me['class_level'] ?? 'Class'}';
    final members=klass['memberCount'] ?? '';
    final online=klass['onlineCount'] ?? klass['online'];
    final rep=klass['rep'] as Map?;
    final dark=Theme.of(context).brightness==Brightness.dark;
    return MsCard(padding:const EdgeInsets.all(13),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          ClipRRect(borderRadius:BorderRadius.circular(13),
            child:Image.asset('assets/icon/icon-512.png',
              width:58,height:58,fit:BoxFit.cover)),
          const SizedBox(width:11),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
            children:[
              Row(children:[
                Flexible(child:Text(name,maxLines:1,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(fontSize:21,fontWeight:FontWeight.w900,
                    letterSpacing:-0.6,height:1.1))),
                const SizedBox(width:8),
                Container(padding:const EdgeInsets.symmetric(
                    horizontal:8,vertical:3),
                  decoration:BoxDecoration(color:MsColors.black,
                    borderRadius:BorderRadius.circular(20)),
                  child:const Row(mainAxisSize:MainAxisSize.min,children:[
                    Icon(ExpoIcons.circle,color:MsColors.yellow,size:8),
                    SizedBox(width:5),
                    Text('Class',style:TextStyle(color:Colors.white,
                      fontSize:11,fontWeight:FontWeight.w800))])),
              ]),
              const SizedBox(height:6),
              Row(children:[
                const Icon(ExpoIcons.location_on_outlined,size:14,
                  color:MsColors.muted),
                const SizedBox(width:4),
                Expanded(child:Text('${me['school'] ?? ''}',maxLines:1,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(fontSize:12.5,
                    fontWeight:FontWeight.w800))),
              ]),
              if(rep!=null) Padding(padding:const EdgeInsets.only(top:4),
                child:Row(children:[
                  const Icon(ExpoIcons.person_outline,size:14,
                    color:MsColors.muted),
                  const SizedBox(width:4),
                  Expanded(child:Text('Class rep: ${rep['name'] ?? ''}',
                    maxLines:1,overflow:TextOverflow.ellipsis,
                    style:const TextStyle(color:MsColors.muted,fontSize:12,
                      fontWeight:FontWeight.w600))),
                ])),
            ])),
          const SizedBox(width:10),
          Material(color:MsColors.black,
            borderRadius:BorderRadius.circular(12),
            clipBehavior:Clip.antiAlias,
            child:InkWell(onTap:load,
              child:const Padding(padding:EdgeInsets.symmetric(
                  horizontal:11,vertical:8),
                child:Row(mainAxisSize:MainAxisSize.min,children:[
                  Text('View Class',style:TextStyle(color:Colors.white,
                    fontSize:12,fontWeight:FontWeight.w900)),
                  SizedBox(width:4),
                  Icon(ExpoIcons.chevron_right,color:Colors.white,size:14),
                ])))),
        ]),
        const SizedBox(height:12),
        Row(children:[
          const Icon(ExpoIcons.people_outline,size:17),
          const SizedBox(width:7),
          Text('$members Members',style:const TextStyle(fontSize:12.5,
            fontWeight:FontWeight.w800)),
          if(online!=null) ...[
            const SizedBox(width:18),
            Container(width:8,height:8,decoration:const BoxDecoration(
              color:MsColors.green,shape:BoxShape.circle)),
            const SizedBox(width:6),
            Text('$online Online',style:const TextStyle(fontSize:12.5,
              fontWeight:FontWeight.w800))],
          const Spacer(),
          Container(width:30,height:24,alignment:Alignment.center,
            decoration:BoxDecoration(borderRadius:BorderRadius.circular(9),
              border:Border.all(
                color:dark?const Color(0xFF2A2A2A):MsColors.line)),
            child:const Icon(ExpoIcons.more_horiz,size:16,color:MsColors.muted)),
        ]),
      ]));
  }

  Widget scopedComposer(Map<String,dynamic> me){
    final school=widget.scope=='school';
    final dark=Theme.of(context).brightness==Brightness.dark;
    final fieldBg=dark?const Color(0xFF1E1E1E):MsColors.grey;
    return MsCard(padding:const EdgeInsets.all(12),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          MsAvatar(name:ApiClient.instance.myName,
            imageUrl:'${me['avatar'] ?? ''}',radius:19),
          const SizedBox(width:8),
          Expanded(child:InkWell(onTap:()=>openCreate(),
            borderRadius:BorderRadius.circular(12),
            child:Container(
              padding:const EdgeInsets.symmetric(horizontal:12,vertical:10),
              decoration:BoxDecoration(color:fieldBg,
                borderRadius:BorderRadius.circular(12)),
              child:Row(children:[
                Expanded(child:Text(
                  school?'Share with your school':'Share with your class...',
                  maxLines:1,overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:MsColors.muted,fontSize:13,
                    fontWeight:FontWeight.w600))),
                if(!school) ...[
                  const Icon(ExpoIcons.image_outlined,size:18,
                    color:MsColors.muted),
                  const SizedBox(width:10),
                  const Icon(ExpoIcons.add_circle_outline,size:18,
                    color:MsColors.muted),
                ],
              ])))),
          if(school) IconButton(onPressed:()=>openCreate(),
            icon:const Icon(ExpoIcons.image_outlined,size:20))
          else ...[
            const SizedBox(width:10),
            Material(color:MsColors.black,shape:const CircleBorder(),
              child:IconButton(onPressed:()=>openCreate(),
                icon:const Icon(ExpoIcons.send,size:16,color:Colors.white))),
          ],
        ]),
        const SizedBox(height:10),
        if(school) Wrap(spacing:7,runSpacing:7,children:[
          typeChip('Announcement',ExpoIcons.campaign_outlined,
            const Color(0xFFFFF0B8),MsColors.black,
            'Announcement','Announcement: '),
          typeChip('Big news',ExpoIcons.bolt_outlined,
            const Color(0xFFFFE0DE),MsColors.red,
            'Achievement','Big news! '),
          typeChip('School news',ExpoIcons.newspaper_outlined,
            const Color(0xFFFFF6D6),const Color(0xFFB8860B),
            'School News','School news: '),
          typeChip('Upcoming event',ExpoIcons.event_outlined,
            const Color(0xFFFFE0DE),MsColors.red,
            'Event','Upcoming event: '),
          typeChip('School activity',ExpoIcons.groups_outlined,
            const Color(0xFFDDF3E4),const Color(0xFF15803D),
            'Activity','School activity: '),
        ]) else Row(children:[
          for(final t in [
            ('Announcement',ExpoIcons.campaign_outlined,const Color(0xFFFFF0B8),'Class Announcement','Class announcement: '),
            ('Assignment',ExpoIcons.assignment_outlined,const Color(0xFFFFE0DE),'Assignment','Assignment: '),
            ('Lesson update',ExpoIcons.menu_book_outlined,const Color(0xFFFFF6D6),'Lesson Update','Lesson update: '),
            ('Study material',ExpoIcons.layers_outlined,const Color(0xFFDDF3E4),'Study Material','Study material: '),
            ('Quick question',ExpoIcons.help_outline,const Color(0xFFFFE0DE),'Question','Quick question: '),
          ]) Expanded(child:Padding(
            padding:const EdgeInsets.symmetric(horizontal:3),
            child:Material(color:t.$3,borderRadius:BorderRadius.circular(14),
              clipBehavior:Clip.antiAlias,
              child:InkWell(onTap:()=>openCreate(type:t.$4,text:t.$5),
                child:Padding(padding:const EdgeInsets.symmetric(
                    vertical:9,horizontal:2),
                  child:Column(children:[
                    Icon(t.$2,size:20,color:MsColors.black),
                    const SizedBox(height:6),
                    FittedBox(fit:BoxFit.scaleDown,
                      child:Text(t.$1,textAlign:TextAlign.center,maxLines:1,
                        softWrap:false,
                        style:const TextStyle(fontSize:10,height:1.15,
                          fontWeight:FontWeight.w800,color:MsColors.black))),
                  ])))))),
        ]),
      ]));
  }

  /// Compact story face: photo when present, otherwise initials at
  /// approved scale (smaller than the general avatar initials).
  Widget storyAvatar(String name,String? imageUrl,double size,{Color? ring}){
    final url=ApiClient.instance.mediaUrl(imageUrl);
    final parts=name.trim().split(RegExp(r'\s+'))
      .where((e)=>e.isNotEmpty).toList();
    final initials=parts.isEmpty?'M'
      :parts.take(2).map((e)=>e[0].toUpperCase()).join();
    const tints=[Color(0xFFFFF0C2),Color(0xFFFFE3E3),
      Color(0xFFDFF5E6),Color(0xFFFFEAD1)];
    final face=Container(width:size,height:size,alignment:Alignment.center,
      decoration:BoxDecoration(shape:BoxShape.circle,
        color:tints[name.length%tints.length],
        image:url.isEmpty?null:DecorationImage(
          image:NetworkImage(url,headers:ApiClient.instance.mediaHeadersFor(url)),fit:BoxFit.cover)),
      child:url.isEmpty?Text(initials,style:TextStyle(
        color:MsColors.black,fontSize:size*0.30,
        fontWeight:FontWeight.w800,letterSpacing:-0.3)):null);
    if(ring==null) return face;
    return Container(padding:const EdgeInsets.all(2),
      decoration:BoxDecoration(shape:BoxShape.circle,
        border:Border.all(color:ring,width:2.4)),
      child:face);
  }

  /// Approved Home stories row: Your Story with the grey plus badge,
  /// then photo rings in yellow / red / green with first names.
  Widget storiesRow(Map<String,dynamic> me){
    const rings=[MsColors.yellow,MsColors.red,MsColors.green];
    return SizedBox(height:78,child:ListView.separated(
      scrollDirection:Axis.horizontal,
      itemCount:stories.length+1,
      separatorBuilder:(_,__)=>const SizedBox(width:8),
      itemBuilder:(_,rawIndex){
        if(rawIndex==0){
          return GestureDetector(
            // Correction 8: Your Story opens Create Story (media
            // only), never the Create Post screen.
            onTap:() async {
              final done=await Navigator.push(context,MaterialPageRoute(
                builder:(_)=>const CreateStoryScreen()));
              if(done==true) load(silent:true);
            },
            child:Column(children:[
              Stack(children:[
                storyAvatar(ApiClient.instance.myName,'${me['avatar'] ?? ''}',52),
                // Approved grey plus badge, bottom-right of Your Story.
                Positioned(right:0,bottom:1,child:Container(
                  width:18,height:18,alignment:Alignment.center,
                  decoration:BoxDecoration(color:const Color(0xFFB9B9B9),
                    shape:BoxShape.circle,
                    border:Border.all(color:Colors.white,width:2)),
                  child:const Icon(ExpoIcons.add,size:12,color:Colors.white))),
              ]),
              const SizedBox(height:5),
              const SizedBox(width:60,child:FittedBox(fit:BoxFit.scaleDown,
                child:Text('Your Story',textAlign:TextAlign.center,maxLines:1,
                style:TextStyle(fontSize:11,fontWeight:FontWeight.w700)))),
            ]));
        }
        final i=rawIndex-1;
        final s=Map<String,dynamic>.from(stories[i] as Map);
        final a=Map<String,dynamic>.from((s['author'] as Map?) ?? {});
        return GestureDetector(onTap:(){
          Navigator.push(context,MaterialPageRoute(builder:(_)=>StoryViewerScreen(
            stories:stories.map((e)=>Map<String,dynamic>.from(e as Map)).toList(),
            initialIndex:i)));
        },child:Column(children:[
          storyAvatar('${a['name'] ?? 'S'}','${a['avatar'] ?? ''}',48,ring:rings[i%3]),
          const SizedBox(height:5),
          SizedBox(width:56,child:Text(
            '${a['name'] ?? ''}'.trim().split(' ').first,
            maxLines:1,overflow:TextOverflow.ellipsis,
            textAlign:TextAlign.center,
            style:const TextStyle(fontSize:11,fontWeight:FontWeight.w700))),
        ]));
      }));
  }

  Widget timetableCard(){
    const bars=[MsColors.yellow,MsColors.red,MsColors.green];
    const tints=[Color(0xFFFFF0B8),Color(0xFFFFE0DE),Color(0xFFDDF3E4)];
    const icons=[ExpoIcons.calculate_outlined,ExpoIcons.menu_book_outlined,
      ExpoIcons.eco_outlined];
    final dark=Theme.of(context).brightness==Brightness.dark;
    return MsCard(padding:const EdgeInsets.all(13),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
            children:[
              const Text('Timetable',style:TextStyle(fontSize:17,
                fontWeight:FontWeight.w900,letterSpacing:-0.4)),
              const SizedBox(height:2),
              Text('${timetable.first['day'] ?? 'Today'}',
                style:const TextStyle(color:MsColors.muted,fontSize:11.5,
                  fontWeight:FontWeight.w600)),
            ])),
          Material(color:dark?const Color(0xFF1E1E1E):MsColors.grey,
            borderRadius:BorderRadius.circular(10),
            clipBehavior:Clip.antiAlias,
            child:InkWell(onTap:load,
              child:const Padding(padding:EdgeInsets.symmetric(
                  horizontal:9,vertical:6),
                child:Row(mainAxisSize:MainAxisSize.min,children:[
                  Icon(ExpoIcons.calendar_today_outlined,size:13),
                  SizedBox(width:6),
                  Text('Today',style:TextStyle(fontSize:11.5,
                    fontWeight:FontWeight.w800)),
                  SizedBox(width:2),
                  Icon(ExpoIcons.chevron_right,size:13),
                ])))),
        ]),
        const SizedBox(height:6),
        for(var i=0;i<timetable.length;i++) Builder(builder:(_){
          final t=Map<String,dynamic>.from(timetable[i] as Map);
          final time='${t['time'] ?? ''}'.trim();
          return Column(children:[
            if(i>0) Divider(height:1,thickness:1,indent:14,
              color:dark?const Color(0xFF2A2A2A):MsColors.line),
            Padding(padding:const EdgeInsets.symmetric(vertical:8),
              child:Row(children:[
                Container(width:4,height:42,decoration:BoxDecoration(
                  color:bars[i%3],borderRadius:BorderRadius.circular(3))),
                const SizedBox(width:11),
                Container(width:50,padding:const EdgeInsets.symmetric(
                    vertical:6,horizontal:2),
                  decoration:BoxDecoration(
                    color:dark?const Color(0xFF1E1E1E):MsColors.grey,
                    borderRadius:BorderRadius.circular(10)),
                  child:Text(time.isNotEmpty?time:'Period\n${t['period'] ?? ''}',
                    textAlign:TextAlign.center,maxLines:2,
                    style:const TextStyle(fontWeight:FontWeight.w900,
                      fontSize:11.5,height:1.2))),
                const SizedBox(width:12),
                Expanded(child:Column(
                  crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text('${t['subject'] ?? ''}',maxLines:1,
                      overflow:TextOverflow.ellipsis,
                      style:const TextStyle(fontSize:14,
                        fontWeight:FontWeight.w900,letterSpacing:-0.2)),
                    if('${t['teacher'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height:1),
                      Text('${t['teacher']}',maxLines:1,
                        overflow:TextOverflow.ellipsis,
                        style:const TextStyle(color:MsColors.muted,
                          fontSize:11.5,fontWeight:FontWeight.w600)),
                    ],
                  ])),
                Container(width:36,height:36,alignment:Alignment.center,
                  decoration:BoxDecoration(color:tints[i%3],
                    shape:BoxShape.circle),
                  child:Icon(icons[i%3],size:18,color:MsColors.black)),
              ])),
          ]);
        }),
      ]));
  }

  Widget assignmentCard(){
    final assignments=posts.where(
      (e)=>'${(e as Map)['type'] ?? ''}'=='Assignment').toList();
    if(assignments.isEmpty) return const SizedBox.shrink();
    final a=Map<String,dynamic>.from(assignments.first as Map);
    return Padding(padding:const EdgeInsets.only(bottom:12),
      child:MsCard(padding:const EdgeInsets.all(13),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Container(width:40,height:40,alignment:Alignment.center,
              decoration:BoxDecoration(color:const Color(0xFFFFE0DE),
                borderRadius:BorderRadius.circular(13)),
              child:const Icon(ExpoIcons.description_outlined,
                color:MsColors.red,size:20)),
            const SizedBox(width:12),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
              children:[
                const Text('Assignment',style:TextStyle(fontSize:15,
                  fontWeight:FontWeight.w900,letterSpacing:-0.3)),
                const SizedBox(height:2),
                Text('${a['text'] ?? ''}',maxLines:2,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:MsColors.muted,fontSize:12,
                    height:1.35,fontWeight:FontWeight.w600)),
              ])),
            const Icon(ExpoIcons.more_vert,color:MsColors.red,size:18),
          ]),
          const SizedBox(height:11),
          Material(color:MsColors.black,borderRadius:BorderRadius.circular(13),
            clipBehavior:Clip.antiAlias,
            child:InkWell(onTap:load,
              child:const SizedBox(height:44,
                child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                  Text('View Assignment',style:TextStyle(color:Colors.white,
                    fontSize:13.5,fontWeight:FontWeight.w900)),
                  SizedBox(width:8),
                  Icon(ExpoIcons.arrow_forward,color:Colors.white,size:15),
                ])))),
        ])));
  }

  @override Widget build(BuildContext c){
    if (loading||error!=null) return Scaffold(body:SafeArea(
      child:Center(child:LoadState(loading:loading,error:error,onRetry:load))));
    final me=ApiClient.instance.user ?? {};
    return Stack(children:[
      RefreshIndicator(onRefresh:()=>load(silent:true),color:MsColors.black,
      child:ListView(padding:const EdgeInsets.fromLTRB(12,6,12,96),children:[
        if(widget.scope=='school') ...[
          schoolHeader(me),const SizedBox(height:12),scopedComposer(me),
          const SizedBox(height:12)],
        if(widget.scope=='class') ...[
          classHeader(me),const SizedBox(height:12)],
        if (widget.scope=='home') ...[
          storiesRow(me),const SizedBox(height:12)],
        if (widget.scope=='class' && timetable.isNotEmpty) ...[
          timetableCard(),const SizedBox(height:12)],
        if(widget.scope=='class') ...[
          assignmentCard(),
          scopedComposer(me),
          const SizedBox(height:14),
          Row(children:[
            const Expanded(child:Text('Class Posts',
              style:TextStyle(fontSize:17,fontWeight:FontWeight.w900,
                letterSpacing:-0.4))),
            InkWell(onTap:load,borderRadius:BorderRadius.circular(8),
              child:const Padding(padding:EdgeInsets.symmetric(
                  horizontal:4,vertical:4),
                child:Row(mainAxisSize:MainAxisSize.min,children:[
                  Text('See All',style:TextStyle(fontSize:12,
                    fontWeight:FontWeight.w800)),
                  SizedBox(width:2),
                  Icon(ExpoIcons.chevron_right,size:14),
                ]))),
          ]),
          const SizedBox(height:12),
        ],
        if (posts.isEmpty) ...[
          MsCard(padding:const EdgeInsets.symmetric(
              horizontal:14,vertical:16),
            child:Column(children:[
              const Icon(ExpoIcons.auto_stories_outlined,size:26,
                color:MsColors.muted),
              const SizedBox(height:8),
              const Text('No posts here yet. Create the first post.',
                textAlign:TextAlign.center,
                style:TextStyle(color:MsColors.muted,fontSize:13,
                  fontWeight:FontWeight.w600)),
              const SizedBox(height:6),
              TextButton(onPressed:load,child:const Text('Try again')),
            ])),
          const SizedBox(height:12),
        ],
        for (var i=0;i<posts.length;i++) ...[
          PostCard(key:ValueKey('post-${(posts[i] as Map)['id']}'),
            post:Map<String,dynamic>.from(posts[i] as Map),
            onChanged:()=>load(silent:true),scope:widget.scope),
          const SizedBox(height:12),
          if (widget.scope=='home' && i==0) ...[
            const SponsoredCard(),const SizedBox(height:12)],
        ],
        if (widget.scope=='home' && posts.isEmpty) const SponsoredCard(),
      ])),
      // Correction 8 Home bubble: round Create Post button floating
      // bottom-right, above the bottom navigation (circled by
      // Zenas), opens Create Post. Home only; School/Class keep
      // their scoped composer, Story stays media-only above.
      if(widget.scope=='home') Positioned(right:16,bottom:18,
        child:Semantics(button:true,label:'Create post',
          child:Material(color:MsColors.black,shape:const CircleBorder(),
            elevation:6,shadowColor:const Color(0x55000000),
            child:InkWell(customBorder:const CircleBorder(),
              onTap:()=>openCreate(),
              child:const SizedBox(width:58,height:58,
                child:Icon(ExpoIcons.add,size:30,color:MsColors.yellow)))))),
    ]);
  }
}

/// Approved Advertisement Sponsored card (ui-approved/home):
/// Advertisement pill + Sponsored, Back-to-School Essentials,
/// black Learn More pill, yellow school-supplies artwork.
/// The Smart Link opens only from that Learn More tap - never a
/// popup, never auto-opened.
class SponsoredCard extends StatefulWidget {
  const SponsoredCard({super.key});
  @override State<SponsoredCard> createState()=>_SponsoredCardState();
}
class _SponsoredCardState extends State<SponsoredCard> {
  // Adsterra Smart Link, opened only from Learn More inside this card.
  String smartLink='https://full-measure.org/4/4162804160d7424f0df76e48c546cc29';
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    try{ final r=await ApiClient.instance.getJson('/api/ad/like');
      if(mounted) setState((){
        final backendLink='${(r as Map)['smartLink'] ?? r['smart_link'] ?? ''}';
        if(backendLink.startsWith('https://')) smartLink=backendLink;
      }); }catch(_){}
  }
  Future<void> openSmartLink() async {
    // Smart Link only from this card tap, never popup/auto.
    final uri=Uri.tryParse(smartLink);
    if(uri!=null && uri.scheme=='https'){
      await launchUrl(uri,mode:LaunchMode.externalApplication);
    } else if(mounted) {
      snack(context,'Advertisement link is opening soon.');
    }
  }
  @override Widget build(BuildContext c){
    final dark=Theme.of(c).brightness==Brightness.dark;
    return MsCard(padding:const EdgeInsets.fromLTRB(14,11,14,12),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
            decoration:BoxDecoration(
              color:dark?const Color(0xFF1E1E1E):MsColors.grey,
              borderRadius:BorderRadius.circular(7)),
            child:const Text('Advertisement',style:TextStyle(fontSize:10.5,
              fontWeight:FontWeight.w800))),
          const SizedBox(width:8),
          const Text('Sponsored',style:TextStyle(color:MsColors.muted,
            fontSize:11.5,fontWeight:FontWeight.w600)),
          const Spacer(),
          const Icon(ExpoIcons.more_horiz,color:MsColors.muted,size:18),
        ]),
        const SizedBox(height:10),
        Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
            children:[
              const Text('Back-to-School\nEssentials',
                style:TextStyle(fontSize:18.5,height:1.08,
                  fontWeight:FontWeight.w900,letterSpacing:-0.5)),
              const SizedBox(height:5),
              const Text('Notebooks, pens, bags\n& more from \u20A6500.',
                style:TextStyle(color:MsColors.muted,fontSize:12,height:1.35,
                  fontWeight:FontWeight.w600)),
              const SizedBox(height:11),
              Material(color:MsColors.black,
                borderRadius:BorderRadius.circular(999),
                clipBehavior:Clip.antiAlias,
                child:InkWell(onTap:openSmartLink,
                  child:const Padding(padding:EdgeInsets.symmetric(
                      horizontal:14,vertical:8),
                    child:Row(mainAxisSize:MainAxisSize.min,children:[
                      Text('Learn More',style:TextStyle(color:Colors.white,
                        fontSize:12.5,fontWeight:FontWeight.w900)),
                      SizedBox(width:6),
                      Icon(ExpoIcons.arrow_forward,size:14,color:Colors.white),
                    ])))),
            ])),
          const SizedBox(width:12),
          // Yellow blob artwork with school supplies, as approved.
          SizedBox(width:118,height:100,child:Stack(children:[
            Positioned.fill(child:Container(decoration:const BoxDecoration(
              color:MsColors.yellow,
              borderRadius:BorderRadius.only(
                topLeft:Radius.circular(64),topRight:Radius.circular(28),
                bottomLeft:Radius.circular(28),
                bottomRight:Radius.circular(64))))),
            Positioned(right:10,top:8,child:Container(width:28,height:28,
              decoration:const BoxDecoration(color:Color(0xFFFFD968),
                shape:BoxShape.circle))),
            const Positioned(right:10,top:12,child:Text('SCHOOL\nSUPPLIES',
              textAlign:TextAlign.right,
              style:TextStyle(fontSize:7.5,height:1.15,
                fontWeight:FontWeight.w900,color:MsColors.black))),
            const Positioned(left:16,bottom:20,
              child:Icon(ExpoIcons.edit_outlined,size:28,color:MsColors.black)),
            const Positioned(right:22,bottom:26,
              child:Icon(ExpoIcons.backpack_outlined,size:52,
                color:MsColors.black)),
            const Positioned(left:30,bottom:10,
              child:Icon(ExpoIcons.menu_book_outlined,size:26,
                color:MsColors.black)),
          ])),
        ]),
      ]));
  }
}
