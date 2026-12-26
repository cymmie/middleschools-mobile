import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../chats/chats_screen.dart';

/// Exact approved Stories viewer. Viewer number is owner-only:
/// non-owners never fetch or see it; owner sees eye count and list.
class StoryViewerScreen extends StatefulWidget {
  final List<Map<String,dynamic>> stories; final int initialIndex;
  const StoryViewerScreen({super.key,required this.stories,this.initialIndex=0});
  @override State<StoryViewerScreen> createState()=>_StoryViewerScreenState();
}
class _StoryViewerScreenState extends State<StoryViewerScreen> {
  late int index; Timer? timer; bool liked=false;
  VideoPlayerController? video; bool videoReady=false;
  int? ownerViewCount; List<dynamic> ownerViewers=[];
  final replyCtl=TextEditingController();
  Map<String,dynamic> get story=>widget.stories[index];
  Map<String,dynamic> get author=>Map<String,dynamic>.from((story['author'] as Map?)??{});
  bool get isOwner=>'${author['id']}'==ApiClient.instance.myId && ApiClient.instance.myId.isNotEmpty;
  @override void initState(){super.initState();index=widget.initialIndex;start();}
  @override void dispose(){timer?.cancel();video?.dispose();replyCtl.dispose();super.dispose();}
  void start(){
    timer?.cancel(); liked=story['liked']==true; ownerViewCount=null; ownerViewers=[];
    video?.dispose(); video=null; videoReady=false;
    final url=ApiClient.instance.mediaUrl(story['image']);
    final isVideo=RegExp(r'\.(mp4|webm|mov)(\?|$)',caseSensitive:false).hasMatch(url);
    if(isVideo && url.isNotEmpty){
      final ctl=VideoPlayerController.networkUrl(Uri.parse(url));
      video=ctl;
      ctl.initialize().then((_) async {
        if(!mounted || video!=ctl) return;
        await ctl.setLooping(false);
        await ctl.play();
        setState(()=>videoReady=true);
        final dur=ctl.value.duration;
        if(dur.inSeconds>5){
          timer?.cancel();
          timer=Timer(dur,()=>nav(1));
        }
      }).catchError((_){});
    }
    if(!isOwner){
      ApiClient.instance.postJson('/api/stories/${story['id']}/view').catchError((_)=>null);
    } else { loadOwnerViewers(); }
    timer=Timer(const Duration(seconds:5),()=>nav(1));
  }
  Future<void> loadOwnerViewers() async {
    if(!isOwner) return;
    try{
      final r=await ApiClient.instance.getJson('/api/stories/${story['id']}/viewers') as Map;
      if(mounted) setState((){ownerViewCount=(r['viewCount'] as num?)?.toInt()??0;
        ownerViewers=(r['viewers'] as List?)??[];});
    }catch(_){}
  }
  void nav(int d){
    final n=index+d;
    if(n<0){setState(()=>index=0);start();return;}
    if(n>=widget.stories.length){Navigator.maybePop(context);return;}
    setState(()=>index=n);start();
  }
  Future<void> like() async {
    try{
      final r=await ApiClient.instance.postJson('/api/posts/${story['id']}/react',{'reaction':'love'});
      if(mounted) setState(()=>liked=(r as Map)['myReaction']!=null);
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  void reply(){
    final text=replyCtl.text.trim();
    Navigator.push(context,MaterialPageRoute(builder:(_)=>DmScreen(
      userId:'${author['id']}',name:'${author['name'] ?? 'Student'}',
      avatar:'${author['avatar'] ?? ''}',
      initialText:text.isEmpty?'Reply to your story: ':'Reply to your story: $text')));
  }
  void showOwnerViewers(){
    if(!isOwner) return;
    showModalBottomSheet(context:context,showDragHandle:true,builder:(_)=>SafeArea(
      child:ListView(shrinkWrap:true,padding:const EdgeInsets.all(16),children:[
        Text('${ownerViewCount ?? 0} viewed',style:const TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
        const SizedBox(height:10),
        if(ownerViewers.isEmpty) const Text('No viewers yet.',style:TextStyle(color:MsColors.muted)),
        for(final raw in ownerViewers) Builder(builder:(_){
          final v=Map<String,dynamic>.from(raw as Map);
          return ListTile(leading:MsAvatar(name:'${v['name']}',imageUrl:'${v['avatar'] ?? ''}'),
            title:Text('${v['name']}',style:const TextStyle(fontWeight:FontWeight.w700)),
            subtitle:Text('${v['school'] ?? ''}'),
            trailing:v['liked']==true?const Icon(Icons.favorite,color:MsColors.red):null);
        }),
      ])));
  }
  @override Widget build(BuildContext c){
    final image=ApiClient.instance.mediaUrl(story['image']);
    final isVideo=RegExp(r'\.(mp4|webm|mov)(\?|$)',caseSensitive:false).hasMatch(image);
    final name='${author['name'] ?? 'Student'}';
    final first=name.trim().split(' ').first;
    final caption='${story['text'] ?? ''}'.trim();
    return Scaffold(backgroundColor:Colors.black,body:Stack(fit:StackFit.expand,children:[
      if(image.isNotEmpty&&!isVideo) Image.network(image,fit:BoxFit.cover,
        errorBuilder:(_,__,___)=>const ColoredBox(color:Colors.black))
      else if(isVideo && videoReady && video!=null)
        GestureDetector(onTap:(){
            if(video!.value.isPlaying){ video!.pause(); timer?.cancel(); }
            else { video!.play(); timer=Timer(const Duration(seconds:5),()=>nav(1)); }
            setState((){});
          },
          child:FittedBox(fit:BoxFit.cover,
            child:SizedBox(width:video!.value.size.width,
              height:video!.value.size.height,child:VideoPlayer(video!))))
      else Container(color:Colors.black,alignment:Alignment.center,
        child:isVideo?const CircularProgressIndicator(color:MsColors.yellow)
        :Padding(padding:const EdgeInsets.all(28),child:Text(caption,
          style:const TextStyle(color:Colors.white,fontSize:26,fontWeight:FontWeight.w800),
          textAlign:TextAlign.center))),
      const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
        begin:Alignment.topCenter,end:Alignment.bottomCenter,
        colors:[Color(0x99000000),Colors.transparent,Colors.transparent,Color(0xAA000000)],
        stops:[0,0.28,0.68,1]))),
      Positioned.fill(child:Row(children:[
        Expanded(child:GestureDetector(behavior:HitTestBehavior.translucent,onTap:()=>nav(-1))),
        Expanded(child:GestureDetector(behavior:HitTestBehavior.translucent,onTap:()=>nav(1))),
      ])),
      SafeArea(child:Padding(padding:const EdgeInsets.fromLTRB(16,8,16,14),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[for(var i=0;i<widget.stories.length;i++)...[
            Expanded(child:Container(height:3,decoration:BoxDecoration(
              color:i<index?Colors.white:i==index?MsColors.yellow:Colors.white38,
              borderRadius:BorderRadius.circular(3)))),
            if(i<widget.stories.length-1) const SizedBox(width:6),
          ]]),
          const SizedBox(height:16),
          Row(children:[
            ClipRRect(borderRadius:BorderRadius.circular(10),
              child:Image.asset('assets/icon/icon-512.png',width:42,height:42,fit:BoxFit.cover)),
            const SizedBox(width:10),
            const Text('MiddleSchools',style:TextStyle(color:Colors.white,fontSize:23,fontWeight:FontWeight.w800)),
            const Spacer(),
            IconButton(icon:const Icon(Icons.close,color:Colors.white,size:28),
              tooltip:'Close',onPressed:()=>Navigator.maybePop(c)),
          ]),
          const SizedBox(height:18),
          Row(children:[
            Container(padding:const EdgeInsets.all(2.5),decoration:BoxDecoration(
              shape:BoxShape.circle,border:Border.all(color:MsColors.yellow,width:2.5)),
              child:MsAvatar(name:name,imageUrl:'${author['avatar'] ?? ''}',radius:27)),
            const SizedBox(width:12),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[Flexible(child:Text(isOwner?'Your story':name,
                style:const TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.w800),
                overflow:TextOverflow.ellipsis)),
                if(author['verified']==true||author['badge']==true) const Padding(
                  padding:EdgeInsets.only(left:5),
                  child:Icon(Icons.verified,color:MsColors.pink,size:19))]),
              Text('${author['school'] ?? ''} - ${timeAgo(story['createdAt'])}',
                style:const TextStyle(color:Colors.white70,fontSize:13),
                overflow:TextOverflow.ellipsis),
            ])),
            IconButton(icon:const Icon(Icons.more_horiz,color:Colors.white),
              tooltip:'More',onPressed:()=>showActionSheet(c,[
                (Icons.copy,'Copy story link',() async {
                  await Clipboard.setData(ClipboardData(text:'https://middleschools.pages.dev'));
                  if(c.mounted) snack(c,'Copied');}),
                if(!isOwner) (Icons.flag_outlined,'Report',() async {
                  try{await ApiClient.instance.postJson('/api/report-user/${author['id']}',
                    {'reason':'Story reported from mobile app'});
                    if(c.mounted) snack(c,'Reported. Thank you.');
                  }catch(e){if(c.mounted) snack(c,'$e');}}),
              ])),
          ]),
          const Spacer(),
          if(caption.isNotEmpty&&image.isNotEmpty) Container(
            margin:const EdgeInsets.fromLTRB(18,0,18,18),
            padding:const EdgeInsets.symmetric(horizontal:18,vertical:16),
            decoration:BoxDecoration(color:const Color(0x66000000),
              borderRadius:BorderRadius.circular(18),
              border:Border.all(color:Colors.white24)),
            child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Container(width:5,height:46,decoration:BoxDecoration(
                color:MsColors.yellow,borderRadius:BorderRadius.circular(3))),
              const SizedBox(width:14),
              Expanded(child:Text(caption,style:const TextStyle(
                color:Colors.white,fontSize:19,height:1.25,fontWeight:FontWeight.w600))),
            ])),
          if(isOwner) Align(alignment:Alignment.centerLeft,child:Padding(
            padding:const EdgeInsets.only(bottom:10),
            child:ActionChip(avatar:const Icon(Icons.visibility_outlined,size:18),
              label:Text('${ownerViewCount ?? 0} viewed'),
              onPressed:showOwnerViewers))),
          if(!isOwner) Row(children:[
            Expanded(child:Container(decoration:BoxDecoration(
              border:Border.all(color:Colors.white70),borderRadius:BorderRadius.circular(28)),
              child:Row(children:[
                Expanded(child:TextField(controller:replyCtl,
                  style:const TextStyle(color:Colors.white),
                  decoration:InputDecoration(hintText:'Reply to $first...',
                    hintStyle:const TextStyle(color:Colors.white70),
                    filled:false,border:InputBorder.none,
                    contentPadding:const EdgeInsets.fromLTRB(18,14,4,14)),
                  onSubmitted:(_)=>reply())),
                IconButton(icon:const Icon(Icons.send_outlined,color:Colors.white),
                  tooltip:'Reply',onPressed:reply),
              ]))),
            IconButton(icon:Icon(liked?Icons.favorite:Icons.favorite_border,
              color:liked?MsColors.red:Colors.white,size:30),
              tooltip:'Like story',onPressed:like),
            IconButton(icon:const Icon(Icons.send_outlined,color:Colors.white,size:28),
              tooltip:'Share story',onPressed:reply),
          ]),
        ]))),
    ]));
  }
}
