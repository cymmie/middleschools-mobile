
import 'dart:async' show unawaited;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'expo_icons.dart';
import 'package:flutter/services.dart';
import 'api_client.dart';
import 'media_cache.dart';
import 'network.dart';
import 'theme.dart';
import 'video_playback.dart';
import 'lite_data.dart';
export 'lite_data.dart';
import 'cached_image.dart';
export 'cached_image.dart';
import 'package:video_player/video_player.dart';

/// Official accounts and their one profile action, exactly like
/// the PWA: MiddleSchools=Follow, MiddleSchools Premium=Get
/// Verified, Promote=Promote. Officials never get Add Friend.
const officialAccountNames={'MiddleSchools','MiddleSchools Premium','Promote'};
bool isOfficialAccount(String name)=>officialAccountNames.contains(name.trim());
String? msOfficialActionLabel(String name)=>switch(name.trim()){
  'MiddleSchools'=>'Follow',
  'MiddleSchools Premium'=>'Get Verified',
  'Promote'=>'Promote',
  _=>null,
};
/// PWA profile link: /u/@first.last (usernameOf in app3.js).
String msProfileUsername(String name)=>name.toLowerCase()
  .replaceAll(RegExp(r'[^a-z0-9]+'),'.')
  .replaceAll(RegExp(r'^\.|\.$'),'');
String msProfileLink(String name)=>
  'https://middleschools.pages.dev/u/@${msProfileUsername(name)}';

/// One media URL everywhere (item 12): the canonical URL
/// with no variant or cache-bust parameter, so the same
/// picture shares one disk-cache entry at every surface.
/// A replaced avatar/cover arrives under a new storage
/// key, so no cache-bust parameter is needed to see it,
/// and external or signed URLs stay untouched.
String msCacheBustedMediaUrl(String url) =>
    msCanonicalPhotoUrl(url);

class MsAvatar extends StatelessWidget {
  final String name; final String? imageUrl; final double radius; final bool online;
  const MsAvatar({super.key, required this.name, this.imageUrl, this.radius=22, this.online=false});
  @override Widget build(BuildContext c) {
    final url = msCanonicalPhotoUrl(ApiClient.instance.mediaUrl(imageUrl));
    final parts=name.trim().split(RegExp(r'\s+')).where((e)=>e.isNotEmpty).toList();
    final initials=parts.isEmpty?'M':parts.take(2).map((e)=>e[0].toUpperCase()).join();
    const tints=[Color(0xFFFFF0C2),Color(0xFFFFE3E3),Color(0xFFDFF5E6),Color(0xFFFFEAD1)];
    final tint=tints[name.length%tints.length];
    Widget fallback()=>Container(width:radius*2,height:radius*2,
      decoration:BoxDecoration(shape:BoxShape.circle,color:tint),
      alignment:Alignment.center,
      child:Text(initials,style:TextStyle(color:MsColors.black,
        fontWeight:FontWeight.w900,fontSize:radius*0.62,letterSpacing:-0.5)));
    // While a real avatar loads, show a plain tinted circle, never
    // initials: initials under an existing picture read as stale.
    // Initials return only when there is no avatar or it fails.
    Widget loading()=>Container(width:radius*2,height:radius*2,
      decoration:BoxDecoration(shape:BoxShape.circle,color:tint));
    return Stack(children:[
      if(url.isEmpty) fallback()
      else if(isVideoMediaUrl(url)) ClipOval(child:SizedBox(
        width:radius*2,height:radius*2,
        // Loading keeps the plain tint (no stale initials), but a
        // FAILED video avatar falls back to initials: the old code
        // showed the loading tint forever, a blank mint circle.
        child:MsLoopingVideo(key:ValueKey(url),url:url,
          fallback:loading(),failedFallback:fallback())))
      // Disk-cache-once picture. An animated profile
      // picture shrinks way down when Data Saver is OFF
      // and shows a still first frame when it is ON
      // (item 10); a still picture keeps its decode cap.
      else ClipOval(child:MsCachedImage(url:url,key:ValueKey(url),
        width:radius*2,height:radius*2,fit:BoxFit.cover,
        decodeWidth:(radius*6).round(),
        animatedDecodeWidth:(radius*4).round()
            .clamp(96,kAnimatedAvatarDecodeWidth),
        shrinkAnimated:true,stillWhenDataSaver:true,
        loadingBuilder:loading,errorBuilder:fallback)),
      if (online) Positioned(right:0,bottom:0,child:Container(width:11,height:11,
        decoration:BoxDecoration(color:MsColors.green,shape:BoxShape.circle,
          border:Border.all(color:Colors.white,width:2)))),
    ]);
  }
}
/// Full-screen in-app picture viewer. Pictures never leave the app
/// to a web page: pinch to zoom, back returns to the conversation.
class MsImageViewer extends StatelessWidget {
  final String url; final String title;
  const MsImageViewer({super.key,required this.url,this.title='Picture'});
  @override Widget build(BuildContext c)=>Scaffold(
    backgroundColor:Colors.black,
    appBar:AppBar(backgroundColor:Colors.black,foregroundColor:Colors.white,
      title:Text(title,style:const TextStyle(fontWeight:FontWeight.w900)),
      leading:IconButton(icon:const Icon(ExpoIcons.arrow_back),
        tooltip:'Back',onPressed:()=>Navigator.maybePop(c))),
    body:isVideoMediaUrl(url)
      ? Center(child:Padding(padding:const EdgeInsets.all(12),
          child:MsVideoPlayer(url:url,fullscreen:true,explicitIntent:true)))
      : Center(child:InteractiveViewer(minScale:0.8,maxScale:5,
      // Same canonical URL and disk-cache entry as the
      // small surface it was tapped from: opening the
      // viewer costs zero extra data. An animated picture
      // the student explicitly opened keeps animating.
      child:MsCachedImage(url:url,fit:BoxFit.contain,
        decodeWidth:1080,
        loadingBuilder:()=>const Padding(padding:EdgeInsets.all(28),
            child:CircularProgressIndicator(color:Colors.white)),
        errorBuilder:()=>const Padding(padding:EdgeInsets.all(28),
          child:Text('This picture could not load. Check your connection and try again.',
            textAlign:TextAlign.center,style:TextStyle(color:Colors.white)))))));
}
Future<void> showMsImageViewer(BuildContext c,String url,{String title='Picture'}) {
  if(url.isEmpty) return Future.value();
  return Navigator.push(c,MaterialPageRoute(
    builder:(_)=>MsImageViewer(url:url,title:title)));
}
/// Approved verification seal: scalloped badge with white tick,
/// pink for official/admin names, blue for Premium. Not a plain
/// checkmark circle.
class MsVerifiedBadge extends StatelessWidget {
  final bool pink; final double size;
  const MsVerifiedBadge({super.key,this.pink=false,this.size=16});
  @override Widget build(BuildContext c)=>SizedBox(width:size,height:size,
    child:CustomPaint(painter:_VerifiedSealPainter(
      pink?MsColors.pink:const Color(0xFF1D9BF0))));
}
class _VerifiedSealPainter extends CustomPainter {
  final Color color; const _VerifiedSealPainter(this.color);
  @override void paint(Canvas canvas,Size size){
    final center=Offset(size.width/2,size.height/2);
    final outer=size.width/2, inner=outer*0.82;
    final path=Path();
    for(var i=0;i<24;i++){
      final r=i.isEven?outer:inner;
      final a=-math.pi/2+i*math.pi/12;
      final pt=Offset(center.dx+r*math.cos(a),center.dy+r*math.sin(a));
      i==0?path.moveTo(pt.dx,pt.dy):path.lineTo(pt.dx,pt.dy);
    }
    path.close();
    canvas.drawPath(path,Paint()..color=color);
    final tick=Paint()..color=Colors.white..style=PaintingStyle.stroke
      ..strokeWidth=size.width*0.14..strokeCap=StrokeCap.round
      ..strokeJoin=StrokeJoin.round;
    canvas.drawPath(Path()
      ..moveTo(size.width*0.30,size.height*0.53)
      ..lineTo(size.width*0.44,size.height*0.67)
      ..lineTo(size.width*0.72,size.height*0.34),tick);
  }
  @override bool shouldRepaint(covariant _VerifiedSealPainter old)=>old.color!=color;
}
/// Story ring exactly like approved: coloured ring, white gap, photo.
class MsStoryRing extends StatelessWidget {
  final String name; final String? imageUrl; final Color ring; final double size;
  const MsStoryRing({super.key,required this.name,this.imageUrl,this.ring=MsColors.yellow,this.size=56});
  @override Widget build(BuildContext c)=>Container(width:size,height:size,
    padding:const EdgeInsets.all(2),
    decoration:BoxDecoration(shape:BoxShape.circle,
      border:Border.all(color:ring,width:2.4)),
    child:MsAvatar(name:name,imageUrl:imageUrl,radius:(size-8.8)/2));
}
/// Verified badges exactly like PWA: pink only Zenas Ayansipe,
/// MiddleSchools, MiddleSchools Premium, Promote, MiddleSchools
/// Assistant. Blue paid premium buyers and Mercy free.
const pinkBadgeNames={'Zenas Ayansipe','MiddleSchools',
  'MiddleSchools Premium','Promote','MiddleSchools Assistant'};
