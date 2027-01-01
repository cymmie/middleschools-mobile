
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
/// Shell tab requested from a pushed section's bottom navigation.
/// 0 Home, 1 School, 2 Class, 3 Chats, 4 Profile (Friends is inside
/// Profile, never a bottom tab).
final shellTab = ValueNotifier<int>(0);
/// Second tap on the already-selected bottom tab. Setting
/// shellTab to the same value never notifies, so a reselect
/// needs its own signal: (tab, sequence). Home uses it to
/// scroll back to the top and auto-refresh (Zenas 2027-01-01).
final shellTabReselect = ValueNotifier<({int tab, int seq})>((tab: -1, seq: 0));
void msReselectShellTab(int tab) {
  shellTabReselect.value = (tab: tab, seq: shellTabReselect.value.seq + 1);
}
/// Total unread texts (DM + group) for the bottom Chats badge.
/// Zenas 2026-12-27: number of texts there, never a plain dot.
/// Updated by ChatsScreen on every silent sync / push event.
final chatsUnread = ValueNotifier<int>(0);
/// Unread notifications for the bell dot (correction 2).
/// Opening Notifications marks them read server-wide and
/// clears this to zero; a notification push raises it again.
/// No polling ever feeds it.
final notificationsUnread = ValueNotifier<int>(0);
/// Sum unread/unreadCount across chat-list rows (dm + groups).
int msChatsUnreadTotal(Iterable<dynamic> dm, Iterable<dynamic> groups) {
  var total = 0;
  for (final raw in [...dm, ...groups]) {
    if (raw is Map) {
      final v = raw['unread'] ?? raw['unreadCount'] ?? 0;
      total += v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    }
  }
  return total < 0 ? 0 : total;
}
class MsColors {
  static const black = Color(0xFF0B0B0B);
  static const white = Colors.white;
  static const yellow = Color(0xFFFFC531);
  static const red = Color(0xFFFF4D4D);
  static const green = Color(0xFF22C55E);
  static const pink = Color(0xFFFF4FA3);
  static const grey = Color(0xFFF4F4F2);
  static const cream = Color(0xFFFFFDF8);
  static const line = Color(0xFFECEAE4);
  static const muted = Color(0xFF737373);
}
ThemeData msTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme(brightness:b,
      primary: dark ? MsColors.white : MsColors.black,
      onPrimary: dark ? MsColors.black : MsColors.white,
      secondary: MsColors.yellow, onSecondary: MsColors.black,
      tertiary: MsColors.green, onTertiary: MsColors.white,
      error: MsColors.red, onError: MsColors.white,
      surface: dark ? const Color(0xFF111111) : MsColors.cream,
      onSurface: dark ? MsColors.white : MsColors.black);
  return ThemeData(useMaterial3:true, brightness:b, colorScheme:scheme,
    fontFamily:'Nunito',fontFamilyFallback:const ['Roboto','Noto Sans'],
    textTheme: TextTheme(
      headlineLarge:TextStyle(fontSize:29,fontWeight:FontWeight.w900,letterSpacing:-0.8,height:1.08,color:dark?Colors.white:MsColors.black),
      headlineMedium:TextStyle(fontSize:23,fontWeight:FontWeight.w900,letterSpacing:-0.6,height:1.12,color:dark?Colors.white:MsColors.black),
      titleLarge:TextStyle(fontSize:19,fontWeight:FontWeight.w900,letterSpacing:-0.4,color:dark?Colors.white:MsColors.black),
      titleMedium:TextStyle(fontSize:15,fontWeight:FontWeight.w800,letterSpacing:-0.2,color:dark?Colors.white:MsColors.black),
      bodyLarge:TextStyle(fontSize:14.5,fontWeight:FontWeight.w600,height:1.32,color:dark?Colors.white:const Color(0xFF262626)),
      bodyMedium:TextStyle(fontSize:13.5,fontWeight:FontWeight.w600,height:1.3,color:dark?const Color(0xFFE5E5E5):const Color(0xFF404040)),
      bodySmall:TextStyle(fontSize:11.5,fontWeight:FontWeight.w700,height:1.35,color:MsColors.muted),
      labelLarge:const TextStyle(fontSize:13.5,fontWeight:FontWeight.w900,letterSpacing:0.1),
    ),
    scaffoldBackgroundColor: dark ? const Color(0xFF0B0B0B) : MsColors.cream,
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    appBarTheme: AppBarTheme(toolbarHeight:52,backgroundColor: dark ? const Color(0xFF0B0B0B) : MsColors.cream,
      foregroundColor: dark ? Colors.white : MsColors.black, elevation:0, scrolledUnderElevation:0),
    cardTheme: CardThemeData(elevation:0, margin:EdgeInsets.zero,
      color: dark ? const Color(0xFF171717) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: dark ? const Color(0xFF2A2A2A) : MsColors.line))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      backgroundColor: dark ? Colors.white : MsColors.black,
      foregroundColor: dark ? Colors.black : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      padding: const EdgeInsets.symmetric(vertical:11,horizontal:16),
      minimumSize: const Size(0,40),tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontFamily:'Nunito',fontFamilyFallback:const ['Roboto','Noto Sans'],fontSize:13.5,fontWeight:FontWeight.w900))),
    inputDecorationTheme: InputDecorationTheme(filled:true,
      fillColor: dark ? const Color(0xFF1E1E1E) : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal:13,vertical:11),
      isDense:true,
      hintStyle: const TextStyle(color:Color(0xFF9A9A9A),fontWeight:FontWeight.w600,fontSize:13),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: dark?const Color(0xFF2A2A2A):MsColors.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color:MsColors.black,width:1.6)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color:MsColors.line))),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF111111) : Colors.white,
      indicatorColor: Colors.transparent, labelTextStyle: WidgetStateProperty.resolveWith((s)=>TextStyle(fontWeight:s.contains(WidgetState.selected)?FontWeight.w800:FontWeight.w600,color:dark?MsColors.white:MsColors.black))),
    drawerTheme: DrawerThemeData(backgroundColor: dark ? const Color(0xFF111111) : Colors.white),
  );
}
/// Persisted app settings: theme and Lite media rules.
class AppSettings extends ChangeNotifier {
  static final AppSettings instance = AppSettings._();
  AppSettings._();
  String themeChoice = 'auto'; // dark | light | auto | system
  // Data Saver defaults ON for new and unset users (Lite rule);
  // an explicit student choice in Settings is always kept.
  bool dataSaver = true;
  bool videoAutoplayMobileData = true;
  String autoDownload = 'wifi'; // wifi | mobile | never
  bool saveToGallery = true;
  bool notifications = true;
  bool notifyMessages = true;
  bool notifyCalls = true;
  bool notifyFriendRequests = true;
  bool notifyLikesComments = true;
  bool notifySchool = true;
  /// Real gate used by push display: master switch plus the
  /// per-kind switch the student set in Notification settings.
  bool allowsNotification(String kind) {
    if (!notifications) return false;
    final k = kind.toLowerCase();
    if (k.contains('call')) return notifyCalls;
    if (k.contains('friend')) return notifyFriendRequests;
    if (k.contains('like') || k.contains('reaction') ||
        k.contains('comment') || k.contains('mention')) {
      return notifyLikesComments;
    }
    if (k.contains('school') || k.contains('event') ||
        k.contains('announce') || k.contains('assignment') ||
        k.contains('badge') || k.contains('giveaway') ||
        k.contains('club')) return notifySchool;
    return notifyMessages;
  }
  ThemeMode get themeMode => themeChoice == 'dark' ? ThemeMode.dark
      : themeChoice == 'light' ? ThemeMode.light : ThemeMode.system;
  Future<void> restore() async {
    final p = await SharedPreferences.getInstance();
    themeChoice = p.getString('theme_choice') ?? 'auto';
    dataSaver = p.getBool('data_saver') ?? true;
    videoAutoplayMobileData = p.getBool('video_autoplay_mobile') ?? true;
    autoDownload = p.getString('auto_download') ?? 'wifi';
    saveToGallery = p.getBool('save_to_gallery') ?? true;
    notifications = p.getBool('notifications') ?? true;
    notifyMessages = p.getBool('notify_messages') ?? true;
    notifyCalls = p.getBool('notify_calls') ?? true;
    notifyFriendRequests = p.getBool('notify_friend_requests') ?? true;
    notifyLikesComments = p.getBool('notify_likes_comments') ?? true;
    notifySchool = p.getBool('notify_school') ?? true;
    notifyListeners();
  }
  Future<void> cycleTheme() async {
    themeChoice = themeChoice=='light' ? 'dark'
      : themeChoice=='dark' ? 'system' : 'light';
    await save();
  }
  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('theme_choice', themeChoice);
    await p.setBool('data_saver', dataSaver);
    await p.setBool('video_autoplay_mobile', videoAutoplayMobileData);
    await p.setString('auto_download', autoDownload);
    await p.setBool('save_to_gallery', saveToGallery);
    await p.setBool('notifications', notifications);
    await p.setBool('notify_messages', notifyMessages);
    await p.setBool('notify_calls', notifyCalls);
    await p.setBool('notify_friend_requests', notifyFriendRequests);
    await p.setBool('notify_likes_comments', notifyLikesComments);
    await p.setBool('notify_school', notifySchool);
    notifyListeners();
  }
}
class MsLogo extends StatelessWidget {
  final bool compact; final bool spiral; final String? subtitle;
  const MsLogo({super.key, this.compact=false, this.spiral=false,
    this.subtitle});
  @override Widget build(BuildContext c) {
    final dark=Theme.of(c).brightness==Brightness.dark;
    final mark=spiral
      ? SizedBox(width:52,height:46,child:Stack(alignment:Alignment.center,
          children:[
            const Positioned.fill(child:CustomPaint(
              painter:_SpiralPainter())),
            ClipRRect(borderRadius:BorderRadius.circular(11),
              child:Image.asset('assets/icon/icon-512.png',
                width:36,height:36,fit:BoxFit.cover)),
          ]))
      : ClipRRect(borderRadius:BorderRadius.circular(9),
          child:Image.asset('assets/icon/icon-512.png',
            width:30,height:30,fit:BoxFit.cover));
    if(compact) return mark;
    return Row(mainAxisSize:MainAxisSize.min,children:[
      mark, SizedBox(width:spiral?6:7),
      Column(crossAxisAlignment:CrossAxisAlignment.start,
        mainAxisSize:MainAxisSize.min,children:[
        Text('MiddleSchools',style:TextStyle(
          fontWeight:FontWeight.w900,fontSize:spiral?23:18,
          letterSpacing:-0.7,height:1.05,
          color:dark?Colors.white:MsColors.black)),
        if(subtitle!=null) Text(subtitle!,style:const TextStyle(
          color:MsColors.muted,fontSize:12,
          fontWeight:FontWeight.w600,height:1.2)),
      ]),
    ]);
  }
}
/// Approved red/yellow/green spiral arcs around the logo
/// (Clubs and Notes headers): red arc left, yellow top,
/// green bottom-right, exactly as approved.
class _SpiralPainter extends CustomPainter {
  const _SpiralPainter();
  @override void paint(Canvas canvas,Size size){
    void arc(Color col,double start,double sweep){
      final paint=Paint()..color=col..style=PaintingStyle.stroke
        ..strokeWidth=4..strokeCap=StrokeCap.round;
      canvas.drawArc(Rect.fromCenter(
        center:Offset(size.width/2,size.height/2),
        width:size.width-6,height:size.height-4),start,sweep,false,paint);
    }
    arc(MsColors.red,2.35,1.55);
    arc(MsColors.yellow,-2.25,1.65);
    arc(MsColors.green,0.35,1.45);
  }
  @override bool shouldRepaint(covariant CustomPainter old)=>false;
}
class AccentArcs extends StatelessWidget {
  const AccentArcs({super.key});
  @override Widget build(BuildContext c) => Row(children:[
    for (final col in [MsColors.red,MsColors.yellow,MsColors.green])
      Expanded(child: Container(height:4,color:col))]);
}

