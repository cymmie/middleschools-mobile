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
  final options=[TextEditingController(),TextEditingController()];
  @override void initState(){super.initState();mode=widget.initialMode;scope=widget.initialScope;ctl.text=widget.initialText;postType=widget.initialType ?? defaultType(scope);}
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
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:Text(mode=='story'?'Create story':mode=='poll'?'Create poll':'Create post',
        style:const TextStyle(fontWeight:FontWeight.w800)),
      actions:[TextButton(onPressed:busy?null:post,
        child:Text(busy?'Posting...':'Post',style:const TextStyle(fontWeight:FontWeight.w800)))]),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      SegmentedButton<String>(segments:const [
        ButtonSegment(value:'post',label:Text('Post'),icon:Icon(Icons.post_add_outlined)),
        ButtonSegment(value:'story',label:Text('Story'),icon:Icon(Icons.auto_stories_outlined)),
        ButtonSegment(value:'poll',label:Text('Poll'),icon:Icon(Icons.poll_outlined)),
      ],selected:{mode},onSelectionChanged:(v)=>setState(()=>mode=v.first)),
      const SizedBox(height:14),
      Row(children:[MsAvatar(name:ApiClient.instance.myName),const SizedBox(width:10),
        Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(ApiClient.instance.myName,style:const TextStyle(fontWeight:FontWeight.w800)),
          DropdownButton<String>(value:scope,underline:const SizedBox(),
            items:const [DropdownMenuItem(value:'home',child:Text('Home')),
              DropdownMenuItem(value:'school',child:Text('School')),
              DropdownMenuItem(value:'class',child:Text('Class'))],
            onChanged:(v)=>setState((){scope=v??'home';postType=defaultType(scope);})),
        ])]),
      if(mode=='post') ...[const SizedBox(height:10),
        Wrap(spacing:8,runSpacing:8,children:[
          for(final t in typeOptions[scope]!)
            ChoiceChip(label:Text(t.$2),selected:postType==t.$1,
              onSelected:(_)=>setState((){postType=t.$1;
                if(t.$3.isNotEmpty && ctl.text.trim().isEmpty) ctl.text=t.$3;})),
        ])],
      const SizedBox(height:14),
      TextField(controller:ctl,maxLines:mode=='poll'?3:8,
        decoration:InputDecoration(hintText:mode=='poll'?'Ask a poll question':'What is happening at school?')),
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
      Row(children:[
        Expanded(child:OutlinedButton.icon(onPressed:()=>pick(false),
          icon:const Icon(Icons.photo_outlined,color:MsColors.green),label:const Text('Photo'))),
        const SizedBox(width:10),
        Expanded(child:OutlinedButton.icon(onPressed:()=>pick(true),
          icon:const Icon(Icons.videocam_outlined,color:MsColors.red),label:const Text('Video'))),
      ]),
      if(media!=null) Padding(padding:const EdgeInsets.only(top:12),
        child:Card(child:ListTile(leading:const Icon(Icons.attach_file),
          title:Text(media!.name,overflow:TextOverflow.ellipsis),
          subtitle:const Text('Will upload to MiddleSchools media storage'),
          trailing:IconButton(icon:const Icon(Icons.close),
            onPressed:()=>setState(()=>media=null))))),
    ]));
}