bool isPinkBadge(String name)=>pinkBadgeNames.contains(name.trim());
bool hasVerifiedBadge(Map u){
  final name='${u['name'] ?? ''}'.trim();
  if(isPinkBadge(name)||name=='Ogunyinka Mercy') return true;
  final until=u['verifiedUntil']??u['verified_until'];
  if(until is num&&until>DateTime.now().millisecondsSinceEpoch) return true;
  return u['verified']==true||u['badge']!=null;
}
class VerifiedName extends StatelessWidget {
  final String name; final bool badge; final bool pink; final double size;
  const VerifiedName({super.key, required this.name, this.badge=false, this.pink=false, this.size=14.5});
  @override Widget build(BuildContext c) => Row(mainAxisSize:MainAxisSize.min,children:[
    Flexible(child:Text(name,overflow:TextOverflow.ellipsis,maxLines:1,softWrap:false,
      style:TextStyle(fontWeight:FontWeight.w800,fontSize:size))),
    if (badge) ...[const SizedBox(width:4),
      MsVerifiedBadge(pink:pink,size:size*0.92)],
  ]);
}
class SectionTitle extends StatelessWidget {
  final String title;
  const SectionTitle({super.key, required this.title});
  @override Widget build(BuildContext c) => Padding(padding:const EdgeInsets.only(top:12,bottom:7),
    child:Text(title,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w800)));
}
class LoadState extends StatelessWidget {
  final bool loading; final String? error; final VoidCallback onRetry; final String emptyText; final bool empty;
  const LoadState({super.key, required this.loading, this.error, required this.onRetry,
    this.empty=false, this.emptyText='Nothing here yet.'});
  @override Widget build(BuildContext c) {
    if (loading) return const Padding(padding:EdgeInsets.all(28),child:Center(child:CircularProgressIndicator(color:MsColors.black)));
    if (error != null) return Padding(padding:const EdgeInsets.all(18),child:Column(children:[
      const Icon(ExpoIcons.cloud_off_outlined,size:32,color:MsColors.muted),const SizedBox(height:10),
      Text(error!,textAlign:TextAlign.center),const SizedBox(height:12),
      FilledButton(onPressed:onRetry,child:const Text('Try again'))]));
    if (empty) return Padding(padding:const EdgeInsets.all(22),
      child:Center(child:Text(emptyText,style:const TextStyle(color:MsColors.muted))));
    return const SizedBox.shrink();
  }
}
void snack(BuildContext c, String msg) =>
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(msg)));