/// Approved sweeping yellow/red/green arcs (login, call).
class MsArcs extends StatelessWidget {
  final double height; const MsArcs({super.key,this.height=54});
  @override Widget build(BuildContext c)=>CustomPaint(
    size:Size(double.infinity,height),painter:_MsArcsPainter());
}
class _MsArcsPainter extends CustomPainter {
  @override void paint(Canvas canvas,Size size){
    final cols=[MsColors.yellow,MsColors.red,MsColors.green];
    for(var i=0;i<3;i++){
      final paint=Paint()..color=cols[i]..style=PaintingStyle.stroke
        ..strokeWidth=3.4..strokeCap=StrokeCap.round;
      final y=size.height*(0.92-0.16*i);
      canvas.drawPath(Path()..moveTo(-12,size.height+4)
        ..quadraticBezierTo(size.width*(0.34+0.10*i),y-size.height*0.72,
          size.width+12,y),paint);
    }
  }
  @override bool shouldRepaint(covariant CustomPainter old)=>false;
}

/// Approved premium card: white, hairline warm border, layered soft
/// shadow, 20px radius. Basic flat Material cards are not approved.
BoxDecoration msCardDecoration(BuildContext c,{double radius=16,Color? color}) {
  final dark=Theme.of(c).brightness==Brightness.dark;
  return BoxDecoration(
    color: color ?? (dark?const Color(0xFF171717):Colors.white),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: dark?const Color(0xFF2A2A2A):MsColors.line),
    boxShadow: dark?const[]:const[
      BoxShadow(color:Color(0x0A000000),blurRadius:16,offset:Offset(0,6)),
      BoxShadow(color:Color(0x06000000),blurRadius:6,offset:Offset(0,2)),
    ]);
}
class MsCard extends StatelessWidget {
  final Widget child; final EdgeInsetsGeometry padding; final double radius;
  const MsCard({super.key,required this.child,this.padding=const EdgeInsets.all(12),this.radius=16});
  // Material ancestor inside the decorated card so ListTile ink
  // splashes paint visibly (Flutter asserts otherwise) and clip
  // to the card radius. Visual design unchanged.
  @override Widget build(BuildContext c)=>Container(
    decoration:msCardDecoration(c,radius:radius),
    child:Material(type:MaterialType.transparency,
      borderRadius:BorderRadius.circular(radius),
      clipBehavior:Clip.antiAlias,
      child:Padding(padding:padding,child:child)));
}

