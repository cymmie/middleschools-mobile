import 'dart:io';
import '../../host/expo_icons.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../host/api_client.dart';
import '../../host/lite_media.dart';
import '../../host/offline.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../notifications/notifications_screen.dart';

/// Create post / poll only (Correction 8: Create Story is its
/// own media-only screen). Real media upload to R2 via
/// backend. Polls are stored as Poll posts; votes are comments
/// POLL_VOTE:<index> counted on the post card, using real backend.

/// Exact scoped composer types: (server type, label, text prefix).
/// School: Announcement, News updates, Event, Activity.
/// Class: Announcement, Assignment, Lesson update, Study material.
/// Shared by the feed composer chips and this screen so the two
/// can never drift apart.
const schoolComposerTypes=<(String,String,String)>[
  ('Announcement','Announcement','Announcement: '),
  ('School News','News updates','School news: '),
  ('Event','Event','Upcoming event: '),
  ('Activity','Activity','School activity: '),
];
const classComposerTypes=<(String,String,String)>[
  ('Class Announcement','Announcement','Class announcement: '),
  ('Assignment','Assignment','Assignment: '),
  ('Lesson Update','Lesson update','Lesson update: '),
  ('Study Material','Study material','Study material: '),
];
List<(String,String,String)> composerTypesFor(String scope)=>
  scope=='school' ? schoolComposerTypes
  : scope=='class' ? classComposerTypes : const [];
const _knownPrefixes=['Announcement: ','School news: ',
  'Upcoming event: ','School activity: ','Class announcement: ',
  'Assignment: ','Lesson update: ','Study material: ',
  'Big news! ','Quick question: '];
/// Put [prefix] at the start of [text], replacing any earlier
/// composer prefix so switching type never stacks prefixes.
String applyPostTypePrefix(String text,String prefix){
  var body=text;
  for(final known in _knownPrefixes){
    if(body.startsWith(known)){ body=body.substring(known.length); break; }
  }
  return '$prefix$body';
}