/// Long-press actions. Every action shown is wired to a real handler
/// supplied by the owning feature; unsupported actions are not shown.
Future<void> showActionSheet(BuildContext context, List<(IconData,String,Future<void> Function())> actions) {
  return showModalBottomSheet<void>(context:context,showDragHandle:true,
    builder:(sheet)=>SafeArea(child:ListView(shrinkWrap:true,children:[
      for (final a in actions)
        ListTile(leading:Icon(a.$1),title:Text(a.$2),onTap:() async {
          Navigator.pop(sheet); await a.$3();
        }),
    ])));
}
Future<void> copyText(BuildContext c, String text) async {
  await Clipboard.setData(ClipboardData(text:text));
  if (c.mounted) snack(c,'Copied');
}
String timeAgo(dynamic ms) {
  final t = ms is num ? ms.toInt() : int.tryParse('${ms ?? ''}') ?? 0;
  if (t == 0) return '';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(t));
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  return '${d.inDays}d';
}

/// Bottom navigation shown on pushed approved sections, exact order
/// Home, School, Class, Chats, Profile. Tapping returns to the shell
/// on that tab; Friends lives inside Profile.
class MsBottomNav extends StatelessWidget {
  final int selected; final ValueChanged<int>? onTap;
  const MsBottomNav({super.key, required this.selected, this.onTap});
  @override Widget build(BuildContext c) {
    // Expo Ionicons exactly as approved: home-outline, school
    // (building), book-outline for Class, chatbubble-ellipses
    // for Chats with the unread number (never a plain dot,
    // Zenas 2026-12-27), person-circle-outline for Profile.
    const items=[(ExpoIcons.home_outlined,ExpoIcons.home,'Home'),
      (ExpoIcons.school_building_outline,ExpoIcons.school_building,'School'),
      (ExpoIcons.menu_book_outlined,ExpoIcons.menu_book,'Class'),
      (ExpoIcons.chatbubble_ellipses_outline,ExpoIcons.chatbubble_ellipses,'Chats'),
      (ExpoIcons.person_circle_outline,ExpoIcons.person_circle,'Profile')];
    final dark=Theme.of(c).brightness==Brightness.dark;
    final ink=dark?Colors.white:MsColors.black;
    return Container(
      decoration:BoxDecoration(color:dark?const Color(0xFF111111):Colors.white,
        border:Border(top:BorderSide(color:dark?const Color(0xFF2A2A2A):MsColors.line)),
        boxShadow:dark?const[]:const[BoxShadow(color:Color(0x0D000000),blurRadius:20,offset:const Offset(0,-6))]),
      child:SafeArea(top:false,child:SizedBox(height:58,child:Row(children:[
        for(var i=0;i<items.length;i++) Expanded(child:InkWell(
          onTap:(){
            if(onTap!=null){onTap!(i);return;}
            if(selected==i) msReselectShellTab(i);
            shellTab.value=i;
            Navigator.of(c).popUntil((r)=>r.isFirst);
          },
          child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
            Container(width:48,height:26,alignment:Alignment.center,
              decoration:BoxDecoration(
                color:selected==i?const Color(0xFFFFF0C2):Colors.transparent,
                borderRadius:BorderRadius.circular(13)),
              child:Stack(clipBehavior:Clip.none,children:[
                Icon(selected==i?items[i].$2:items[i].$1,size:22,
                  color:selected==i?ink:const Color(0xFF444444)),
                if(i==3) ValueListenableBuilder<int>(
                  valueListenable:chatsUnread,
                  builder:(_,count,__)=>count<=0
                    ? const SizedBox.shrink()
                    : Positioned(right:-9,top:-5,child:Container(
                        constraints:const BoxConstraints(minWidth:17),
                        padding:const EdgeInsets.symmetric(horizontal:4,vertical:1),
                        decoration:BoxDecoration(color:MsColors.red,
                          borderRadius:BorderRadius.circular(9),
                          border:Border.all(color:Colors.white,width:1.4)),
                        child:Text(count>99?'99+':'$count',
                          textAlign:TextAlign.center,
                          style:const TextStyle(color:Colors.white,
                            fontSize:9.5,fontWeight:FontWeight.w900,
                            height:1.15))))),
              ])),
            const SizedBox(height:1),
            Text(items[i].$3,style:TextStyle(fontSize:10.5,
              fontWeight:selected==i?FontWeight.w900:FontWeight.w600,
              color:selected==i?ink:MsColors.muted)),
            const SizedBox(height:1),
            Container(width:22,height:2.5,decoration:BoxDecoration(
              color:selected==i?MsColors.yellow:Colors.transparent,
              borderRadius:BorderRadius.circular(2))),
          ]))),
      ]))));
  }
}

/// Approved section header: exact logo, MiddleSchools, optional action.
class MsSectionHeader extends StatelessWidget {
  final Widget? action; final bool spiral; final String? subtitle;
  const MsSectionHeader({super.key, this.action, this.spiral=false,
    this.subtitle});
  @override Widget build(BuildContext c) => Row(children: [
    MsLogo(spiral:spiral, subtitle:subtitle),
    const Spacer(),
    if (action != null) action!,
  ]);
}

