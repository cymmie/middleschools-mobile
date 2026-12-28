
import 'package:flutter/material.dart';
import 'expo_icons.dart';
import 'api_client.dart';
import 'theme.dart';
import 'widgets.dart';
import 'push_calls.dart';
import 'offline.dart';
import 'crypto_keys.dart';
import '../features/auth/confirm_email_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/chats/chats_screen.dart';
import '../features/class/class_screen.dart';
import '../features/create_post/create_post_screen.dart';
import '../features/home/home_screen.dart';
import '../features/menu/menu_screens.dart';
import '../features/giveaway/giveaway_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/school/school_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/friends/friends_screen.dart';

class MiddleSchoolsApp extends StatefulWidget {
  const MiddleSchoolsApp({super.key});
  @override State<MiddleSchoolsApp> createState()=>_MiddleSchoolsAppState();
}
class _MiddleSchoolsAppState extends State<MiddleSchoolsApp> {
  bool ready=false;
  final navigatorKey=GlobalKey<NavigatorState>();
  @override void initState(){
    super.initState();
    AppSettings.instance.addListener(_rebuild);
    _boot();
  }
  void _rebuild(){ if(mounted) setState((){}); }
  Future<void> _boot() async {
    await AppSettings.instance.restore();
    await ApiClient.instance.restore();
    if(ApiClient.instance.signedIn){
      try{ await ApiClient.instance.refreshMe(); }catch(_){}
    }
    if(mounted) setState(()=>ready=true);
  }
  @override Widget build(BuildContext c)=>MaterialApp(
    navigatorKey:navigatorKey,
    title:'MiddleSchools',debugShowCheckedModeBanner:false,
    theme:msTheme(Brightness.light),darkTheme:msTheme(Brightness.dark),
    themeMode:AppSettings.instance.themeMode,
    home: !ready
      ? const Scaffold(body:Center(child:CircularProgressIndicator(color:MsColors.black)))
      : ApiClient.instance.signedIn
        ? HostShell(onSignedOut:()=>setState((){}))
        : LoginScreen(onSignedIn:()=>setState((){})),
  );
}

/// Approved navigation: Home, School, Class, Chats, Profile.
/// Friends inside Profile. Side menu ONLY on Profile.
class HostShell extends StatefulWidget {
  final VoidCallback onSignedOut;
  const HostShell({super.key,required this.onSignedOut});
  @override State<HostShell> createState()=>_HostShellState();
}
class _HostShellState extends State<HostShell> {
  int index=0; DateTime? lastRootBack;
  final scaffoldKey=GlobalKey<ScaffoldState>();
  final pages=const [HomeScreen(),SchoolScreen(),ClassScreen(),ChatsScreen(),ProfileScreen()];
  bool get onProfile=>index==4;

