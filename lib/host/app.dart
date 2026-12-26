
import 'package:flutter/material.dart';
import 'api_client.dart';
import 'theme.dart';
import 'widgets.dart';
import 'push_calls.dart';
import 'offline.dart';
import 'crypto_keys.dart';
import '../features/auth/login_screen.dart';
import '../features/chats/chats_screen.dart';
import '../features/class/class_screen.dart';
import '../features/create_post/create_post_screen.dart';
import '../features/home/home_screen.dart';
import '../features/menu/menu_screens.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/school/school_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/settings_screen.dart';

class MiddleSchoolsApp extends StatefulWidget {
  const MiddleSchoolsApp({super.key});
  @override State<MiddleSchoolsApp> createState()=>_MiddleSchoolsAppState();
}
class _MiddleSchoolsAppState extends State<MiddleSchoolsApp> {
  bool ready=false;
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
    leading:Container(width:38,height:38,decoration:BoxDecoration(
      color:(color??MsColors.yellow).withValues(alpha:0.25),borderRadius:BorderRadius.circular(11)),
      child:Icon(icon,color:MsColors.black,size:20)),
    title:Text(label,style:const TextStyle(fontWeight:FontWeight.w700)),
    trailing:Row(mainAxisSize:MainAxisSize.min,children:[
      if(isNew) Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
        decoration:BoxDecoration(color:MsColors.red,borderRadius:BorderRadius.circular(10)),
        child:const Text('NEW',style:TextStyle(color:Colors.white,fontSize:10,fontWeight:FontWeight.w800))),
      const Icon(Icons.chevron_right,color:MsColors.muted)]),onTap:onTap);

  Widget buildDrawer(BuildContext c)=>Drawer(child:SafeArea(child:ListView(children:[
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
          IconButton(icon:const Icon(Icons.close),tooltip:'Close menu',
            onPressed:()=>Navigator.of(c).pop()),
        ])),
    ]),
    heading('COMMUNITY'),
    item(Icons.school_outlined,'School Community',()=>goTab(1)),
    item(Icons.groups_outlined,'Class Community',()=>goTab(2),color:MsColors.green),
    heading('CONNECT'),
    item(Icons.explore_outlined,'Discover Students',()=>go(const SearchScreen()),color:MsColors.red),
    item(Icons.groups_outlined,'Groups and Clubs',()=>go(const ClubsScreen())),
    heading('SCHOOL LIFE'),
    item(Icons.menu_book_outlined,'My Classes',()=>go(const MyClassesScreen()),color:MsColors.green),
    item(Icons.library_books_outlined,'Notes Library',()=>go(const NotesScreen())),
    item(Icons.event_outlined,'School Events',()=>go(const EventsScreen()),color:MsColors.red),
    heading('ACCOUNT'),
    item(Icons.bookmark_outline,'Saved and Study Library',()=>go(const GenericListScreen(
      title:'Saved and Study Library',path:'/api/saved',listKey:'posts',emptyText:'No saved posts yet.'))),
    item(Icons.person_add_alt_outlined,'Invite Friends',()=>go(const InviteScreen()),color:MsColors.green),
    item(Icons.card_giftcard_outlined,'Weekly Giveaway',()=>go(const GenericListScreen(
      title:'Weekly Giveaway',path:'/api/giveaway',listKey:'board',emptyText:'Giveaway starts at launch.')),color:MsColors.red,isNew:true),
    item(Icons.settings_outlined,'Settings',()=>go(SettingsScreen(onSignedOut:widget.onSignedOut))),
    ListTile(dense:true,
      leading:Container(width:38,height:38,decoration:BoxDecoration(
        color:MsColors.grey,borderRadius:BorderRadius.circular(11)),
        child:Icon(AppSettings.instance.themeChoice=='dark'?Icons.dark_mode_outlined
          :AppSettings.instance.themeChoice=='light'?Icons.light_mode_outlined
          :Icons.brightness_auto_outlined,color:MsColors.black,size:20)),
      title:const Text('Theme',style:TextStyle(fontWeight:FontWeight.w700)),
      trailing:const Icon(Icons.chevron_right,color:MsColors.muted),
      onTap:() async { await AppSettings.instance.cycleTheme(); if(mounted) setState((){}); }),
    item(Icons.shield_outlined,'Community Standards',()=>go(const CommunityStandardsScreen()),color:MsColors.green),
    Padding(padding:const EdgeInsets.fromLTRB(20,18,20,20),child:Row(children:[
      ClipRRect(borderRadius:BorderRadius.circular(7),
        child:Image.asset('assets/icon/icon-512.png',width:30,height:30,fit:BoxFit.cover)),
      const SizedBox(width:9),
      const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('MiddleSchools',style:TextStyle(fontWeight:FontWeight.w800,fontSize:12)),
        Text('v0.3.6',style:TextStyle(color:MsColors.muted,fontSize:11)),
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
  @override void initState(){ super.initState();
    shellTab.addListener(_onShellTab);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try{ await KeyService.instance.ensureLocal(); }catch(_){}
      try{ await Outbox.flush(); }catch(_){}
      try{ await PushCalls.init(); }catch(_){}
      if(mounted) PushCalls.startIncomingPoll(context);
    });
  }
  @override void dispose(){ shellTab.removeListener(_onShellTab); PushCalls.stop(); super.dispose(); }
  @override Widget build(BuildContext c)=>PopScope(
    canPop:false,onPopInvokedWithResult:(didPop,result)=>handleRootBack(didPop),
    child:Scaffold(
      key:scaffoldKey,
      drawer: onProfile ? buildDrawer(c) : null,
      appBar:AppBar(
        leading: onProfile
          ? IconButton(icon:const Icon(Icons.menu),tooltip:'Side menu',
              onPressed:()=>scaffoldKey.currentState?.openDrawer())
          : null,
        automaticallyImplyLeading:false,
        title:const MsLogo(),
        actions:[
          IconButton(icon:const Icon(Icons.search),
            onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>const SearchScreen()))),
          IconButton(icon:const Icon(Icons.notifications_none),
            onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>const NotificationsScreen()))),
        ],
        bottom:const PreferredSize(preferredSize:Size.fromHeight(4),child:AccentArcs()),
      ),
      body:IndexedStack(index:index,children:pages),
      floatingActionButton:index==0?FloatingActionButton(
        backgroundColor:MsColors.black,foregroundColor:Colors.white,
        onPressed:() async {
          await Navigator.push(c,MaterialPageRoute(builder:(_)=>const CreatePostScreen()));
          setState(()=>index=0);
        },child:const Icon(Icons.add)):null,
      bottomNavigationBar:NavigationBar(
        selectedIndex:index,
        onDestinationSelected:(v){ shellTab.value=v; setState(()=>index=v); },
        destinations:const [
          NavigationDestination(icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home),label:'Home'),
          NavigationDestination(icon:Icon(Icons.school_outlined),selectedIcon:Icon(Icons.school),label:'School'),
          NavigationDestination(icon:Icon(Icons.groups_outlined),selectedIcon:Icon(Icons.groups),label:'Class'),
          NavigationDestination(icon:Icon(Icons.chat_bubble_outline),selectedIcon:Icon(Icons.chat_bubble),label:'Chats'),
          NavigationDestination(icon:Icon(Icons.person_outline),selectedIcon:Icon(Icons.person),label:'Profile'),
        ],
      ),
    ));
}

class _DrawerSwoosh extends CustomPainter {
  @override void paint(Canvas canvas,Size size){
    canvas.drawPath(Path()..moveTo(0,0)..lineTo(size.width*0.72,0)
      ..quadraticBezierTo(size.width*0.42,size.height*0.55,0,size.height)..close(),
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