class MsBellButton extends StatelessWidget {
  final VoidCallback? onTap; const MsBellButton({super.key,this.onTap});
  @override Widget build(BuildContext c)=>Stack(children:[
    Container(width:38,height:38,decoration:msCardDecoration(c,radius:19),
      child:IconButton(padding:EdgeInsets.zero,iconSize:22,
        // Approved bold outline bell: the Expo outline glyph is
        // drawn three times with sub-pixel offsets so the outline
        // reads bold like approved, never thin. Red dot sits
        // inside the bell top, never outside.
        icon:Stack(alignment:Alignment.center,children:[
          const Icon(ExpoIcons.notifications_none),
          Transform.translate(offset:const Offset(0.7,0),
            child:const Icon(ExpoIcons.notifications_none)),
          Transform.translate(offset:const Offset(-0.7,0),
            child:const Icon(ExpoIcons.notifications_none)),
          Transform.translate(offset:const Offset(0,0.7),
            child:const Icon(ExpoIcons.notifications_none)),
        ]),onPressed:onTap)),
    // Red dot only while something is unread: opening
    // Notifications marks read and the badge clears
    // (correction 2), it is never a permanent decoration.
    Positioned(right:9,top:7,child:ValueListenableBuilder<int>(
      valueListenable:notificationsUnread,
      builder:(_,count,__)=>count<=0
        ? const SizedBox.shrink()
        : Container(width:8,height:8,
            decoration:BoxDecoration(color:MsColors.red,
              shape:BoxShape.circle,
              border:Border.all(color:Colors.white,width:1.5))))),
  ]);
}
class MsIconButton extends StatelessWidget {
  final IconData icon; final VoidCallback? onTap;
  const MsIconButton({super.key,required this.icon,this.onTap});
  @override Widget build(BuildContext c)=>Container(width:38,height:38,
    decoration:msCardDecoration(c,radius:19),
    child:IconButton(padding:EdgeInsets.zero,iconSize:20,icon:Icon(icon),onPressed:onTap));
}

/// Media kind from a stored media URL/key. Video profile pictures
/// and covers (.mp4/.webm/.mov) must render as looping video, never
/// as a blank Image.network.
enum MsMediaKind { none, image, video }
MsMediaKind msMediaKind(String? url) {
  final u=(url ?? '').trim().split('?').first.split('#').first;
  if(u.isEmpty || u=='null') return MsMediaKind.none;
  if(RegExp(r'\.(mp4|webm|mov)$',caseSensitive:false).hasMatch(u)) {
    return MsMediaKind.video;
  }
  return MsMediaKind.image;
}
bool isVideoMediaUrl(String? url)=>msMediaKind(url)==MsMediaKind.video;
/// Animated GIF/WebP profile picture or banner. These decode
/// shrink way down on profile/banner/advert surfaces and
/// show a still first frame under Data Saver (item 10),
/// while Premium stickers keep animating untouched.
/// Files are capped at 5MB server-side, so Lite data
/// stays bounded.
bool isAnimatedImageMediaUrl(String? url){
  final u=(url ?? '').trim().split('?').first.split('#').first;
  return RegExp(r'\.(gif|webp)$',caseSensitive:false).hasMatch(u);
}