  void go(Widget screen){
    Navigator.of(context).pop();
    Navigator.of(context).push(MaterialPageRoute(builder:(_)=>screen));
  }
  void goTab(int i){ Navigator.of(context).pop(); setState(()=>index=i); }
  Widget heading(String t)=>Padding(padding:const EdgeInsets.fromLTRB(20,18,20,6),
    child:Text(t,style:const TextStyle(color:MsColors.muted,fontSize:12,fontWeight:FontWeight.w800,letterSpacing:1.2)));
  Widget item(IconData icon,String label,VoidCallback onTap,{Color? color,bool isNew=false})=>ListTile(
    dense:true,visualDensity:VisualDensity.compact,
    leading:Container(width:42,height:42,decoration:BoxDecoration(
      color:(color??MsColors.yellow).withValues(alpha:0.22),borderRadius:BorderRadius.circular(13)),
      child:Icon(icon,color:MsColors.black,size:21)),
    title:Text(label,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:15)),
    trailing:Row(mainAxisSize:MainAxisSize.min,children:[
      if(isNew) Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
        decoration:BoxDecoration(color:MsColors.red,borderRadius:BorderRadius.circular(10)),
        child:const Text('NEW',style:TextStyle(color:Colors.white,fontSize:10,fontWeight:FontWeight.w800))),
      const Icon(ExpoIcons.chevron_right,color:MsColors.muted)]),onTap:onTap);

  Widget buildDrawer(BuildContext c)=>Drawer(width:MediaQuery.of(c).size.width*0.86,child:SafeArea(child:ListView(children:[
    Stack(children:[
      Positioned.fill(child:CustomPaint(painter:_DrawerSwoosh())),
      Padding(padding:const EdgeInsets.fromLTRB(20,18,12,14),child:Row(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          ClipRRect(borderRadius:BorderRadius.circular(14),
            child:Image.asset('assets/icon/icon-512.png',width:56,height:56,fit:BoxFit.cover)),
          const SizedBox(width:12),
          const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('MiddleSchools',style:TextStyle(fontSize:24,fontWeight:FontWeight.w900)),
            SizedBox(height:3),
            Text('Learn  •  Connect  •  Grow',style:TextStyle(color:MsColors.muted,fontSize:13)),
          ])),
          IconButton(icon:const Icon(ExpoIcons.close),tooltip:'Close menu',
            onPressed:()=>Navigator.of(c).pop()),
        ])),
    ]),
    heading('COMMUNITY'),
    item(ExpoIcons.school_outlined,'School Community',()=>goTab(1)),
    item(ExpoIcons.groups_outlined,'Class Community',()=>goTab(2),color:MsColors.green),
    heading('CONNECT'),
    item(ExpoIcons.explore_outlined,'Discover Students',()=>go(const SearchScreen()),color:MsColors.red),
    item(ExpoIcons.groups_outlined,'Groups and Clubs',()=>go(const ClubsScreen())),
    heading('SCHOOL LIFE'),
    item(ExpoIcons.menu_book_outlined,'My Classes',()=>go(const MyClassesScreen()),color:MsColors.green),
    item(ExpoIcons.library_books_outlined,'Notes Library',()=>go(const NotesScreen())),
    item(ExpoIcons.event_outlined,'School Events',()=>go(const EventsScreen()),color:MsColors.red),
    heading('ACCOUNT'),
    item(ExpoIcons.bookmark_outline,'Saved and Study Library',()=>go(const GenericListScreen(
      title:'Saved and Study Library',path:'/api/saved',listKey:'posts',emptyText:'No saved posts yet.'))),
    item(ExpoIcons.person_add_alt_outlined,'Invite Friends',()=>go(const InviteScreen()),color:MsColors.green),
    item(ExpoIcons.card_giftcard_outlined,'Weekly Giveaway',()=>go(const GiveawayScreen()),color:MsColors.red,isNew:true),
    item(ExpoIcons.settings_outlined,'Settings',()=>go(SettingsScreen(onSignedOut:widget.onSignedOut))),
    ListTile(dense:true,
      leading:Container(width:38,height:38,decoration:BoxDecoration(
        color:MsColors.grey,borderRadius:BorderRadius.circular(11)),
        child:Icon(AppSettings.instance.themeChoice=='dark'?ExpoIcons.dark_mode_outlined
          :AppSettings.instance.themeChoice=='light'?ExpoIcons.light_mode_outlined
          :ExpoIcons.brightness_auto_outlined,color:MsColors.black,size:20)),
      title:const Text('Theme',style:TextStyle(fontWeight:FontWeight.w700)),
      trailing:const Icon(ExpoIcons.chevron_right,color:MsColors.muted),
      onTap:() async { await AppSettings.instance.cycleTheme(); if(mounted) setState((){}); }),
    item(ExpoIcons.shield_outlined,'Community Standards',()=>go(const CommunityStandardsScreen()),color:MsColors.green),
    Padding(padding:const EdgeInsets.fromLTRB(20,18,20,20),child:Row(children:[
      ClipRRect(borderRadius:BorderRadius.circular(7),
        child:Image.asset('assets/icon/icon-512.png',width:30,height:30,fit:BoxFit.cover)),
      const SizedBox(width:9),
      const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('MiddleSchools',style:TextStyle(fontWeight:FontWeight.w800,fontSize:12)),
        Text('v0.3.33',style:TextStyle(color:MsColors.muted,fontSize:11)),
      ]),
      const Spacer(),
      for(final col in [MsColors.yellow,MsColors.red,MsColors.green])
        Container(width:7,height:7,margin:const EdgeInsets.only(left:4),
          decoration:BoxDecoration(color:col,shape:BoxShape.circle)),
    ])),
  ])));

  void handleRootBack(bool didPop){
    if(didPop) return;
    if(scaffoldKey.currentState?.isDrawerOpen ?? false){
      Navigator.of(context).pop(); return;
    }
    if(index!=0){ setState(()=>index=0); return; }
    final now=DateTime.now();
    if(lastRootBack!=null && now.difference(lastRootBack!)<const Duration(seconds:2)){
      Navigator.of(context).pop(); return;
    }
    lastRootBack=now;
    snack(context,'Press back again to exit');
  }
  void _onShellTab(){ if(mounted) setState(()=>index=shellTab.value); }
  void _onOpenNotifications(){ if(mounted) Navigator.push(context,MaterialPageRoute(builder:(_)=>const NotificationsScreen())); }
  @override void initState(){ super.initState();
    shellTab.addListener(_onShellTab);
    PushCalls.openNotifications.addListener(_onOpenNotifications);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try{ await KeyService.instance.loadLocal(); }catch(_){}
      try{ await Outbox.flush(); }catch(_){}
      try{ await PushCalls.init(); }catch(_){}
      if(mounted) PushCalls.startIncomingPoll(context);
    });
  }
  @override void dispose(){ shellTab.removeListener(_onShellTab); PushCalls.openNotifications.removeListener(_onOpenNotifications); PushCalls.stop(); super.dispose(); }
  @override Widget build(BuildContext c)=>PopScope(
    canPop:false,onPopInvokedWithResult:(didPop,result)=>handleRootBack(didPop),
    child:Scaffold(
      key:scaffoldKey,
      drawer: onProfile ? buildDrawer(c) : null,
      appBar:AppBar(
        automaticallyImplyLeading:false,titleSpacing:16,toolbarHeight:62,
        title:const MsLogo(),
        actions:[
          if(onProfile)
            Padding(padding:const EdgeInsets.only(right:14),child:Material(
              color:MsColors.black,borderRadius:BorderRadius.circular(12),
              child:IconButton(icon:const Icon(ExpoIcons.menu,color:Colors.white),
                tooltip:'Side menu',
                onPressed:()=>scaffoldKey.currentState?.openDrawer())))
          else ...[
            if(index==0) ...[MsIconButton(icon:ExpoIcons.search_rounded,
              onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>const SearchScreen()))),
              const SizedBox(width:10)],
            MsBellButton(onTap:()=>Navigator.push(c,MaterialPageRoute(
              builder:(_)=>const NotificationsScreen()))),
            const SizedBox(width:14),
            if(index>=2) Padding(padding:const EdgeInsets.only(right:16),
              child:MsAvatar(name:ApiClient.instance.myName,
                imageUrl:ApiClient.instance.userMedia(ApiClient.instance.user,'avatar'),radius:18)),
          ],
        ],
      ),
      body:Column(children:[
        if(ApiClient.instance.emailConfirmationRequired)
          Material(color:const Color(0xFFFFF0C2),child:InkWell(
            onTap:() async {
              await Navigator.push(c,MaterialPageRoute(
                builder:(_)=>ConfirmEmailScreen(
                  email:ApiClient.instance.myEmail)));
              try{ await ApiClient.instance.refreshMe(); }catch(_){}
              if(mounted) setState((){});
            },
            child:Padding(padding:const EdgeInsets.fromLTRB(16,10,16,10),
              child:Row(children:[
                const Icon(ExpoIcons.mail_outline,size:20),
                const SizedBox(width:10),
                const Expanded(child:Text(
                  'Confirm your email to finish setting up your account.',
                  style:TextStyle(fontWeight:FontWeight.w700,fontSize:13.5))),
                const Text('Confirm',style:TextStyle(
                  fontWeight:FontWeight.w900,fontSize:13.5)),
                const Icon(ExpoIcons.chevron_right,size:18),
              ])))),
        Expanded(child:IndexedStack(index:index,children:[
          // Hidden tabs keep their state but their tickers stop,
          // so video surfaces there pause and dispose instead of
          // buffering invisibly (visible-only playback).
          for(var i=0;i<pages.length;i++)
            TickerMode(enabled:index==i,child:pages[i]),
        ])),
      ]),
      bottomNavigationBar:MsBottomNav(selected:index,onTap:(v){shellTab.value=v;setState(()=>index=v);}),
    ));
}

class _DrawerSwoosh extends CustomPainter {
  @override void paint(Canvas canvas,Size size){
    canvas.drawPath(Path()..moveTo(0,0)..lineTo(size.width*0.34,0)
      ..quadraticBezierTo(size.width*0.18,size.height*0.4,0,size.height*0.55)..close(),
      Paint()..color=MsColors.black);
    canvas.drawPath(Path()..moveTo(0,size.height)
      ..quadraticBezierTo(size.width*0.42,size.height*0.55,size.width*0.72,0)
      ..lineTo(size.width*0.80,0)
      ..quadraticBezierTo(size.width*0.50,size.height*0.62,0,size.height)..close(),
      Paint()..color=MsColors.yellow);
    canvas.drawPath(Path()..moveTo(size.width*0.72,0)..lineTo(size.width*0.92,0)
      ..quadraticBezierTo(size.width*0.62,size.height*0.45,size.width*0.80,0)..close(),
      Paint()..color=MsColors.red);
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate)=>false;
}
