
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'expo_icons.dart';
import 'package:flutter/services.dart';
import 'api_client.dart';
import 'theme.dart';

class MsAvatar extends StatelessWidget {
  final String name; final String? imageUrl; final double radius; final bool online;
  const MsAvatar({super.key, required this.name, this.imageUrl, this.radius=22, this.online=false});
  @override Widget build(BuildContext c) {
    final url = ApiClient.instance.mediaUrl(imageUrl);
    final parts=name.trim().split(RegExp(r'\s+')).where((e)=>e.isNotEmpty).toList();
    final initials=parts.isEmpty?'M':parts.take(2).map((e)=>e[0].toUpperCase()).join();
    const tints=[Color(0xFFFFF0C2),Color(0xFFFFE3E3),Color(0xFFDFF5E6),Color(0xFFFFEAD1)];
    final tint=tints[name.length%tints.length];
    Widget fallback()=>Container(width:radius*2,height:radius*2,
      decoration:BoxDecoration(shape:BoxShape.circle,color:tint),
      alignment:Alignment.center,
      child:Text(initials,style:TextStyle(color:MsColors.black,
        fontWeight:FontWeight.w900,fontSize:radius*0.62,letterSpacing:-0.5)));
    return Stack(children:[
      if(url.isEmpty) fallback()
      else ClipOval(child:Image.network(url,headers:ApiClient.instance.mediaHeadersFor(url),width:radius*2,height:radius*2,
        fit:BoxFit.cover,
        loadingBuilder:(_,child,progress)=>progress==null?child:fallback(),
        errorBuilder:(_,__,___)=>fallback())),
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
    body:Center(child:InteractiveViewer(minScale:0.8,maxScale:5,
      child:Image.network(url,headers:ApiClient.instance.mediaHeadersFor(url),fit:BoxFit.contain,
        loadingBuilder:(_,child,progress)=>progress==null?child:
          const Padding(padding:EdgeInsets.all(28),
            child:CircularProgressIndicator(color:Colors.white)),
        errorBuilder:(_,__,___)=>const Padding(padding:EdgeInsets.all(28),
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
    // with red dot for Chats, person-circle-outline for Profile.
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
                if(i==3) Positioned(right:-3,top:-2,child:Container(
                  width:7,height:7,decoration:BoxDecoration(
                    color:MsColors.red,shape:BoxShape.circle,
                    border:Border.all(color:Colors.white,width:1.4)))),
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
    Positioned(right:9,top:7,child:Container(width:8,height:8,
      decoration:BoxDecoration(color:MsColors.red,shape:BoxShape.circle,
        border:Border.all(color:Colors.white,width:1.5)))),
  ]);
}
class MsIconButton extends StatelessWidget {
  final IconData icon; final VoidCallback? onTap;
  const MsIconButton({super.key,required this.icon,this.onTap});
  @override Widget build(BuildContext c)=>Container(width:38,height:38,
    decoration:msCardDecoration(c,radius:19),
    child:IconButton(padding:EdgeInsets.zero,iconSize:20,icon:Icon(icon),onPressed:onTap));
}