/// Muted looping video for avatars, covers and advert
/// thumbs, autoplay with no tap exactly like the PWA
/// (muted loop playsinline) when Data Saver is OFF: a
/// profile picture must not talk over the one audible
/// post video. The compressed 360p-class rendition is
/// what downloads and caches (shrink way down, item 10).
/// With Data Saver ON it shows a still picture instead:
/// the paused first frame when the clip is already on
/// disk at zero data, otherwise the plain fallback and
/// nothing is downloaded for the animation.
/// Visible-only: it loads and plays only while at least half of
/// it is on screen on the selected tab and uncovered route,
/// pauses when partly scrolled away, and disposes its controller
/// when fully offscreen, covered, on a hidden tab or when the
/// app backgrounds, so a feed of video avatars cannot exhaust
/// decoders or keep buffering. The clip itself downloads once
/// into the disk cache; coming back plays from file, zero data.
/// Fills its box with BoxFit.cover; [fallback] shows while
/// loading, [failedFallback] when it cannot load at all.
class MsLoopingVideo extends StatefulWidget {
  final String url; final Widget? fallback;
  /// Shown when the video cannot load at all (defaults to
  /// [fallback]). Avatars pass initials here so a failed video
  /// picture never sits as a blank tinted circle.
  final Widget? failedFallback;
  const MsLoopingVideo({super.key,required this.url,this.fallback,
    this.failedFallback});
  @override State<MsLoopingVideo> createState()=>_MsLoopingVideoState();
}
class _MsLoopingVideoState extends State<MsLoopingVideo>
    with WidgetsBindingObserver, MsVideoVisibility {
  VideoPlayerController? ctl; bool ready=false; bool failed=false;
  bool _loading=false; bool _streamRetried=false; int _loadGen=0;
  bool _stillMode=false; bool _stillChecked=false;
  MsCacheCancelToken? _downloadToken;
  bool get _saver=>AppSettings.instance.dataSaver;
  // Mobile data with autoplay switch OFF: still poster,
  // no download, exactly like Data Saver (problem 12).
  bool get _stillGate=>_saver ||
      MsNetwork.instance.mobileAutoplayGateActive;
  @override void initState(){ super.initState(); vpInit();
    MsNetwork.instance.addListener(_onGate);
    AppSettings.instance.addListener(_onGate);
    MsNetwork.instance.refresh();
  }
  void _onGate(){ if(mounted){ setState((){}); vpSchedule(); } }
  @override void didChangeDependencies(){
    super.didChangeDependencies(); vpDeps();
  }
  @override void didUpdateWidget(MsLoopingVideo old){
    super.didUpdateWidget(old);
    // A replaced video avatar/cover must not keep playing the old
    // clip just because this widget stayed in the tree.
    if(old.url!=widget.url){
      _downloadToken?.cancel(); _loading=false;
      _loadGen++; _streamRetried=false; failed=false;
      _stillChecked=false;
      _disposeController(); vpSchedule();
    }
  }
  @override void dispose(){
    _downloadToken?.cancel();
    MsNetwork.instance.removeListener(_onGate);
    AppSettings.instance.removeListener(_onGate);
    _loadGen++; vpDispose(); _disposeController(); super.dispose();
  }
  void _disposeController(){
    ctl?.removeListener(_onCtlTick); ctl?.dispose(); ctl=null;
    ready=false; _stillMode=false;
  }
  void _onCtlTick(){
    final c=ctl;
    if(c!=null && c.value.hasError && !failed && mounted){
      // Prepared then errored (codec/container): evict a possibly
      // corrupt cached file and retry once by streaming; only a
      // second failure shows the fallback.
      if(!_streamRetried){
        _streamRetried=true; _disposeController();
        MsMediaCache.evict(widget.url);
        if(mounted) setState((){});
        vpSchedule();
      } else {
        setState(()=>failed=true);
      }
    }
  }
  @override void vpEvaluate(){
    if(!mounted) return;
    // Data Saver toggled in Settings: still picture and
    // animation swap on return, never a stale mode.
    if(_stillGate!=_stillMode && (ctl!=null || _stillChecked)){
      _loadGen++; _streamRetried=false; failed=false;
      _stillChecked=false; _disposeController();
      if(mounted) setState((){});
    }
    final fraction=vpFraction;
    final eligible=vpSurfaceVisible &&
        shouldPlayLoopingVideo(fraction,vpViewportFraction);
    if(!eligible){
      if(fraction==0 || !vpSurfaceVisible){
        // Fully offscreen / hidden tab / covered / backgrounded:
        // dispose so buffering and the decoder are released,
        // and abort any cache download (problem 9).
        if(_loading){ _downloadToken?.cancel(); _loading=false; }
        if(ctl!=null){ _disposeController(); setState((){}); }
      } else if(ctl!=null && ctl!.value.isPlaying){
        ctl!.pause();
      }
      return;
    }
    if(failed) return;
    if(_stillGate && _stillChecked && ctl==null) return;
    if(ctl==null && !_loading) _load();
    else if(ready && ctl!=null && !ctl!.value.isPlaying &&
        !_stillMode) ctl!.play();
  }
  Future<void> _load() async {
    _loading=true;
    final gen=++_loadGen;
    final url=widget.url;
    // Download-once file cache first; stream only when the clip
    // is too large to cache or the download failed, and stream
    // straight away on the one automatic retry.
    final saver=_stillGate;
    final token=MsCacheCancelToken();
    _downloadToken=token;
    // Data Saver ON: check the disk only. A cached clip
    // shows its still first frame at zero data; an
    // uncached loop downloads nothing and the fallback
    // (initials, cover art) is the still picture.
    final file=_streamRetried
        ? null
        : saver
            ? await MsMediaCache.videoFile(url,cachedOnly:true)
            : await MsMediaCache.loopingVideoFile(url,
                cancelToken:token);
    if(token.isCancelled){ _loading=false; return; }
    if(saver && file==null){
      _loading=false; _stillChecked=true; _stillMode=true;
      if(mounted) setState((){});
      return;
    }
    if(!mounted || gen!=_loadGen || url!=widget.url){
      _loading=false; return;
    }
    // Scrolled away while downloading: keep the cached file for
    // next time, do not create a decoder offscreen.
    if(!vpSurfaceVisible ||
        !shouldPlayLoopingVideo(vpFraction,vpViewportFraction)){
      _loading=false; return;
    }
    final c=file!=null
        ? VideoPlayerController.file(file)
        : VideoPlayerController.networkUrl(Uri.parse(msVideoVariantUrl(url,dataSaver:true)),
            httpHeaders:ApiClient.instance.mediaHeadersFor(url) ?? {});
    ctl=c; _stillMode=saver; _stillChecked=true;
    c.addListener(_onCtlTick);
    try {
      await c.initialize().timeout(const Duration(seconds:45));
    } catch(_){
      _loading=false;
      if(!mounted || ctl!=c) return;
      _disposeController();
      if(!_streamRetried){
        _streamRetried=true;
        await MsMediaCache.evict(url);
        vpSchedule();
      } else if(mounted) {
        setState(()=>failed=true);
      }
      return;
    }
    _loading=false;
    if(!mounted || ctl!=c) return;
    // A play/volume hiccup must not mark a prepared video failed.
    try {
      await c.setLooping(true);
      await c.setVolume(0);
      if(saver){
        // Still picture: hold the first frame, never play.
        await c.seekTo(Duration.zero);
        await c.pause();
      } else if(vpSurfaceVisible &&
          shouldPlayLoopingVideo(vpFraction,vpViewportFraction)) {
        await c.play();
      }
    } catch(_){}
    if(mounted && ctl==c) setState(()=>ready=true);
  }
  @override Widget build(BuildContext c){
    vpSchedule();
    if(failed) {
      return widget.failedFallback ?? widget.fallback ??
        const ColoredBox(color:MsColors.black);
    }
    if(!ready || ctl==null) {
      // Under Data Saver with nothing cached the poster
      // picture preview is the still picture (correction
      // 11); initials/fallback only when no poster exists.
      // The clip itself is never downloaded for the still.
      if(_stillGate && _stillChecked) {
        return MsVideoPoster(videoUrl:widget.url,
          fit:BoxFit.cover,decodeWidth:360,
          errorBuilder:()=>widget.failedFallback ??
            widget.fallback ??
            const ColoredBox(color:MsColors.black));
      }
      return widget.fallback ?? const ColoredBox(color:MsColors.black);
    }
    final size=ctl!.value.size;
    return FittedBox(fit:BoxFit.cover,clipBehavior:Clip.hardEdge,
      child:SizedBox(width:size.width==0?16:size.width,
        height:size.height==0?9:size.height,child:VideoPlayer(ctl!)));
  }
}

