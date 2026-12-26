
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
  Widget item(IconData icon,String label,VoidCallback onTap,{Color? color})=>ListTile(
    leading:Container(width:38,height:38,decoration:BoxDecoration(
      color:(color??MsColors.yellow).withValues(alpha:0.22),borderRadius:BorderRadius.circular(11)),
      child:Icon(icon,color:MsColors.black,size:20)),
    title:Text(label,style:const TextStyle(fontWeight:FontWeight.w700)),
    trailing:const Icon(Icons.chevron_right,color:MsColors.muted),onTap:onTap);

  Widget buildDrawer(BuildContext c)=>Drawer(child:SafeArea(child:ListView(children:[
    Padding(padding:const EdgeInsets.fromLTRB(20,18,20,8),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        const MsLogo(),const SizedBox(height:6),
        const Text('Learn - Connect - Grow',style:TextStyle(color:MsColors.muted)),
        const SizedBox(height:12),const AccentArcs(),
      ])),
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
    item(Icons.emoji_events_outlined,'Weekly Giveaway',()=>go(const GenericListScreen(
      title:'Weekly Giveaway',path:'/api/giveaway',listKey:'board',emptyText:'Giveaway starts at launch.')),color:MsColors.red),
    item(Icons.settings_outlined,'Settings',()=>go(SettingsScreen(onSignedOut:widget.onSignedOut))),
    Padding(padding:const EdgeInsets.fromLTRB(20,10,20,4),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Theme',style:TextStyle(fontWeight:FontWeight.w700)),const SizedBox(height:8),
        Wrap(spacing:8,children:[
          for(final t in ['dark','light','auto','system'])
            ChoiceChip(label:Text(t[0].toUpperCase()+t.substring(1)),
              selected:AppSettings.instance.themeChoice==t,
              onSelected:(_) async {
                AppSettings.instance.themeChoice=t;
                await AppSettings.instance.save();
                if(mounted) setState((){});
              }),
        ]),
      ])),
    item(Icons.shield_outlined,'Community Standards',()=>go(const CommunityStandardsScreen()),color:MsColors.green),
    const Padding(padding:EdgeInsets.all(20),
      child:Text('MiddleSchools - Built for students. Built for the future.',
        style:TextStyle(color:MsColors.muted,fontSize:12))),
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
  @override void initState(){ super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try{ await KeyService.instance.ensureLocal(); }catch(_){}
      try{ await Outbox.flush(); }catch(_){}
      try{ await PushCalls.init(); }catch(_){}
      if(mounted) PushCalls.startIncomingPoll(context);
    });
  }
  @override void dispose(){ PushCalls.stop(); super.dispose(); }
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
        onDestinationSelected:(v)=>setState(()=>index=v),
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