/// Approved Login background stripes: pale yellow wash top-left,
/// red/green corner arcs with dots, sweeping arcs at the bottom
/// are drawn by MsArcs in the form itself.
class MsLoginStripes extends StatelessWidget {
  const MsLoginStripes({super.key});
  @override Widget build(BuildContext c)=>const Positioned.fill(
    child:CustomPaint(painter:_LoginStripesPainter()));
}
class _LoginStripesPainter extends CustomPainter {
  const _LoginStripesPainter();
  @override void paint(Canvas canvas,Size size){
    void arc(Color col,Rect rect,double start,double sweep,double w){
      canvas.drawArc(rect,start,sweep,false,Paint()..color=col
        ..style=PaintingStyle.stroke..strokeWidth=w
        ..strokeCap=StrokeCap.round);
    }
    void dot(Color col,Offset o,double r)=>
      canvas.drawCircle(o,r,Paint()..color=col);
    // top-left pale yellow sweep + dot
    arc(const Color(0xFFFFE9A8),
      Rect.fromCircle(center:Offset(-size.width*0.18,size.height*0.10),
        radius:size.width*0.52),-0.5,1.5,16);
    dot(const Color(0xFFFFE9A8),Offset(size.width*0.10,size.height*0.16),5);
    // top-right red and green arcs + green dot
    arc(MsColors.red.withValues(alpha:0.75),
      Rect.fromCircle(center:Offset(size.width*1.02,size.height*0.02),
        radius:size.width*0.30),1.65,1.15,3.4);
    arc(MsColors.green.withValues(alpha:0.75),
      Rect.fromCircle(center:Offset(size.width*1.06,size.height*0.10),
        radius:size.width*0.30),1.9,0.95,3.4);
    dot(MsColors.green,Offset(size.width*0.86,size.height*0.055),5);
    // bottom-left red arc + green dot, pale wash bottom corners
    arc(MsColors.red.withValues(alpha:0.65),
      Rect.fromCircle(center:Offset(-size.width*0.22,size.height*0.86),
        radius:size.width*0.42),-0.85,1.25,3.2);
    dot(MsColors.green,Offset(size.width*0.07,size.height*0.71),5);
    canvas.drawCircle(Offset(-size.width*0.10,size.height*1.02),
      size.width*0.42,Paint()..color=const Color(0x1AFFC531));
    canvas.drawCircle(Offset(size.width*1.08,size.height*1.04),
      size.width*0.44,Paint()..color=const Color(0x1A22C55E));
    dot(const Color(0xFFFFD968),Offset(size.width*0.94,size.height*0.84),6);
  }
  @override bool shouldRepaint(covariant CustomPainter old)=>false;
}
