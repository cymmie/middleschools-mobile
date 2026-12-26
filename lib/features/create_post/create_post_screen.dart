import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../host/api_client.dart';
import '../../host/offline.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';

/// Create post / story / poll with real media upload to R2 via
/// backend. Polls are stored as Poll posts; votes are comments
/// POLL_VOTE:<index> counted on the post card, using real backend.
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
      context:context,builder:(c)=>SafeArea(child:ListView(
        shrinkWrap:true,padding:const EdgeInsets.all(16),children:[
          const Text('Tag a friend',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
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
                imageUrl:'${u['avatar'] ?? ''}',radius:22),
              title:Text('${u['name'] ?? 'Student'}',
                style:const TextStyle(fontWeight:FontWeight.w800)),
              subtitle:Text('${tagOf(u)} - ${u['school'] ?? ''}'),
              onTap:()=>Navigator.pop(c,u));
          }),
        ])));
    if(picked!=null) insertMention(picked);
  }
  static String defaultType(String sc)=>sc=='school'?'Discussion':sc=='class'?'Class Discussion':'School Life';
  static const typeOptions=<String,List<(String,String,String)>>{
    'home':[('School Life','School life',''),('Study Group','Study group','Study group session - who is joining? '),('Achievement','Big news','Big news! '),('Question','Quick question','Quick question: ')],
    'school':[('Announcement','Announcement','Announcement: '),('Achievement','Big news','Big news! '),('School News','School news','School news: '),('Event','Upcoming event','Upcoming event: '),('Activity','School activity','School activity: ')],
    'class':[('Class Announcement','Announcement','Class announcement: '),('Assignment','Assignment','Assignment: '),('Lesson Update','Lesson update','Lesson update: '),('Study Material','Study material','Study material: '),('Question','Quick question','Quick question: ')],
  };
  Future<void> pick(bool video) async {
    final picker=ImagePicker();
    final f=video?await picker.pickVideo(source:ImageSource.gallery)
      :await picker.pickImage(source:ImageSource.gallery,imageQuality:85);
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
      String? imageKey;
      if(media!=null){
        final up=await ApiClient.instance.uploadMedia(media!.path,
          mode=='story'?'story':'post',mediaMime??'image/jpeg');
        imageKey='${up['key']}';
      }
      var bodyText=text;
      if(mode=='poll'){
        final opts=options.map((c)=>c.text.trim()).where((e)=>e.isNotEmpty).toList();
        bodyText='POLL: $text\n${[for(var i=0;i<opts.length;i++)'${i+1}. ${opts[i]}'].join('\n')}';
      }
      final body={'text':bodyText,'scope':scope,
        'type':mode=='story'?'Story':mode=='poll'?'Poll':postType,
        if(imageKey!=null)'imageKey':imageKey};
      try{ await ApiClient.instance.postJson('/api/posts',body); }
      catch(e){ if(imageKey==null){ await Outbox.enqueue('/api/posts',body);
          if(mounted) snack(context,'Offline. Post queued.'); }
        else rethrow; }
      if(mounted){ snack(context,mode=='story'?'Story posted':mode=='poll'?'Poll posted':'Posted');
        Navigator.pop(context,true); }
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>busy=false);
  }
  Widget actionCard(IconData icon,Color tint,String title,String sub,VoidCallback onTap)=>
    InkWell(onTap:onTap,borderRadius:BorderRadius.circular(18),
      child:Container(padding:const EdgeInsets.all(14),
        decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(18),
          border:Border.all(color:MsColors.line)),
        child:Row(children:[
          Container(width:52,height:52,
            decoration:BoxDecoration(color:tint.withValues(alpha:0.18),
              borderRadius:BorderRadius.circular(14)),
            child:Icon(icon,size:28,color:MsColors.black)),
          const SizedBox(width:12),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(title,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
            Text(sub,style:const TextStyle(color:MsColors.muted,fontSize:13)),
          ])),
          const Icon(Icons.chevron_right,color:MsColors.muted),
        ])));
  @override Widget build(BuildContext c){
    final me=ApiClient.instance.user??{};
    final tags=[('General',MsColors.black),('Announcement',MsColors.black),
      ('Homework',MsColors.yellow),('Event',MsColors.red),('Reminder',MsColors.green)];
    return Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:0),
    body:SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,20),children:[
      MsSectionHeader(action:Row(mainAxisSize:MainAxisSize.min,children:[
        IconButton(icon:const Icon(Icons.notifications_none,size:28),
          onPressed:()=>Navigator.pop(c)),
        IconButton(icon:const Icon(Icons.menu,size:28),onPressed:()=>Navigator.pop(c)),
      ])),
      const Divider(height:24),
      Row(children:[
        const Expanded(child:Text('Create Post',
          style:TextStyle(fontSize:36,fontWeight:FontWeight.w900))),
        InkWell(onTap:()=>Navigator.maybePop(c),customBorder:const CircleBorder(),
          child:Container(width:46,height:46,
            decoration:const BoxDecoration(color:MsColors.grey,shape:BoxShape.circle),
            child:const Icon(Icons.close,size:26))),
      ]),
      const SizedBox(height:8),
      Row(children:[for(final col in [MsColors.yellow,MsColors.red,MsColors.green,MsColors.black])
        Container(width:44,height:4,margin:const EdgeInsets.only(right:6),color:col)]),
      const SizedBox(height:20),
      Row(children:[
        MsAvatar(name:ApiClient.instance.myName,
          imageUrl:'${me['avatar'] ?? ''}',radius:31),
        const SizedBox(width:14),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(ApiClient.instance.myName,
            style:const TextStyle(fontSize:24,fontWeight:FontWeight.w900)),
          const SizedBox(height:6),
          Wrap(spacing:8,runSpacing:4,crossAxisAlignment:WrapCrossAlignment.center,children:[
            Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:5),
              decoration:BoxDecoration(color:MsColors.grey,borderRadius:BorderRadius.circular(18)),
              child:DropdownButton<String>(value:scope,isDense:true,underline:const SizedBox(),
                items:const [
                  DropdownMenuItem(value:'home',child:Text('Students only')),
                  DropdownMenuItem(value:'school',child:Text('My school')),
                  DropdownMenuItem(value:'class',child:Text('My class')),
                ],
                onChanged:(v)=>setState((){scope=v??'home';postType=defaultType(scope);mode='post';}))),
            Text('${me['school'] ?? ''} - ${me['class_level'] ?? me['classLevel'] ?? ''}',
              style:const TextStyle(color:MsColors.muted)),
          ]),
        ])),
      ]),
      const SizedBox(height:18),
      SegmentedButton<String>(segments:const [
        ButtonSegment(value:'post',label:Text('Post'),icon:Icon(Icons.post_add_outlined)),
        ButtonSegment(value:'story',label:Text('Story'),icon:Icon(Icons.auto_stories_outlined)),
        ButtonSegment(value:'poll',label:Text('Poll'),icon:Icon(Icons.poll_outlined)),
      ],selected:{mode},onSelectionChanged:(v)=>setState(()=>mode=v.first)),
      const SizedBox(height:16),
      Container(padding:const EdgeInsets.all(18),
        decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(20),
          border:Border.all(color:MsColors.line)),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          TextField(controller:ctl,maxLines:mode=='poll'?3:5,
            style:const TextStyle(fontSize:26,height:1.25),
            decoration:InputDecoration(
              hintText:mode=='poll'?'Ask a poll question':'Share something with students...',
              hintStyle:const TextStyle(color:MsColors.muted,fontSize:26),
              filled:false,border:InputBorder.none)),
          if(media!=null) Padding(padding:const EdgeInsets.only(top:12),
            child:Row(children:[
              Container(width:104,height:104,alignment:Alignment.center,
                decoration:BoxDecoration(color:MsColors.grey,borderRadius:BorderRadius.circular(16)),
                child:Icon(mediaMime?.startsWith('video')==true
                  ?Icons.play_circle_outline:Icons.image_outlined,size:40)),
              const SizedBox(width:10),
              Expanded(child:Text(media!.name,overflow:TextOverflow.ellipsis)),
              IconButton(icon:const Icon(Icons.close),
                onPressed:()=>setState(()=>media=null)),
            ])),
        ])),
      if(showMentions) Container(
        margin:const EdgeInsets.only(top:10),
        decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(16),
          border:Border.all(color:MsColors.line)),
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
                imageUrl:'${u['avatar'] ?? ''}',radius:18),
              title:Text('${u['name'] ?? 'Student'}',
                style:const TextStyle(fontWeight:FontWeight.w800)),
              subtitle:Text(tagOf(u)),
              onTap:()=>insertMention(u));
          }),
        ])),
      if(mode=='poll') ...[
        const SizedBox(height:12),
        for(var i=0;i<options.length;i++) ...[
          TextField(controller:options[i],decoration:InputDecoration(labelText:'Option ${i+1}')),
          const SizedBox(height:10)],
        if(options.length<4) OutlinedButton.icon(
          onPressed:()=>setState(()=>options.add(TextEditingController())),
          icon:const Icon(Icons.add),label:const Text('Add option')),
      ],
      const SizedBox(height:14),
      InkWell(onTap:()=>pick(false),borderRadius:BorderRadius.circular(18),
        child:Container(padding:const EdgeInsets.all(14),
          decoration:BoxDecoration(color:const Color(0xFFF4F7F2),
            borderRadius:BorderRadius.circular(18),
            border:Border.all(color:MsColors.line)),
          child:Row(children:[
            Container(width:52,height:52,
              decoration:BoxDecoration(color:MsColors.green.withValues(alpha:0.18),
                borderRadius:BorderRadius.circular(14)),
              child:const Icon(Icons.image_outlined,size:28,color:MsColors.green)),
            const SizedBox(width:12),
            const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('Photo',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
              Text('Select pictures and videos',style:TextStyle(color:MsColors.muted)),
            ])),
            Text(media==null?'Add':'1 selected',
              style:const TextStyle(color:MsColors.muted,fontWeight:FontWeight.w700)),
            const Icon(Icons.chevron_right,color:MsColors.muted),
          ]))),
      const SizedBox(height:12),
      Row(children:[
        Expanded(child:actionCard(Icons.people_outline,MsColors.green,
          'Study Group','Create or link a group',(){
            setState((){mode='post';postType='Study Group';
              if(ctl.text.trim().isEmpty) ctl.text='Study group session - who is joining? ';});
          })),
        const SizedBox(width:12),
        Expanded(child:actionCard(Icons.emoji_events_outlined,MsColors.yellow,
          'Achievement','Celebrate progress',(){
            setState((){mode='post';postType='Achievement';
              if(ctl.text.trim().isEmpty) ctl.text='Big news! ';});
          })),
      ]),
      const SizedBox(height:12),
      Row(children:[
        Expanded(child:actionCard(Icons.help_outline,MsColors.yellow,
          'Ask','Ask a question to class',(){
            setState((){mode='post';scope='class';postType='Question';
              if(ctl.text.trim().isEmpty) ctl.text='Quick question: ';});
          })),
        const SizedBox(width:12),
        Expanded(child:actionCard(Icons.person_add_outlined,MsColors.red,
          'Tag Friend','Tag with @ mention',tagFriend)),
      ]),
      const SizedBox(height:16),
      SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
        for(final t in tags) Padding(padding:const EdgeInsets.only(right:8),
          child:ChoiceChip(
            avatar:Icon(Icons.circle,size:11,color:t.$2),
            label:Text(t.$1,style:TextStyle(fontWeight:FontWeight.w800,
              color:postType==t.$1?Colors.white:MsColors.black)),
            selected:postType==t.$1,showCheckmark:false,
            selectedColor:MsColors.black,backgroundColor:Colors.white,
            side:const BorderSide(color:MsColors.line),
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)),
            onSelected:(_)=>setState((){
              postType=t.$1=='General'?'School Life':t.$1;
              mode='post';
            }))),
      ])),
      const SizedBox(height:16),
      Row(children:[const Icon(Icons.people_outline,size:20),const SizedBox(width:8),
        Text(scope=='home'?'Visible to students in MiddleSchools'
          :scope=='school'?'Visible to students in your school'
          :'Visible to students in your class',
          style:const TextStyle(fontSize:15))]),
      const SizedBox(height:16),
      FilledButton(
        style:FilledButton.styleFrom(backgroundColor:MsColors.black,
          foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:19),
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18))),
        onPressed:busy?null:post,
        child:Text(busy?'Posting...':'Post',
          style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900))),
      const SizedBox(height:12),
      const Center(child:Text('Be kind, clear and school-appropriate.',
        style:TextStyle(color:MsColors.muted))),
    ])));
  }
}