/// Fullscreen-corners glyph drawn to match the Expo icon set
/// (no expand glyph exists in the bundled font).
class MsFullscreenIcon extends StatelessWidget {
  final double size; final Color color;
  const MsFullscreenIcon({super.key,this.size=20,this.color=Colors.white});
  @override Widget build(BuildContext c)=>SizedBox(width:size,height:size,
    child:CustomPaint(painter:_FullscreenPainter(color)));
}
class _FullscreenPainter extends CustomPainter {
  final Color color; const _FullscreenPainter(this.color);
  @override void paint(Canvas canvas,Size s){
    final p=Paint()..color=color..style=PaintingStyle.stroke
      ..strokeWidth=2..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round;
    final w=s.width,h=s.height,l=w*0.34;
    canvas.drawPath(Path()..moveTo(1,l)..lineTo(1,1)..lineTo(l,1),p);
    canvas.drawPath(Path()..moveTo(w-l,1)..lineTo(w-1,1)..lineTo(w-1,l),p);
    canvas.drawPath(Path()..moveTo(w-1,h-l)..lineTo(w-1,h-1)..lineTo(w-l,h-1),p);
    canvas.drawPath(Path()..moveTo(l,h-1)..lineTo(1,h-1)..lineTo(1,h-l),p);
  }
  @override bool shouldRepaint(covariant _FullscreenPainter old)=>old.color!=color;
}

String _msClock(Duration d){
  final m=d.inMinutes.toString().padLeft(2,'0');
  final s=(d.inSeconds%60).toString().padLeft(2,'0');
  return '$m:$s';
}