class CreatePostScreen extends StatefulWidget {
  final String initialMode; final String initialScope;
  final String? initialType; final String initialText;
  const CreatePostScreen({super.key,this.initialMode='post',
    this.initialScope='home',this.initialType,this.initialText=''});
  @override State<CreatePostScreen> createState()=>_CreatePostScreenState();
}
class _CreatePostScreenState extends State<CreatePostScreen> {
  final ctl=TextEditingController(); late String scope; bool busy=false; String postType='School Life';
  late String mode; XFile? media; String? mediaMime;
  List<dynamic> friends=[]; String mentionQuery=''; bool showMentions=false;
  final options=[TextEditingController(),TextEditingController()];
  @override void initState(){super.initState();mode=widget.initialMode;scope=widget.initialScope;ctl.text=widget.initialText;postType=widget.initialType ?? defaultType(scope);loadFriends();ctl.addListener(onTextChanged);}
  Future<void> loadFriends() async {
    try{ final r=await ApiClient.instance.getJson('/api/friends') as Map;
      if(mounted) setState(()=>friends=(r['friends'] as List?)??[]);
    }catch(_){}
  }
  void onTextChanged(){
    final text=ctl.text; final cursor=ctl.selection.baseOffset;
    final upTo=cursor>=0&&cursor<=text.length?text.substring(0,cursor):text;
    final m=RegExp(r'@([A-Za-z0-9_.]*)$').firstMatch(upTo);
    if(mounted) setState((){
      showMentions=m!=null; mentionQuery=m?.group(1)?.toLowerCase()??'';
    });
  }
  String tagOf(Map<String,dynamic> u)=>'@${'${u['name'] ?? 'Student'}'.trim().replaceAll(RegExp(r'\s+'),'.')}';
  void insertMention(Map<String,dynamic> u){
    final text=ctl.text; final cursor=ctl.selection.baseOffset;
    final at=text.lastIndexOf('@',cursor>0?cursor-1:text.length-1);
    final mention='@[${u['name']}](${u['id']}) ';
    final next=at>=0
      ? text.replaceRange(at,cursor>at?cursor:at,mention)
      : '$text${text.isEmpty||text.endsWith(' ')?'':' '}$mention';
    ctl.value=TextEditingValue(text:next,
      selection:TextSelection.collapsed(offset:(at>=0?at:next.length-mention.length)+mention.length));
    setState(()=>showMentions=false);
  }
  Future<void> tagFriend() async {
    if(friends.isEmpty) await loadFriends();
    if(!mounted) return;
    final picked=await showModalBottomSheet<Map<String,dynamic>>(
      context:context,showDragHandle:true,backgroundColor:Colors.transparent,
      builder:(c)=>SafeArea(child:Container(
        margin:const EdgeInsets.fromLTRB(14,0,14,14),
        decoration:msCardDecoration(c,radius:26),
        child:ListView(shrinkWrap:true,padding:const EdgeInsets.all(14),children:[
          const Text('Tag a friend',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
          const SizedBox(height:6),
          const Text('Tagged friends get a notification, like in the web app.',
            style:TextStyle(color:MsColors.muted)),
          const SizedBox(height:12),
          if(friends.isEmpty) const Padding(padding:EdgeInsets.all(16),
            child:Text('No friends yet. Add friends first, then tag them here.')),
          for(final raw in friends) Builder(builder:(_){
            final u=Map<String,dynamic>.from(raw as Map);
            return ListTile(
              leading:MsAvatar(name:'${u['name'] ?? 'Student'}',
                imageUrl:ApiClient.instance.userMedia(u,'avatar'),radius:22),
              title:Text('${u['name'] ?? 'Student'}',
                style:const TextStyle(fontWeight:FontWeight.w800)),
              subtitle:Text('${tagOf(u)} - ${u['school'] ?? ''}'),
              onTap:()=>Navigator.pop(c,u));
          }),
        ]))));
    if(picked!=null) insertMention(picked);
  }
  static String defaultType(String sc)=>sc=='school'?'Discussion':sc=='class'?'Class Discussion':'School Life';
  static const typeOptions=<String,List<(String,String,String)>>{
    'home':[('School Life','School life',''),('Study Group','Study group','Study group session - who is joining? '),('Achievement','Big news','Big news! '),('Question','Quick question','Quick question: ')],
    'school':schoolComposerTypes,
    'class':classComposerTypes,
  };
  void pickScopedType((String,String,String) t){
    setState((){ mode='post'; postType=t.$1;
      ctl.text=applyPostTypePrefix(ctl.text,t.$3);
      ctl.selection=TextSelection.collapsed(offset:ctl.text.length); });
  }
  Future<void> pickMedia() async {
    final choice=await showModalBottomSheet<String>(context:context,
      showDragHandle:true,backgroundColor:Colors.transparent,
      builder:(sheet)=>SafeArea(child:Container(
        margin:const EdgeInsets.fromLTRB(14,0,14,14),
        padding:const EdgeInsets.fromLTRB(14,4,14,14),
        decoration:msCardDecoration(sheet,radius:26),
        child:Column(mainAxisSize:MainAxisSize.min,
          crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('Add photo or video',
            style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
          const SizedBox(height:16),
          Row(children:[
            for(final o in [
              (ExpoIcons.photo_outlined,'Photo','photo',const Color(0xFFDFF5E6),MsColors.green),
              (ExpoIcons.videocam_outlined,'Video','video',const Color(0xFFFFE3E3),MsColors.red),
            ]) Expanded(child:InkWell(
              onTap:()=>Navigator.pop(sheet,o.$3),
              borderRadius:BorderRadius.circular(18),
              child:Padding(padding:const EdgeInsets.symmetric(vertical:6),
                child:Column(children:[
                  Container(width:48,height:48,
                    decoration:BoxDecoration(color:o.$4,borderRadius:BorderRadius.circular(18)),
                    child:Icon(o.$1,size:24,color:o.$5)),
                  const SizedBox(height:8),
                  Text(o.$2,style:const TextStyle(fontWeight:FontWeight.w800)),
                ])))),
          ]),
        ]))));
    if(choice!=null) await pick(choice=='video');
  }
  Future<void> pick(bool video) async {
    final picker=ImagePicker();
    final f=video?await picker.pickVideo(source:ImageSource.gallery)
      :await picker.pickImage(source:ImageSource.gallery,imageQuality:AppSettings.instance.dataSaver?55:72,maxWidth:AppSettings.instance.dataSaver?960:1280,maxHeight:AppSettings.instance.dataSaver?960:1280);
    if(f!=null) setState((){ media=f;
      mediaMime=f.mimeType ?? (video?'video/mp4':'image/jpeg'); });
  }
  Future<void> post() async {
    if(busy) return;
    final text=ctl.text.trim();
    if(mode=='poll'){
      final opts=options.map((c)=>c.text.trim()).where((e)=>e.isNotEmpty).toList();
      if(text.isEmpty||opts.length<2){ snack(context,'Add poll question and at least 2 options.'); return; }
    } else if(text.isEmpty && media==null){ snack(context,'Write something or add photo/video.'); return; }
    setState(()=>busy=true);
    try{
      String? imageKey; String? posterKey;
      if(media!=null){
        final up=await uploadLiteMedia(media!.path,
          'post',mediaMime??'image/jpeg');
        imageKey=up.key; posterKey=up.posterKey;
      }
      var bodyText=text;
      if(mode=='poll'){
        final opts=options.map((c)=>c.text.trim()).where((e)=>e.isNotEmpty).toList();
        bodyText='POLL: $text\n${[for(var i=0;i<opts.length;i++)'${i+1}. ${opts[i]}'].join('\n')}';
      }
      final body={'text':bodyText,'scope':scope,
        'type':mode=='poll'?'Poll':postType,
        if(imageKey!=null)'imageKey':imageKey,
        if(posterKey!=null)'posterKey':posterKey};
      try{ await ApiClient.instance.postJson('/api/posts',body); }
      catch(e){ if(imageKey==null){ await Outbox.enqueue('/api/posts',body);
          if(mounted) snack(context,'Offline. Post queued.'); }
        else rethrow; }
      if(mounted){ snack(context,mode=='poll'?'Poll posted':'Posted');
        Navigator.pop(context,true); }
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>busy=false);
  }
  Widget actionCard(IconData icon,Color tint,String title,String sub,VoidCallback onTap,
      {bool selected=false,Widget? trailing})=>
    InkWell(onTap:onTap,borderRadius:BorderRadius.circular(16),
      child:Container(padding:const EdgeInsets.all(11),
        decoration:selected
          ? BoxDecoration(color:const Color(0xFFFFF3D6),
              borderRadius:BorderRadius.circular(16),
              border:Border.all(color:MsColors.black,width:1.6),
              boxShadow:const[BoxShadow(color:Color(0x14000000),blurRadius:16,offset:Offset(0,7))])
          : msCardDecoration(context,radius:16),
        child:Row(children:[
          Container(width:42,height:42,
            decoration:BoxDecoration(color:tint.withValues(alpha:0.18),
              borderRadius:BorderRadius.circular(12)),
            child:Icon(icon,size:23,color:tint==MsColors.yellow?const Color(0xFFB8860B):tint)),
          const SizedBox(width:9),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,
              child:Text(title,maxLines:1,softWrap:false,
                style:TextStyle(fontSize:15,letterSpacing:-0.3,
                  fontWeight:FontWeight.w900,
                  color:selected?MsColors.black:null))),
            FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,
              child:Text(sub,maxLines:1,softWrap:false,
              style:const TextStyle(color:MsColors.muted,fontSize:11.5))),
          ])),
          trailing ?? const Icon(ExpoIcons.chevron_right_rounded,color:MsColors.muted,size:20),
        ])));
  @override Widget build(BuildContext c){
    final me=ApiClient.instance.user??{};
    final tags=[('General',MsColors.black),('Announcement',MsColors.black),
      ('Homework',MsColors.yellow),('Event',MsColors.red),('Reminder',MsColors.green)];
    return Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:0),
    body:SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(14,8,14,12),children:[
      MsSectionHeader(action:Row(mainAxisSize:MainAxisSize.min,children:[
        MsBellButton(onTap:()=>Navigator.push(c,MaterialPageRoute(
          builder:(_)=>const NotificationsScreen()))),
        const SizedBox(width:8),
        MsIconButton(icon:ExpoIcons.menu_rounded,onTap:()=>Navigator.maybePop(c)),
      ])),
      // Zenas rectification: header line faint exactly like approved.
      const Divider(height:16,thickness:0.7,color:Color(0xFFF0EEE7)),
      Row(children:[
        Expanded(child:Text(mode=='poll'?'Create Poll':'Create Post',
          style:TextStyle(fontSize:30,fontWeight:FontWeight.w900,letterSpacing:-0.8,height:1.05))),
        InkWell(onTap:()=>Navigator.maybePop(c),customBorder:const CircleBorder(),
          child:Container(width:38,height:38,
            decoration:const BoxDecoration(color:MsColors.grey,shape:BoxShape.circle),
            child:const Icon(ExpoIcons.close,size:22))),
      ]),
      const SizedBox(height:6),
      Row(children:[for(final col in [MsColors.yellow,MsColors.red,MsColors.green,MsColors.black])
        Container(width:36,height:3.5,margin:const EdgeInsets.only(right:5),
          decoration:BoxDecoration(color:col,borderRadius:BorderRadius.circular(2)))]),
      const SizedBox(height:12),
      Row(children:[
        MsAvatar(name:ApiClient.instance.myName,
          imageUrl:ApiClient.instance.userMedia(me,'avatar'),radius:26),
        const SizedBox(width:11),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(ApiClient.instance.myName,maxLines:1,softWrap:false,overflow:TextOverflow.ellipsis,
            style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900,height:1.1)),
          const SizedBox(height:4),
          Wrap(spacing:7,runSpacing:3,crossAxisAlignment:WrapCrossAlignment.center,children:[
            Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:3),
              decoration:msCardDecoration(c,radius:999,
                color:const Color(0xFFF6F3EC)),
              child:DropdownButton<String>(value:scope,isDense:true,underline:const SizedBox(),
                style:const TextStyle(color:MsColors.black,fontSize:13,fontWeight:FontWeight.w800,fontFamily:'Nunito'),
                items:const [
                  DropdownMenuItem(value:'home',child:Text('Students only')),
                  DropdownMenuItem(value:'school',child:Text('My school')),
                  DropdownMenuItem(value:'class',child:Text('My class')),
                ],
                onChanged:(v)=>setState((){scope=v??'home';postType=defaultType(scope);mode='post';}))),
            Text([me['school'],me['class_level'] ?? me['classLevel']].where((e)=>e!=null&&'$e'.isNotEmpty).join(' \u2022 '),
              style:const TextStyle(color:MsColors.muted,fontSize:12),overflow:TextOverflow.ellipsis,maxLines:1,softWrap:false),
          ]),
        ])),
      ]),
      const SizedBox(height:12),
      MsCard(padding:const EdgeInsets.all(14),radius:18,
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          TextField(controller:ctl,minLines:media==null?4:2,maxLines:mode=='poll'?3:5,
            style:const TextStyle(fontSize:21,height:1.22),
            decoration:InputDecoration(
              hintText:mode=='poll'?'Ask a poll question':'Share something with students...',
              hintStyle:const TextStyle(color:Color(0xFF8A8A8A),fontSize:21,
                fontWeight:FontWeight.w600,height:1.22),
              filled:false,border:InputBorder.none,
              enabledBorder:InputBorder.none,focusedBorder:InputBorder.none,
              contentPadding:EdgeInsets.zero)),
          if(media!=null) Padding(padding:const EdgeInsets.only(top:10),
            child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Stack(children:[
                ClipRRect(borderRadius:BorderRadius.circular(16),
                  child:mediaMime?.startsWith('video')==true
                    ? Container(width:78,height:78,color:MsColors.black,
                        child:const Icon(ExpoIcons.play_circle_fill_rounded,
                          color:Colors.white,size:34))
                    : Image.file(File(media!.path),width:78,height:78,
                        fit:BoxFit.cover,
                        errorBuilder:(_,__,___)=>Container(width:78,height:78,
                          color:MsColors.grey,
                          child:const Icon(ExpoIcons.image_outlined,size:32)))),
                Positioned(right:6,top:6,child:InkWell(
                  onTap:()=>setState(()=>media=null),
                  customBorder:const CircleBorder(),
                  child:Container(width:22,height:22,
                    decoration:const BoxDecoration(color:MsColors.black,shape:BoxShape.circle),
                    child:const Icon(ExpoIcons.close,color:Colors.white,size:14)))),
              ]),
              const SizedBox(width:9),
              InkWell(onTap:pickMedia,borderRadius:BorderRadius.circular(14),
                child:Container(width:78,height:78,
                  decoration:BoxDecoration(color:const Color(0xFFF6F3EC),
                    borderRadius:BorderRadius.circular(14),
                    border:Border.all(color:MsColors.line,width:1.4)),
                  child:const Column(mainAxisAlignment:MainAxisAlignment.center,children:[
                    Icon(ExpoIcons.add_rounded,size:24,color:MsColors.muted),
                    SizedBox(height:3),
                    Text('Add more',style:TextStyle(color:MsColors.muted,fontSize:12,
                      fontWeight:FontWeight.w700)),
                  ]))),
              const SizedBox(width:9),
              Expanded(child:Padding(padding:const EdgeInsets.only(top:4),
                child:Text(media!.name,overflow:TextOverflow.ellipsis,maxLines:3,
                  style:const TextStyle(color:MsColors.muted,fontSize:11.5)))),
            ])),
        ])),
      if(showMentions) Container(
        margin:const EdgeInsets.only(top:8),
        decoration:msCardDecoration(c,radius:15),
        child:Column(children:[
          for(final raw in friends.where((e){
            final u=e as Map;
            return mentionQuery.isEmpty ||
              '${u['name']}'.toLowerCase().contains(mentionQuery) ||
              tagOf(Map<String,dynamic>.from(u)).toLowerCase().contains(mentionQuery);
          }).take(6)) Builder(builder:(_){
            final u=Map<String,dynamic>.from(raw as Map);
            return ListTile(dense:true,
              leading:MsAvatar(name:'${u['name'] ?? 'Student'}',
                imageUrl:ApiClient.instance.userMedia(u,'avatar'),radius:16),
              title:Text('${u['name'] ?? 'Student'}',
                style:const TextStyle(fontWeight:FontWeight.w800)),
              subtitle:Text(tagOf(u)),
              onTap:()=>insertMention(u));
          }),
        ])),
      if(mode=='poll') ...[
        const SizedBox(height:9),
        for(var i=0;i<options.length;i++) ...[
          TextField(controller:options[i],decoration:InputDecoration(labelText:'Option ${i+1}')),
          const SizedBox(height:8)],
        if(options.length<4) OutlinedButton.icon(
          onPressed:()=>setState(()=>options.add(TextEditingController())),
          icon:const Icon(ExpoIcons.add),label:const Text('Add option')),
      ],
      const SizedBox(height:10),
      InkWell(onTap:pickMedia,borderRadius:BorderRadius.circular(16),
        child:Container(padding:const EdgeInsets.all(11),
          decoration:msCardDecoration(c,radius:16,color:const Color(0xFFF1F8F1)),
          child:Row(children:[
            Container(width:42,height:42,
              decoration:BoxDecoration(color:MsColors.green.withValues(alpha:0.18),
                borderRadius:BorderRadius.circular(12)),
              child:const Icon(ExpoIcons.image_outlined,size:23,color:MsColors.green)),
            const SizedBox(width:9),
            const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('Photo',style:TextStyle(fontSize:15,fontWeight:FontWeight.w900,color:MsColors.black)),
              Text('Select pictures and videos',maxLines:1,softWrap:false,overflow:TextOverflow.ellipsis,style:TextStyle(color:MsColors.muted,fontSize:11.5)),
            ])),
            Text(media==null?'Add':'1 selected',
              style:const TextStyle(color:MsColors.muted,fontSize:12.5,fontWeight:FontWeight.w800)),
            const Icon(ExpoIcons.chevron_right_rounded,color:MsColors.muted,size:20),
          ]))),
      const SizedBox(height:9),
      Row(children:[
        Expanded(child:actionCard(ExpoIcons.people_outline,MsColors.green,
          'Study Group','Create or link a group',(){
            setState((){mode='post';postType='Study Group';
              if(ctl.text.trim().isEmpty) ctl.text='Study group session - who is joining? ';});
          },selected:postType=='Study Group')),
        const SizedBox(width:9),
        Expanded(child:actionCard(ExpoIcons.emoji_events_outlined,MsColors.yellow,
          'Achievement','Celebrate progress',(){
            setState((){mode='post';postType='Achievement';
              if(ctl.text.trim().isEmpty) ctl.text='Big news! ';});
          },selected:postType=='Achievement')),
      ]),
      const SizedBox(height:9),
      Row(children:[
        Expanded(child:actionCard(ExpoIcons.help_outline,MsColors.yellow,
          'Ask','Ask a question to class',(){
            setState((){mode='post';postType='Question';
              if(ctl.text.trim().isEmpty) ctl.text='Quick question: ';});
          },selected:postType=='Question',
          trailing:Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:4),
            decoration:BoxDecoration(color:MsColors.grey,
              borderRadius:BorderRadius.circular(999)),
            child:const Text('Q&A',style:TextStyle(fontSize:12,
              fontWeight:FontWeight.w900,color:MsColors.black))))),
        const SizedBox(width:9),
        Expanded(child:actionCard(ExpoIcons.person_add_outlined,MsColors.red,
          'Tag Friend','Tag with @ mention',tagFriend)),
      ]),
      if(scope=='school' || scope=='class') ...[
        const SizedBox(height:11),
        SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
          for(final t in composerTypesFor(scope)) Padding(
            padding:const EdgeInsets.only(right:6),
            child:ChoiceChip(
              visualDensity:VisualDensity.compact,
              materialTapTargetSize:MaterialTapTargetSize.shrinkWrap,
              labelPadding:const EdgeInsets.symmetric(horizontal:2),
              padding:const EdgeInsets.symmetric(horizontal:7,vertical:5),
              label:Text(t.$2,style:TextStyle(fontSize:12.5,
                fontWeight:FontWeight.w800,
                color:postType==t.$1?Colors.white:MsColors.black)),
              selected:postType==t.$1,showCheckmark:false,
              selectedColor:MsColors.black,
              backgroundColor:MsColors.yellow.withValues(alpha:0.16),
              side:const BorderSide(color:MsColors.line),
              shape:RoundedRectangleBorder(
                borderRadius:BorderRadius.circular(11)),
              onSelected:(_)=>pickScopedType(t))),
        ])),
      ],
      const SizedBox(height:11),
      if(scope=='home') SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
        for(final t in tags) Padding(padding:const EdgeInsets.only(right:6),
          child:ChoiceChip(
            visualDensity:VisualDensity.compact,
            materialTapTargetSize:MaterialTapTargetSize.shrinkWrap,
            labelPadding:const EdgeInsets.symmetric(horizontal:2),
            padding:const EdgeInsets.symmetric(horizontal:7,vertical:5),
            avatar:Icon(ExpoIcons.circle,size:9,color:t.$2),
            label:Text(t.$1,style:TextStyle(fontSize:12.5,fontWeight:FontWeight.w800,
              color:(postType==t.$1||(t.$1=='General'&&postType=='School Life'))?Colors.white:MsColors.black)),
            selected:postType==t.$1||(t.$1=='General'&&postType=='School Life'),showCheckmark:false,
            selectedColor:MsColors.black,backgroundColor:t.$2.withValues(alpha:0.16),
            side:const BorderSide(color:MsColors.line),
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(11)),
            onSelected:(_)=>setState((){
              postType=t.$1=='General'?'School Life':t.$1;
              mode='post';
            }))),
      ])),
      const SizedBox(height:10),
      Row(children:[const Icon(ExpoIcons.people_outline,size:17),const SizedBox(width:6),
        Text(scope=='home'?'Visible to students in MiddleSchools'
          :scope=='school'?'Visible to students in your school'
          :'Visible to students in your class',
          style:const TextStyle(fontSize:12.5),overflow:TextOverflow.ellipsis,maxLines:1,softWrap:false)]),
      const SizedBox(height:10),
      Container(decoration:BoxDecoration(borderRadius:BorderRadius.circular(15),
          boxShadow:const[BoxShadow(color:Color(0x33000000),blurRadius:20,offset:Offset(0,10))]),
        child:SizedBox(width:double.infinity,child:FilledButton(
          style:FilledButton.styleFrom(backgroundColor:MsColors.black,
            foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:14),
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(15))),
          onPressed:busy?null:post,
          child:Text(busy?'Posting...':'Post',
            style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900))))),
      const SizedBox(height:8),
      const Center(child:Text('Be kind, clear and school-appropriate.',
        style:TextStyle(color:MsColors.muted,fontSize:12))),
    ])));
  }
}
