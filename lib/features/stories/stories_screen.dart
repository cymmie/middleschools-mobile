import 'dart:async';
import '../../host/expo_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../../host/media_cache.dart';
import '../../host/network.dart';
import '../../host/video_playback.dart';
import '../chats/chats_screen.dart';

/// Exact approved Stories viewer (ui-approved/stories): full-bleed
/// photo/video, segmented progress (yellow current), MiddleSchools
/// header with close, ringed author photo + name + badge + school
/// line, glass caption card with yellow bar, reply pill + red heart
/// + share. Viewer number is owner-only: non-owners never fetch or
/// see it; owner sees eye count and list.
class StoryViewerScreen extends StatefulWidget {
  final List<Map<String,dynamic>> stories; final int initialIndex;
  const StoryViewerScreen({super.key,required this.stories,this.initialIndex=0});
  @override State<StoryViewerScreen> createState()=>_StoryViewerScreenState();
}
class _StoryViewerScreenState extends State<StoryViewerScreen>
    with WidgetsBindingObserver, MsVideoVisibility {
  late int index; Timer? timer; bool liked=false;
  VideoPlayerController? video; bool videoReady=false;
  bool videoFailed=false; bool _streamRetried=false;
  bool _userPaused=false; int _loadGen=0;
  bool _awaitingTap=false; bool _tapStarted=false;
  MsCacheCancelToken? _downloadToken;
  int? ownerViewCount; List<dynamic> ownerViewers=[];
  final replyCtl=TextEditingController();
  Map<String,dynamic> get story=>widget.stories[index];
  Map<String,dynamic> get author=>Map<String,dynamic>.from((story['author'] as Map?)??{});
  bool get isOwner=>'${author['id']}'==ApiClient.instance.myId && ApiClient.instance.myId.isNotEmpty;
  @override void initState(){
    super.initState(); index=widget.initialIndex; vpInit();
    MsNetwork.instance.refresh().then((_) {
      // Transport known only after start(): if the mobile
      // autoplay gate applies and nothing loaded yet,
      // restart into poster-plus-tap.
      if(mounted && !_tapStarted && video==null &&
          MsNetwork.instance.mobileAutoplayGateActive &&
          isVideoMediaUrl(ApiClient.instance.mediaUrl(story['image']))) {
        start();
      }
    });
    start();
  }
  @override void didChangeDependencies(){
    super.didChangeDependencies(); vpDeps();
  }
  @override void dispose(){
    _downloadToken?.cancel();
    _loadGen++; timer?.cancel(); vpDispose();
    MsAudibleArbiter.release(this);
    video?.dispose(); replyCtl.dispose(); super.dispose();
  }
  @override void vpEvaluate(){
    if(!mounted) return;
    if(!vpSurfaceVisible){
      // Reply DM pushed over the story, or app backgrounded:
      // pause; resume unmuted on return unless user paused.
      timer?.cancel();
      MsAudibleArbiter.release(this);
      video?.pause();
      return;
    }
    if(videoReady && video!=null && !video!.value.isPlaying &&
        !_userPaused) {
      _play();
      _armTimer();
    }
  }
  void _armTimer(){
    timer?.cancel();
    final ctl=video;
    var wait=const Duration(seconds:5);
    if(ctl!=null && videoReady && ctl.value.duration>wait) {
      wait=ctl.value.duration-ctl.value.position;
      if(wait<const Duration(seconds:1)) {
        wait=const Duration(seconds:1);
      }
    }
    timer=Timer(wait,()=>nav(1));
  }
  Future<void> _play() async {
    final ctl=video; if(ctl==null) return;
    MsAudibleArbiter.claim(this,(){
      _userPaused=true; timer?.cancel(); video?.pause();
      if(mounted) setState((){});
    });
    try {
      await ctl.setVolume(1);
      await ctl.play();
    } catch(_){}
    if(mounted) setState((){});
  }
  void start(){
    timer?.cancel(); liked=story['liked']==true; ownerViewCount=null; ownerViewers=[];
    _downloadToken?.cancel();
    _loadGen++; _streamRetried=false; _userPaused=false;
    _awaitingTap=false; _tapStarted=false;
    MsAudibleArbiter.release(this);
    video?.dispose(); video=null; videoReady=false; videoFailed=false;
    final url=ApiClient.instance.mediaUrl(story['image']);
    final isVideo=isVideoMediaUrl(url);
    if(isVideo && url.isNotEmpty &&
        (AppSettings.instance.dataSaver ||
         MsNetwork.instance.mobileAutoplayGateActive)){
      // Data Saver ON: poster plus tap-to-play, load
      // nothing yet and arm no advance timer, so the
      // story never skips itself unseen. The tap saves
      // the compressed clip to disk (rewatch zero data).
      _awaitingTap=true;
    } else if(isVideo && url.isNotEmpty){
      _loadVideo(url);
      // No advance timer yet: a slow video must not be skipped
      // before it ever plays. The timer arms when it is ready
      // (or after the automatic retry fails).
    } else {
      _armTimer();
    }
    if(!isOwner){
      ApiClient.instance.postJson('/api/stories/${story['id']}/view').catchError((_)=>null);
    } else { loadOwnerViewers(); }
  }
  void _tapPlay(){
    if(!_awaitingTap) return;
    _tapStarted=true;
    setState(()=>_awaitingTap=false);
    _loadVideo(ApiClient.instance.mediaUrl(story['image']));
  }
  Future<void> _loadVideo(String url) async {
    final gen=_loadGen;
    final saver=AppSettings.instance.dataSaver || _tapStarted;
    final token=MsCacheCancelToken();
    _downloadToken=token;
    // Check the disk before any download. The Data Saver
    // tap saves the compressed clip to disk, then plays
    // from file. Data Saver OFF autoplays unmuted at
    // once by Range, from disk when a saved copy exists.
    final file=_streamRetried
        ? null
        : saver
            ? await MsMediaCache.videoFile(url,
                downloadUrl:msVideoVariantUrl(url,dataSaver:true),
                cancelToken:token)
            : await MsMediaCache.videoFile(url,cachedOnly:true);
    if(token.isCancelled) return;
    if(!mounted || gen!=_loadGen) return;
    final ctl=file!=null
        ? VideoPlayerController.file(file)
        : VideoPlayerController.networkUrl(Uri.parse(msVideoVariantUrl(url,dataSaver:saver)),
            httpHeaders:ApiClient.instance.mediaHeadersFor(url) ?? {});
    video=ctl;
    ctl.addListener(_videoTick);
    try {
      await ctl.initialize().timeout(const Duration(seconds:90));
    } catch(_){
      if(!mounted || video!=ctl) return;
      ctl.removeListener(_videoTick); ctl.dispose(); video=null;
      if(!_streamRetried){
        _streamRetried=true;
        await MsMediaCache.evict(url);
        if(mounted && gen==_loadGen) _loadVideo(url);
      } else if(mounted) {
        setState(()=>videoFailed=true);
        _armTimer();
      }
      return;
    }
    if(!mounted || video!=ctl) return;
    try {
      await ctl.setLooping(false);
      await ctl.setVolume(1);
    } catch(_){}
    if(mounted) setState(()=>videoReady=true);
    if(vpSurfaceVisible && !_userPaused) await _play();
    // Covered (reply DM open) or backgrounded while loading:
    // do not arm the advance timer, the story must not skip
    // itself unseen. vpEvaluate re-arms it on return.
    if(vpSurfaceVisible) _armTimer();
  }
  void _videoTick(){
    final ctl=video;
    if(ctl!=null && ctl.value.hasError && !videoFailed && mounted){
      final url=ApiClient.instance.mediaUrl(story['image']);
      ctl.removeListener(_videoTick); ctl.dispose(); video=null;
      videoReady=false;
      if(!_streamRetried){
        _streamRetried=true;
        MsMediaCache.evict(url);
        setState((){});
        _loadVideo(url);
      } else {
        setState(()=>videoFailed=true);
        _armTimer();
      }
    }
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
      avatar:ApiClient.instance.userMedia(author,'avatar'),
      initialText:text.isEmpty?'Reply to your story: ':'Reply to your story: $text')));
  }
  void showOwnerViewers(){
    if(!isOwner) return;
    showModalBottomSheet(context:context,showDragHandle:true,builder:(_)=>SafeArea(
      child:ListView(shrinkWrap:true,padding:const EdgeInsets.fromLTRB(16,4,16,20),
        children:[
        Text('${ownerViewCount ?? 0} viewed',style:const TextStyle(
          fontSize:18,fontWeight:FontWeight.w900,letterSpacing:-0.3)),
        const SizedBox(height:10),
        if(ownerViewers.isEmpty) const Text('No viewers yet.',
          style:TextStyle(color:MsColors.muted,fontWeight:FontWeight.w600)),
        for(final raw in ownerViewers) Builder(builder:(_){
          final v=Map<String,dynamic>.from(raw as Map);
          return ListTile(contentPadding:EdgeInsets.zero,
            leading:MsAvatar(name:'${v['name']}',
              imageUrl:ApiClient.instance.userMedia(v,'avatar')),
            title:VerifiedName(name:'${v['name']}',size:15,badge:hasVerifiedBadge(Map<String,dynamic>.from(v as Map)),pink:isPinkBadge('${v['name']}')),
            subtitle:Text('${v['school'] ?? ''}',
              style:const TextStyle(fontWeight:FontWeight.w600)),
            trailing:v['liked']==true
              ? const Icon(ExpoIcons.favorite,color:MsColors.red) : null);
        }),
      ])));
  }

  /// Segmented progress: watched white, current fills yellow over
  /// the 5 second story timer, upcoming translucent.
  Widget progressBar(){
    return Row(children:[for(var i=0;i<widget.stories.length;i++)...[
      Expanded(child:ClipRRect(borderRadius:BorderRadius.circular(4),
        child:Container(height:3.5,color:Colors.white38,
          child:i<index
            ? const ColoredBox(color:Colors.white)
            : i==index
              ? TweenAnimationBuilder<double>(
                  key:ValueKey('story-progress-$index'),
                  tween:Tween(begin:0,end:1),
                  duration:const Duration(seconds:5),
                  builder:(_,v,__)=>FractionallySizedBox(
                    alignment:Alignment.centerLeft,widthFactor:v,
                    child:const ColoredBox(color:MsColors.yellow)))
              : null))),
      if(i<widget.stories.length-1) const SizedBox(width:6),
    ]]);
  }

  @override Widget build(BuildContext c){
    final image=ApiClient.instance.mediaUrl(story['image']);
    final isVideo=isVideoMediaUrl(image);
    final name='${author['name'] ?? 'Student'}';
    final first=name.trim().split(' ').first;
    final caption='${story['text'] ?? ''}'.trim();
    final ago=timeAgo(story['createdAt'] ?? story['created_at']);
    final schoolLine=[if('${author['school'] ?? ''}'.trim().isNotEmpty)
        '${author['school']}'.trim(),
      if(ago.isNotEmpty) ago].join(' - ');
    return Scaffold(backgroundColor:Colors.black,body:Stack(
      fit:StackFit.expand,children:[
      if(image.isNotEmpty&&!isVideo) MsCachedImage(url:image,
        fit:BoxFit.cover,decodeWidth:720,
        errorBuilder:()=>const ColoredBox(color:Colors.black))
      else if(isVideo && _awaitingTap)
        MsVideoPoster(videoUrl:image,
          posterUrl:'${story['poster'] ?? ''}',
          fit:BoxFit.cover)
      else if(isVideo && videoReady && video!=null)
        GestureDetector(onTap:(){
            if(video!.value.isPlaying){
              _userPaused=true; video!.pause(); timer?.cancel();
              MsAudibleArbiter.release(this);
            } else { _userPaused=false; _play(); _armTimer(); }
            setState((){});
          },
          child:FittedBox(fit:BoxFit.cover,
            child:SizedBox(
              width:video!.value.size.width==0?16:video!.value.size.width,
              height:video!.value.size.height==0?9:video!.value.size.height,
              child:VideoPlayer(video!))))
      else if(isVideo && !videoFailed) Stack(
        fit:StackFit.expand,children:[
          MsVideoPoster(videoUrl:image,
            posterUrl:'${story['poster'] ?? ''}',
            fit:BoxFit.cover),
          const Center(child:CircularProgressIndicator(
            color:MsColors.yellow)),
        ])
      else Container(color:Colors.black,alignment:Alignment.center,
        child:isVideo?(videoFailed
          ? const Text('This video could not load.',
              style:TextStyle(color:Colors.white70,
                fontWeight:FontWeight.w700))
          : const CircularProgressIndicator(color:MsColors.yellow))
        :Padding(padding:const EdgeInsets.all(32),child:Text(caption,
          style:const TextStyle(color:Colors.white,fontSize:27,height:1.3,
            fontWeight:FontWeight.w900,letterSpacing:-0.4),
          textAlign:TextAlign.center))),
      const DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
        begin:Alignment.topCenter,end:Alignment.bottomCenter,
        colors:[Color(0x99000000),Colors.transparent,Colors.transparent,
          Color(0xB3000000)],
        stops:[0,0.28,0.66,1]))),
      Positioned.fill(child:Row(children:[
        Expanded(child:GestureDetector(behavior:HitTestBehavior.translucent,onTap:()=>nav(-1))),
        Expanded(child:GestureDetector(behavior:HitTestBehavior.translucent,onTap:()=>nav(1))),
      ])),
      if(_awaitingTap) Center(child:GestureDetector(
        onTap:_tapPlay,behavior:HitTestBehavior.opaque,
        child:const Column(mainAxisSize:MainAxisSize.min,
          children:[
            CircleAvatar(radius:30,
              backgroundColor:Color(0x99000000),
              child:Icon(ExpoIcons.play_arrow,
                color:Colors.white,size:34)),
            SizedBox(height:8),
            Text('Tap to play',style:TextStyle(
              color:Colors.white,fontSize:13,
              fontWeight:FontWeight.w700))]))) ,
      SafeArea(child:Padding(padding:const EdgeInsets.fromLTRB(16,10,16,16),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          progressBar(),
          const SizedBox(height:18),
          Row(children:[
            ClipRRect(borderRadius:BorderRadius.circular(11),
              child:Image.asset('assets/icon/icon-512.png',
                width:44,height:44,fit:BoxFit.cover)),
            const SizedBox(width:11),
            const Text('MiddleSchools',style:TextStyle(color:Colors.white,
              fontSize:23,fontWeight:FontWeight.w900,letterSpacing:-0.5)),
            const Spacer(),
            IconButton(icon:const Icon(ExpoIcons.close,color:Colors.white,size:28),
              tooltip:'Close',onPressed:()=>Navigator.maybePop(c)),
          ]),
          const SizedBox(height:20),
          Row(children:[
            MsStoryRing(name:name,imageUrl:ApiClient.instance.userMedia(author,'avatar'),
              ring:MsColors.yellow,size:60),
            const SizedBox(width:12),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
              children:[
                Row(children:[
                  Flexible(child:Text(isOwner?'Your story':name,
                    style:const TextStyle(color:Colors.white,fontSize:18,
                      fontWeight:FontWeight.w900,letterSpacing:-0.3),
                    overflow:TextOverflow.ellipsis)),
                  if(hasVerifiedBadge({...author,'name':name}))
                    Padding(padding:const EdgeInsets.only(left:5),
                      child:MsVerifiedBadge(pink:isPinkBadge(name),size:18)),
                ]),
                if(schoolLine.isNotEmpty) Padding(
                  padding:const EdgeInsets.only(top:1),
                  child:Text(schoolLine,
                    style:const TextStyle(color:Colors.white70,fontSize:13,
                      fontWeight:FontWeight.w600),
                    overflow:TextOverflow.ellipsis)),
              ])),
            IconButton(icon:const Icon(ExpoIcons.more_horiz,color:Colors.white),
              tooltip:'More',onPressed:()=>showActionSheet(c,[
                (ExpoIcons.copy,'Copy story link',() async {
                  await Clipboard.setData(ClipboardData(text:'https://middleschools.pages.dev'));
                  if(c.mounted) snack(c,'Copied');}),
                if(!isOwner) (ExpoIcons.flag_outlined,'Report',() async {
                  try{await ApiClient.instance.postJson('/api/report-user/${author['id']}',
                    {'reason':'Story reported from mobile app'});
                    if(c.mounted) snack(c,'Reported. Thank you.');
                  }catch(e){if(c.mounted) snack(c,'$e');}}),
              ])),
          ]),
          const Spacer(),
          if(caption.isNotEmpty&&image.isNotEmpty) Container(
            margin:const EdgeInsets.fromLTRB(16,0,16,20),
            padding:const EdgeInsets.symmetric(horizontal:18,vertical:16),
            decoration:BoxDecoration(color:const Color(0x73000000),
              borderRadius:BorderRadius.circular(18),
              border:Border.all(color:Colors.white24)),
            child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Container(width:5,height:48,decoration:BoxDecoration(
                color:MsColors.yellow,borderRadius:BorderRadius.circular(3))),
              const SizedBox(width:14),
              Expanded(child:Text(caption,style:const TextStyle(
                color:Colors.white,fontSize:18.5,height:1.3,
                fontWeight:FontWeight.w700,letterSpacing:-0.2))),
            ])),
          if(isOwner) Align(alignment:Alignment.centerLeft,child:Padding(
            padding:const EdgeInsets.only(bottom:10),
            child:Material(color:Colors.white,
              borderRadius:BorderRadius.circular(999),
              clipBehavior:Clip.antiAlias,
              child:InkWell(onTap:showOwnerViewers,
                child:Padding(padding:const EdgeInsets.symmetric(
                    horizontal:14,vertical:9),
                  child:Row(mainAxisSize:MainAxisSize.min,children:[
                    const Icon(ExpoIcons.visibility_outlined,size:18,
                      color:MsColors.black),
                    const SizedBox(width:7),
                    Text('${ownerViewCount ?? 0} viewed',
                      style:const TextStyle(fontSize:13.5,
                        fontWeight:FontWeight.w900,color:MsColors.black)),
                  ])))))),
          if(!isOwner) Row(children:[
            Expanded(child:Container(
              decoration:BoxDecoration(color:const Color(0x33000000),
                border:Border.all(color:Colors.white54),
                borderRadius:BorderRadius.circular(999)),
              child:Row(children:[
                Expanded(child:TextField(controller:replyCtl,
                  style:const TextStyle(color:Colors.white,fontSize:15,
                    fontWeight:FontWeight.w600),
                  decoration:InputDecoration(hintText:'Reply to $first...',
                    hintStyle:const TextStyle(color:Colors.white70,
                      fontWeight:FontWeight.w600),
                    filled:false,border:InputBorder.none,
                    enabledBorder:InputBorder.none,
                    focusedBorder:InputBorder.none,
                    contentPadding:const EdgeInsets.fromLTRB(18,14,4,14)),
                  onSubmitted:(_)=>reply())),
                IconButton(icon:const Icon(ExpoIcons.send_outlined,
                    color:Colors.white,size:22),
                  tooltip:'Reply',onPressed:reply),
              ]))),
            const SizedBox(width:4),
            IconButton(icon:const Icon(ExpoIcons.favorite,
                color:MsColors.red,size:31),
              tooltip:liked?'Liked':'Like story',onPressed:like),
            IconButton(icon:const Icon(ExpoIcons.send_outlined,
                color:Colors.white,size:27),
              tooltip:'Share story',onPressed:reply),
          ]),
        ]))),
    ]));
  }
}