/// Real media player: no crop (aspect ratio comes from the
/// video itself), seek slider, pause/play, mute/unmute and
/// a fullscreen button opening the fullscreen player with
/// the same controls. Data Saver OFF autoplays WITH sound
/// when visible. Data Saver ON shows the poster and waits
/// for the tap, unless the student already tapped into
/// this surface ([explicitIntent]: fullscreen or viewer);
/// either tap saves the compressed clip to the disk cache
/// so a rewatch costs zero data (item 11).
class MsVideoPlayer extends StatefulWidget {
  final String url;
  final bool autoplay;
  final double initialVolume;
  /// True when already on the fullscreen/viewer surface, so the
  /// fullscreen button is hidden.
  final bool fullscreen;
  final String posterUrl;
  final bool explicitIntent;
  /// Stable post/video identity for per-student resume
  /// (Correction 4); empty falls back to the canonical URL.
  final String resumeId;
  const MsVideoPlayer({super.key,required this.url,this.autoplay=true,
    this.initialVolume=1,this.fullscreen=false,this.posterUrl='',
    this.explicitIntent=false,this.resumeId=''});
  @override State<MsVideoPlayer> createState()=>_MsVideoPlayerState();
}
class _MsVideoPlayerState extends State<MsVideoPlayer>
    with WidgetsBindingObserver, MsVideoVisibility {
  VideoPlayerController? ctl; bool ready=false; bool failed=false;
  bool muted=false; double? scrubbing;
  bool _loading=false; bool _streamRetried=false;
  bool _userPaused=false; int _loadGen=0; bool _playRequested=false;
  bool _tapStarted=false;
  MsCacheCancelToken? _downloadToken;
  // Account and identity captured when this controller
  // loads, so a save on dispose can never land under a
  // different student who signed in afterwards.
  String _resumeAccount=''; String _resumeIdentity='';
  String get _identity=>msVideoResumeIdentity(
      resumeId:widget.resumeId,url:widget.url);
  void _remember({bool force=false}){
    final c=ctl; if(c==null) return;
    unawaited(MsVideoResumeStore.remember(
      accountId:_resumeAccount,identity:_resumeIdentity,
      position:c.value.position,duration:c.value.duration,
      force:force));
  }
  bool get _saver=>AppSettings.instance.dataSaver;
  bool get _awaitingTap=>(_saver ||
      MsNetwork.instance.mobileAutoplayGateActive) &&
      !widget.explicitIntent && !_tapStarted;
  @override void initState(){
    super.initState();
    muted=widget.initialVolume==0;
    _userPaused=!widget.autoplay;
    vpInit();
    MsNetwork.instance.addListener(_onGate);
    AppSettings.instance.addListener(_onGate);
    MsNetwork.instance.refresh();
  }
  void _onGate(){ if(mounted){ setState((){}); vpSchedule(); } }
  @override void didChangeDependencies(){
    super.didChangeDependencies(); vpDeps();
  }
  @override void didUpdateWidget(MsVideoPlayer old){
    super.didUpdateWidget(old);
    if(old.url!=widget.url){
      _downloadToken?.cancel(); _loading=false;
      _loadGen++; _streamRetried=false; failed=false;
      _tapStarted=false;
      _disposeController(); vpSchedule();
    }
  }
  void _disposeController(){
    // Leaving, covering, backgrounding or a url change:
    // keep this student's place before the decoder goes.
    // A controller disposed mid-load sits at zero and
    // must not clear the place it never reached.
    if(ready) _remember(force:true);
    MsAudibleArbiter.release(this);
    ctl?.removeListener(_tick); ctl?.dispose(); ctl=null;
    ready=false;
  }
  @override void vpEvaluate(){
    if(!mounted) return;
    if(!vpSurfaceVisible){
      // Covered, hidden tab or backgrounded: pause and release
      // the decoder; the cached file makes return instant.
      // Abort any cache download too (problem 9).
      if(_loading){ _downloadToken?.cancel(); _loading=false; }
      if(ctl!=null){ _disposeController(); setState((){}); }
      return;
    }
    if(failed) return;
    // Data Saver ON: poster plus tap, load nothing yet.
    if(_awaitingTap) return;
    if(ctl==null && !_loading) _load();
    else if(ready && ctl!=null && !ctl!.value.isPlaying &&
        !_userPaused && !_playRequested) {
      _playRequested=true;
      _play();
    }
  }
  Future<void> _play() async {
    final c=ctl; if(c==null) return;
    MsAudibleArbiter.claim(this,_pauseFromArbiter);
    try {
      await c.setVolume(muted?0:1);
      await c.play();
    } catch(_){}
    if(mounted) setState((){});
  }
  void _pauseFromArbiter(){
    _userPaused=true;
    ctl?.pause();
    _remember(force:true);
    if(mounted && ready) setState((){});
  }
  Future<void> _load() async {
    _loading=true;
    final gen=++_loadGen;
    final url=widget.url;
    _resumeAccount=ApiClient.instance.myId;
    _resumeIdentity=_identity;
    final saver=_saver || _tapStarted;
    final token=MsCacheCancelToken();
    _downloadToken=token;
    // Check the disk before any download. A tap under
    // Data Saver (or an explicit fullscreen/viewer tap)
    // saves the compressed 360p-class clip to disk first,
    // then plays from file; a rewatch is zero data. With
    // Data Saver OFF, autoplay Range-streams at once and
    // only an already-saved clip plays from file, so the
    // first frame is never held behind a whole download.
    final file=_streamRetried
        ? null
        : saver
            ? await MsMediaCache.videoFile(url,
                downloadUrl:msVideoVariantUrl(url,dataSaver:true),
                cancelToken:token)
            : await MsMediaCache.videoFile(url,cachedOnly:true);
    if(token.isCancelled){ _loading=false; return; }
    if(!mounted || gen!=_loadGen || url!=widget.url){
      _loading=false; return;
    }
    if(!vpSurfaceVisible){ _loading=false; return; }
    final c=file!=null
        ? VideoPlayerController.file(file)
        : VideoPlayerController.networkUrl(Uri.parse(msVideoVariantUrl(url,dataSaver:saver,fullscreen:widget.fullscreen)),
            httpHeaders:ApiClient.instance.mediaHeadersFor(url) ?? {});
    ctl=c;
    c.addListener(_tick);
    try {
      await c.initialize().timeout(const Duration(seconds:90));
    } catch(_){
      _loading=false;
      if(!mounted || ctl!=c) return;
      _disposeController();
      if(!_streamRetried){
        _streamRetried=true;
        await MsMediaCache.evict(url);
        if(mounted) setState((){});
        vpSchedule();
      } else if(mounted) {
        setState(()=>failed=true);
      }
      return;
    }
    _loading=false;
    if(!mounted || ctl!=c) return;
    // Continue where this student stopped. Under Data
    // Saver this load only runs after their tap, so the
    // poster-plus-tap rule is untouched.
    final resumeAt=await MsVideoResumeStore.restore(
      accountId:_resumeAccount,identity:_resumeIdentity,
      duration:c.value.duration);
    if(!mounted || ctl!=c) return;
    try {
      await c.setLooping(true);
      await c.setVolume(muted?0:1);
      if(resumeAt!=null) await c.seekTo(resumeAt);
    } catch(_){}
    if(mounted && ctl==c) setState(()=>ready=true);
    if(!_userPaused && vpSurfaceVisible) await _play();
  }
  void _tick(){
    final c=ctl;
    if(c!=null && c.value.isPlaying){
      _playRequested=false;
      _remember();
    }
    if(c!=null && c.value.hasError && !failed && mounted){
      if(!_streamRetried){
        _streamRetried=true; _disposeController();
        MsMediaCache.evict(widget.url);
        setState((){});
        vpSchedule();
      } else {
        setState(()=>failed=true);
      }
      return;
    }
    if(mounted && ready) setState((){});
  }
  @override void dispose(){
    _downloadToken?.cancel();
    MsNetwork.instance.removeListener(_onGate);
    AppSettings.instance.removeListener(_onGate);
    _loadGen++; vpDispose(); _disposeController();
    super.dispose();
  }
  Future<void> togglePlay() async {
    if(_awaitingTap){
      // The Data Saver tap: save the compressed clip to
      // disk and play it; the rewatch costs zero data.
      _tapStarted=true; _userPaused=false;
      if(mounted) setState((){});
      vpSchedule();
      return;
    }
    if(failed){ // tap on the failed state retries from scratch
      _streamRetried=false; failed=false; _userPaused=false;
      _disposeController();
      if(mounted) setState((){});
      vpSchedule();
      return;
    }
    final c=ctl; if(c==null) return;
    if(c.value.isPlaying){
      _userPaused=true;
      MsAudibleArbiter.release(this);
      await c.pause();
      _remember(force:true);
    } else {
      _userPaused=false; _playRequested=true;
      await _play();
      return;
    }
    if(mounted) setState((){});
  }
  Future<void> toggleMute() async {
    final c=ctl; if(c==null) return;
    muted=!muted;
    await c.setVolume(muted?0:1);
    if(mounted) setState((){});
  }
  Future<void> openFullscreen() async {
    // The pushed fullscreen player claims the arbiter and this
    // surface is covered, so vpEvaluate disposes this controller;
    // on return it reloads from cache and resumes if it was
    // playing. No second audible copy ever runs.
    _remember(force:true);
    await Navigator.push(context,MaterialPageRoute(
      builder:(_)=>MsFullscreenVideo(url:widget.url,
        posterUrl:widget.posterUrl,resumeId:_identity)));
    if(mounted) vpSchedule();
  }
  Widget ctlButton(Widget icon,String tip,VoidCallback onTap)=>IconButton(
    icon:icon,tooltip:tip,onPressed:onTap,
    visualDensity:VisualDensity.compact,
    constraints:const BoxConstraints(minWidth:34,minHeight:34),
    padding:EdgeInsets.zero);
  @override Widget build(BuildContext c){
    vpSchedule();
    if(_awaitingTap) return AspectRatio(aspectRatio:16/9,
      child:Stack(fit:StackFit.expand,children:[
        MsVideoPoster(videoUrl:widget.url,
          posterUrl:widget.posterUrl,fit:BoxFit.cover),
        GestureDetector(onTap:togglePlay,
          behavior:HitTestBehavior.opaque,
          child:const Center(child:Column(
            mainAxisSize:MainAxisSize.min,children:[
              CircleAvatar(radius:26,
                backgroundColor:Color(0x99000000),
                child:Icon(ExpoIcons.play_arrow,
                  color:Colors.white,size:30)),
              SizedBox(height:6),
              Text('Tap to play',style:TextStyle(
                color:Colors.white,fontSize:12,
                fontWeight:FontWeight.w700))]))),
      ]));
    if(failed) return AspectRatio(aspectRatio:16/9,
      child:ColoredBox(color:Colors.black,child:GestureDetector(
        onTap:togglePlay,behavior:HitTestBehavior.opaque,
        child:const Center(child:Column(mainAxisSize:MainAxisSize.min,
          children:[Icon(ExpoIcons.videocam_off_rounded,size:34,
              color:Colors.white70),
            SizedBox(height:6),
            Text('Tap to retry',style:TextStyle(color:Colors.white70,
              fontSize:12,fontWeight:FontWeight.w700))])))));
    if(!ready || ctl==null) return AspectRatio(aspectRatio:16/9,
      child:Stack(fit:StackFit.expand,children:[
        MsVideoPoster(videoUrl:widget.url,
          posterUrl:widget.posterUrl,fit:BoxFit.cover),
        const Center(child:CircularProgressIndicator(
          color:MsColors.yellow)),
      ]));
    final v=ctl!.value;
    final dur=v.duration.inMilliseconds/1000.0;
    final pos=(scrubbing ?? v.position.inMilliseconds/1000.0)
      .clamp(0.0,dur==0?0.0:dur);
    return AspectRatio(
      aspectRatio:v.aspectRatio==0?16/9:v.aspectRatio,
      child:Stack(fit:StackFit.expand,children:[
        ColoredBox(color:Colors.black,child:VideoPlayer(ctl!)),
        GestureDetector(onTap:togglePlay,behavior:HitTestBehavior.opaque,
          child:Center(child:v.isPlaying ? const SizedBox.shrink()
            : const CircleAvatar(radius:26,backgroundColor:Color(0x99000000),
                child:Icon(ExpoIcons.play_arrow,color:Colors.white,size:30)))),
        Positioned(left:0,right:0,bottom:0,child:Container(
          decoration:const BoxDecoration(gradient:LinearGradient(
            begin:Alignment.topCenter,end:Alignment.bottomCenter,
            colors:[Colors.transparent,Color(0xB3000000)])),
          padding:const EdgeInsets.fromLTRB(4,10,4,2),
          child:Row(children:[
            ctlButton(Icon(v.isPlaying?ExpoIcons.pause:ExpoIcons.play_arrow,
                color:Colors.white,size:22),
              v.isPlaying?'Pause':'Play',togglePlay),
            Text(_msClock(Duration(milliseconds:(pos*1000).round())),
              style:const TextStyle(color:Colors.white,fontSize:11,
                fontWeight:FontWeight.w700)),
            Expanded(child:SliderTheme(
              data:SliderTheme.of(c).copyWith(
                trackHeight:3,
                thumbShape:const RoundSliderThumbShape(enabledThumbRadius:6),
                overlayShape:const RoundSliderOverlayShape(overlayRadius:12)),
              child:Slider(
                value:pos,min:0,max:dur==0?1:dur,
                activeColor:MsColors.yellow,inactiveColor:Colors.white38,
                onChanged:dur==0?null:(x)=>setState(()=>scrubbing=x),
                onChangeEnd:(x) async {
                  await ctl!.seekTo(Duration(milliseconds:(x*1000).round()));
                  _remember(force:true);
                  if(mounted) setState(()=>scrubbing=null);
                }))),
            Text(_msClock(v.duration),
              style:const TextStyle(color:Colors.white,fontSize:11,
                fontWeight:FontWeight.w700)),
            ctlButton(Icon(muted?ExpoIcons.volume_off_rounded
                  :ExpoIcons.volume_up_rounded,color:Colors.white,size:21),
              muted?'Unmute':'Mute',toggleMute),
            if(!widget.fullscreen)
              ctlButton(const MsFullscreenIcon(size:19),
                'Fullscreen',openFullscreen),
          ]))),
      ]));
  }
}

/// Fullscreen video surface with the same player controls.
class MsFullscreenVideo extends StatelessWidget {
  final String url; final String posterUrl;
  /// Same resume identity as the inline surface, so
  /// fullscreen continues where inline stopped and the
  /// inline surface continues where fullscreen stopped.
  final String resumeId;
  const MsFullscreenVideo({super.key,required this.url,
    this.posterUrl='',this.resumeId=''});
  @override Widget build(BuildContext c)=>Scaffold(
    backgroundColor:Colors.black,
    body:SafeArea(child:Stack(children:[
      Center(child:MsVideoPlayer(url:url,fullscreen:true,explicitIntent:true,posterUrl:posterUrl,resumeId:resumeId)),
      Positioned(left:6,top:6,child:Material(
        color:const Color(0x66000000),shape:const CircleBorder(),
        child:IconButton(icon:const Icon(ExpoIcons.arrow_back,
            color:Colors.white),
          tooltip:'Back',onPressed:()=>Navigator.maybePop(c)))),
    ])));
}
