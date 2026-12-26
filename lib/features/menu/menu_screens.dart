
import 'dart:convert';
import '../../host/expo_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:android_intent_plus/android_intent.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../post/post_card.dart';
import '../notifications/notifications_screen.dart';


/// Premium helpers shared by the approved menu sections: soft-shadow
/// cards, illustrated-feel coloured icon tiles, confetti dots and
/// pill filters, exactly the approved design system.
Widget _bell(BuildContext c)=>MsBellButton(onTap:()=>Navigator.push(c,
  MaterialPageRoute(builder:(_)=>const NotificationsScreen())));
Widget _confetti()=>Row(mainAxisSize:MainAxisSize.min,children:[
  Transform.rotate(angle:-0.7,child:Container(width:26,height:11,
    decoration:BoxDecoration(color:MsColors.yellow,borderRadius:BorderRadius.circular(6)))),
  const SizedBox(width:7),
  Column(mainAxisSize:MainAxisSize.min,children:[
    Container(width:13,height:13,decoration:const BoxDecoration(
      color:MsColors.red,shape:BoxShape.circle)),
    const SizedBox(height:5),
    Row(mainAxisSize:MainAxisSize.min,children:[
      Container(width:13,height:13,decoration:const BoxDecoration(
        color:MsColors.green,shape:BoxShape.circle)),
      const SizedBox(width:4),
      const Icon(ExpoIcons.add,color:MsColors.yellow,size:16),
    ]),
  ]),
]);
Widget _artTile(IconData icon,Color color,{double w=80,double h=70,double iconSize=40})=>
  Container(width:w,height:h,clipBehavior:Clip.antiAlias,
    decoration:BoxDecoration(
      gradient:LinearGradient(begin:Alignment.topLeft,
        end:Alignment.bottomRight,colors:[
          color.withValues(alpha:0.20),color.withValues(alpha:0.10)]),
      borderRadius:BorderRadius.circular(16)),
    child:Stack(children:[
      // orbit ring around the artwork, as approved Science Club
      Positioned.fill(child:CustomPaint(painter:_OrbitPainter(color))),
      Positioned(left:9,top:8,child:Container(width:7,height:7,
        decoration:const BoxDecoration(color:MsColors.green,shape:BoxShape.circle))),
      Positioned(right:10,top:10,child:Container(width:6,height:6,
        decoration:const BoxDecoration(color:MsColors.green,shape:BoxShape.circle))),
      Positioned(right:8,bottom:8,child:Icon(ExpoIcons.eco_outlined,
        size:16,color:MsColors.green)),
      Positioned(left:10,bottom:8,child:Container(width:30,height:5,
        decoration:BoxDecoration(color:color,borderRadius:BorderRadius.circular(3)))),
      Center(child:Icon(icon,size:iconSize,color:MsColors.black)),
    ]));
class _OrbitPainter extends CustomPainter {
  final Color color; const _OrbitPainter(this.color);
  @override void paint(Canvas canvas,Size size){
    final paint=Paint()..color=MsColors.black.withValues(alpha:0.55)
      ..style=PaintingStyle.stroke..strokeWidth=1.6;
    canvas.save();
    canvas.translate(size.width/2,size.height/2);
    canvas.rotate(-0.42);
    canvas.drawOval(Rect.fromCenter(center:Offset.zero,
      width:size.width*0.92,height:size.height*0.52),paint);
    canvas.restore();
    canvas.drawCircle(Offset(size.width*0.84,size.height*0.24),3.4,
      Paint()..color=color);
  }
  @override bool shouldRepaint(covariant CustomPainter old)=>false;
}
/// Compact book tile for the approved ~72px Notes rows.
Widget _bookTile(Color color,IconData icon)=>Container(width:64,height:72,
  clipBehavior:Clip.antiAlias,
  decoration:BoxDecoration(color:color.withValues(alpha:0.16),
    borderRadius:BorderRadius.circular(16)),
  child:Stack(alignment:Alignment.center,children:[
    Positioned(right:-10,top:-12,child:Container(width:32,height:32,
      decoration:BoxDecoration(color:color.withValues(alpha:0.28),shape:BoxShape.circle))),
    Container(width:42,height:56,
      decoration:BoxDecoration(color:color,borderRadius:BorderRadius.circular(5),
        boxShadow:const[BoxShadow(color:Color(0x22000000),blurRadius:6,offset:Offset(0,3))]),
      child:Stack(children:[
        Positioned(left:3,top:0,bottom:0,child:Container(width:2,
          color:Colors.white.withValues(alpha:0.55))),
        Positioned(right:5,top:0,child:Container(width:6,height:12,
          color:color==MsColors.black?MsColors.yellow:MsColors.black)),
        Center(child:Icon(icon,size:17,
          color:color==MsColors.yellow?MsColors.black:Colors.white)),
      ])),
  ]));
Widget _filterChip(BuildContext c,String label,bool selected,Color dot,VoidCallback onTap,{bool expand=false}){
  final dark=Theme.of(c).brightness==Brightness.dark;
  return Padding(padding:EdgeInsets.only(right:expand?6:8),child:InkWell(
    onTap:onTap,borderRadius:BorderRadius.circular(14),
    child:Container(alignment:expand?Alignment.center:null,padding:EdgeInsets.symmetric(horizontal:expand?4:11,vertical:9),
      decoration:selected
        ? BoxDecoration(color:MsColors.black,borderRadius:BorderRadius.circular(14),
            boxShadow:const[BoxShadow(color:Color(0x26000000),blurRadius:12,offset:Offset(0,5))])
        : msCardDecoration(c,radius:14),
      child:Row(mainAxisSize:MainAxisSize.min,children:[
        Container(width:7,height:7,decoration:BoxDecoration(
          color:selected?MsColors.yellow:dot,shape:BoxShape.circle)),
        const SizedBox(width:5),
        Flexible(child:Text(label,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:FontWeight.w800,fontSize:expand?12:13,
          color:selected?Colors.white:(dark?Colors.white:MsColors.black)))),
      ]))));
}
Widget _searchBox(BuildContext c,String hint,Widget suffix,
    ValueChanged<String> onChanged)=>Container(
  decoration:msCardDecoration(c,radius:16),
  child:TextField(onChanged:onChanged,textInputAction:TextInputAction.search,
    decoration:InputDecoration(hintText:hint,
      prefixIcon:const Icon(ExpoIcons.search,size:24),
      suffixIcon:suffix,filled:false,
      contentPadding:const EdgeInsets.symmetric(horizontal:6,vertical:19),
      border:InputBorder.none,enabledBorder:InputBorder.none,
      focusedBorder:InputBorder.none)));
Widget _sectionTitle(String text)=>Builder(builder:(c)=>Column(
  crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(text,maxLines:1,style:TextStyle(fontSize:30,fontWeight:FontWeight.w900,
      letterSpacing:-1.1,height:1.05,
      color:Theme.of(c).brightness==Brightness.dark?Colors.white:MsColors.black)),
    Container(width:54,height:5,margin:const EdgeInsets.only(top:5),
      decoration:BoxDecoration(color:MsColors.yellow,
        borderRadius:BorderRadius.circular(3))),
  ]));

class GenericListScreen extends StatefulWidget {
  final String title; final String path; final String listKey;
  final String emptyText;
  const GenericListScreen({super.key,required this.title,required this.path,
    required this.listKey,this.emptyText='Nothing here yet.'});
  @override State<GenericListScreen> createState()=>_GenericListScreenState();
}
class _GenericListScreenState extends State<GenericListScreen> {
  List<dynamic> items=[]; bool loading=true; String? error; Map<String,dynamic> raw={};
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{ final r=await ApiClient.instance.getJson(widget.path);
      raw=Map<String,dynamic>.from(r as Map);
      items=(raw[widget.listKey] as List?)??[];
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  @override Widget build(BuildContext c)=>Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:4),
    body:SafeArea(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,12,16,4),
        child:MsSectionHeader(action:_bell(c))),
      Padding(padding:const EdgeInsets.fromLTRB(16,10,16,6),
        child:Row(children:[
          InkWell(onTap:()=>Navigator.maybePop(c),customBorder:const CircleBorder(),
            child:Container(width:44,height:44,decoration:msCardDecoration(c,radius:22),
              child:const Icon(ExpoIcons.arrow_back_ios_new,size:19))),
          const SizedBox(width:13),
          Expanded(child:_sectionTitle(widget.title)),
          _confetti(),
        ])),
      Expanded(child:loading||error!=null||items.isEmpty
        ? LoadState(loading:loading,error:error,onRetry:load,empty:items.isEmpty,emptyText:widget.emptyText)
        : RefreshIndicator(onRefresh:load,child:ListView(
            padding:const EdgeInsets.fromLTRB(16,12,16,24),children:[
            for(final e in items) ...[
              if(e is Map && e['text']!=null && (e['author']!=null||e['name']!=null))
                PostCard(post:Map<String,dynamic>.from(e),onChanged:load)
              else if(e is Map)
                MsCard(padding:const EdgeInsets.all(14),child:Row(children:[
                  MsAvatar(name:'${e['name'] ?? e['title'] ?? widget.title}',
                    imageUrl:'${e['avatar'] ?? e['image'] ?? ''}',radius:26),
                  const SizedBox(width:13),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text('${e['name'] ?? e['title'] ?? ''}',
                      style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
                    Text([e['description'],e['school'],e['note'],e['points']!=null?'${e['points']} points':null,
                      e['members']!=null?'${e['members']} members':null]
                      .where((x)=>x!=null && '$x'.isNotEmpty && '$x'!='null').join(' - '),
                      style:const TextStyle(color:MsColors.muted,fontSize:13,height:1.35)),
                  ])),
                  if(e['rank']!=null) Text('#${e['rank']}',
                    style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17)),
                ]))
              else MsCard(child:Text('$e')),
              const SizedBox(height:12),
            ]]))),
    ])));
}

class ClubsScreen extends StatefulWidget {
  const ClubsScreen({super.key});
  @override State<ClubsScreen> createState()=>_ClubsScreenState();
}
class _ClubsScreenState extends State<ClubsScreen> {
  List<dynamic> clubs=[]; bool loading=true; String? error;
  String query=''; String filter='All';
  static const filters=['All','Academic','Sports','Arts','Music'];
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{ final r=await ApiClient.instance.getJson('/api/clubs');
      clubs=((r as Map)['clubs'] as List?)??[];
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  String categoryOf(String name){
    final n=name.toLowerCase();
    if(RegExp(r'football|sport|athletic|basketball|volleyball').hasMatch(n)) return 'Sports';
    if(RegExp(r'drama|art|cultural|dance|press|debate').hasMatch(n)) return 'Arts';
    if(RegExp(r'choir|music|band').hasMatch(n)) return 'Music';
    return 'Academic';
  }
  (IconData,Color) iconOf(String name){
    final n=name.toLowerCase();
    if(n.contains('science')) return (ExpoIcons.flask,MsColors.yellow);
    if(n.contains('press')) return (ExpoIcons.newspaper_outlined,MsColors.red);
    if(n.contains('drama')) return (ExpoIcons.drama_masks,MsColors.green);
    if(n.contains('football')||n.contains('sport')) return (ExpoIcons.football,MsColors.yellow);
    if(n.contains('debate')) return (ExpoIcons.chatbubbles,MsColors.red);
    if(n.contains('cultural')) return (ExpoIcons.celebration_outlined,MsColors.green);
    if(n.contains('choir')||n.contains('music')) return (ExpoIcons.musical_notes,MsColors.red);
    if(n.contains('jets')||n.contains('tech')||n.contains('coding')) return (ExpoIcons.settings,MsColors.yellow);
    return (ExpoIcons.groups_outlined,MsColors.green);
  }
  @override Widget build(BuildContext c){
    final shown=[for(final raw in clubs) if(raw is Map)
      Map<String,dynamic>.from(raw)].where((club){
        final name='${club['name'] ?? ''}';
        return (filter=='All'||categoryOf(name)==filter)
          && name.toLowerCase().contains(query.toLowerCase());
      }).toList();
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:1),
      body:SafeArea(child:RefreshIndicator(onRefresh:load,
        child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,24),children:[
        MsSectionHeader(spiral:true,action:_bell(c)),
        const SizedBox(height:16),
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(child:_sectionTitle('Clubs and Societies')),
          Padding(padding:const EdgeInsets.only(top:8),child:_confetti()),
        ]),
        const SizedBox(height:10),
        const Text('Find your people. Join a club today.',
          style:TextStyle(fontSize:16.5,fontWeight:FontWeight.w600)),
        const SizedBox(height:7),
        Row(children:[const Icon(ExpoIcons.circle,size:10,color:MsColors.green),
          const SizedBox(width:7),
          Text('${clubs.length} clubs',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:15)),
          const Text(' at your school',style:TextStyle(color:MsColors.muted,fontSize:15))]),
        const SizedBox(height:16),
        _searchBox(c,'Search clubs',
          Container(margin:const EdgeInsets.all(7),width:54,
            decoration:BoxDecoration(color:MsColors.black,borderRadius:BorderRadius.circular(12)),
            child:const Icon(ExpoIcons.tune,color:Colors.white,size:21)),
          (v)=>setState(()=>query=v)),
        const SizedBox(height:13),
        Row(children:[
          for(final f in filters) Expanded(flex:f=='Academic'?4:f=='All'?2:3,child:_filterChip(c,f,filter==f,
            f=='Sports'?MsColors.red:f=='Arts'?MsColors.yellow
              :f=='Music'?MsColors.black:MsColors.green,
            ()=>setState(()=>filter=f),expand:true)),
        ]),
        const SizedBox(height:16),
        if(loading||error!=null) LoadState(loading:loading,error:error,onRetry:load)
        else if(shown.isEmpty) const Padding(padding:EdgeInsets.all(32),
          child:Text('No clubs match yet.',textAlign:TextAlign.center,
            style:TextStyle(color:MsColors.muted)))
        else GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),
          gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount:2,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:0.66),
          itemCount:shown.length,
          itemBuilder:(_,i){
            final club=shown[i];
            final status='${club['my_status'] ?? ''}';
            final ic=iconOf('${club['name'] ?? ''}');
            return MsCard(padding:const EdgeInsets.all(13),child:
              Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                _artTile(ic.$1,ic.$2,w:96,h:78,iconSize:48),
                const SizedBox(height:11),
                Text('${club['name']}',maxLines:1,overflow:TextOverflow.ellipsis,
                  style:const TextStyle(fontSize:17.5,fontWeight:FontWeight.w900,letterSpacing:-0.3)),
                const SizedBox(height:2),
                Text('${club['description'] ?? ''}',maxLines:2,overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:MsColors.muted,fontSize:12.5,height:1.3)),
                const SizedBox(height:7),
                Row(children:[const Icon(ExpoIcons.people_alt_outlined,size:16),
                  const SizedBox(width:5),
                  Text('${club['members'] ?? 0} members',
                    style:const TextStyle(color:MsColors.muted,fontSize:13,fontWeight:FontWeight.w600))]),
                const Spacer(),
                SizedBox(width:double.infinity,height:44,child:
                  status=='approved'
                    ? Container(decoration:BoxDecoration(color:const Color(0xFFD9F2E2),
                          borderRadius:BorderRadius.circular(13)),
                        child:const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                          Icon(ExpoIcons.check_circle_outline,size:18,color:Color(0xFF159947)),
                          SizedBox(width:6),
                          Text('Joined',style:TextStyle(color:Color(0xFF159947),
                            fontWeight:FontWeight.w900,fontSize:15))]))
                    : status=='pending'
                      ? Container(decoration:BoxDecoration(color:MsColors.grey,
                            borderRadius:BorderRadius.circular(13)),
                          child:const Center(child:Text('Pending',
                            style:TextStyle(fontWeight:FontWeight.w900,color:MsColors.muted))))
                      : FilledButton(
                          style:FilledButton.styleFrom(backgroundColor:MsColors.yellow,
                            foregroundColor:MsColors.black,padding:EdgeInsets.zero,
                            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13))),
                          onPressed:() async {
                            try{ await ApiClient.instance.postJson('/api/clubs/${club['id']}/join');
                              if(c.mounted) snack(c,'Join request sent'); load();
                            }catch(e){ if(c.mounted) snack(c,'$e'); }
                          },child:const Text('Join',
                            style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)))),
              ]));
          }),
      ]))));
  }
}

String _noteDesc(String s){
  final n=s.toLowerCase();
  if(n.contains('math')) return 'Algebra, Geometry, Calculus & more';
  if(n.contains('english')&&!n.contains('literature'))
    return 'Comprehension, Grammar & Essay Writing';
  if(n.contains('literature')) return 'Prose, Poetry, Drama & Set Texts';
  if(n.contains('biolog')) return 'Cells, Genetics, Ecology & Human Systems';
  if(n.contains('chem')) return 'Atomic Structure, Acids, Reactions & More';
  if(n.contains('phys')) return 'Mechanics, Light, Electricity & Waves';
  if(n.contains('geograph')) return 'Maps, Climate, Landforms & Regions';
  if(n.contains('government')||n.contains('civic'))
    return 'Constitution, Democracy & Governance';
  if(n.contains('econom')) return 'Markets, Demand, Supply & Trade';
  if(n.contains('computer')) return 'Hardware, Software & Programming';
  if(n.contains('agric')) return 'Crops, Livestock & Farm Management';
  return 'Quality notes, past questions & answers';
}
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});
  @override State<NotesScreen> createState()=>_NotesScreenState();
}
class _NotesScreenState extends State<NotesScreen> {
  Map<String,dynamic> data={}; bool loading=true; String? error;
  String query=''; String filter='All';
  static const filters=['All','WAEC','NECO','JAMB'];
  final Set<String> starred={};
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{ final raw=await rootBundle.loadString('assets/data/pastquestions.json');
      data=Map<String,dynamic>.from(jsonDecode(raw) as Map);
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  List<Map<String,dynamic>> get notes {
    final bySubject=<String,Map<String,dynamic>>{};
    for(final exam in data.entries){
      if(exam.value is! Map) continue;
      for(final subject in (exam.value as Map).entries){
        final v=subject.value is Map?Map<String,dynamic>.from(subject.value as Map):{};
        final row=bySubject.putIfAbsent('${subject.key}',()=>{'subject':'${subject.key}',
          'exams':<String>[],'url':'${v['url'] ?? ''}','years':'${v['years'] ?? ''}'});
        (row['exams'] as List<String>).add(exam.key);
        if('${row['url']}'.isEmpty) row['url']='${v['url'] ?? ''}';
      }
    }
    const order=['Mathematics','English Language','Biology',
      'Chemistry','Physics','Literature in English'];
    final sorted=bySubject.values.toList()..sort((a,b){
      final ia=order.indexOf('${a['subject']}');
      final ib=order.indexOf('${b['subject']}');
      return (ia<0?99:ia).compareTo(ib<0?99:ib);});
    return sorted.where((n)=>
      (filter=='All'||(n['exams'] as List).contains(filter))
      && '${n['subject']}'.toLowerCase().contains(query.toLowerCase())).toList();
  }
  int get totalNotes {
    var n=0;
    for(final exam in data.values){ if(exam is Map) n+=exam.length; }
    return n;
  }
  Future<void> open(Map<String,dynamic> n) async {
    final uri=Uri.tryParse('${n['url'] ?? ''}');
    if(uri!=null && uri.hasScheme && await canLaunchUrl(uri)){
      await launchUrl(uri,mode:LaunchMode.externalApplication);
    } else if(mounted) snack(context,'Download link unavailable');
  }
  Color colorOf(String subject){
    const cols=[MsColors.yellow,MsColors.red,MsColors.green,MsColors.black];
    return cols[subject.hashCode.abs()%cols.length];
  }
  IconData iconOf(String subject){
    final n=subject.toLowerCase();
    if(n.contains('math')) return ExpoIcons.calculate_outlined;
    if(n.contains('english')||n.contains('literature')) return ExpoIcons.auto_stories_outlined;
    if(n.contains('biolog')||n.contains('agric')) return ExpoIcons.eco_outlined;
    if(n.contains('chem')) return ExpoIcons.science_outlined;
    if(n.contains('phys')) return ExpoIcons.bolt_outlined;
    if(n.contains('geograph')) return ExpoIcons.public_outlined;
    if(n.contains('government')||n.contains('civic')) return ExpoIcons.account_balance_outlined;
    if(n.contains('econom')) return ExpoIcons.trending_up;
    if(n.contains('computer')) return ExpoIcons.computer_outlined;
    return ExpoIcons.menu_book_outlined;
  }
  @override Widget build(BuildContext c){
    final shown=notes;
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:0),
      body:SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,24),children:[
        MsSectionHeader(spiral:true,subtitle:'Learn  \u2022  Share  \u2022  Grow',
          action:Row(mainAxisSize:MainAxisSize.min,children:[
          MsIconButton(icon:ExpoIcons.bookmark_border_rounded,onTap:()=>Navigator.push(c,
            MaterialPageRoute(builder:(_)=>const GenericListScreen(
              title:'Saved and Study Library',path:'/api/saved',listKey:'posts',
              emptyText:'No saved posts yet.')))),
          const SizedBox(width:10),_bell(c),
        ])),
        const SizedBox(height:14),
        Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
          const Expanded(child:Text('Notes Library',
            style:TextStyle(fontSize:36,fontWeight:FontWeight.w900,letterSpacing:-1))),
          Container(padding:const EdgeInsets.symmetric(horizontal:15,vertical:13),
            decoration:BoxDecoration(color:const Color(0xFFFFF0C2),
              borderRadius:BorderRadius.circular(24),
              boxShadow:const[BoxShadow(color:Color(0x14000000),blurRadius:14,offset:Offset(0,6))]),
            child:Row(mainAxisSize:MainAxisSize.min,children:[
              const Icon(ExpoIcons.menu_book_outlined,size:19,color:MsColors.black),
              const SizedBox(width:7),
              Text('$totalNotes Notes',style:const TextStyle(
                fontWeight:FontWeight.w900,color:MsColors.black)),
              const SizedBox(width:5),
              Container(width:7,height:7,decoration:const BoxDecoration(
                color:MsColors.green,shape:BoxShape.circle))])),
        ]),
        const SizedBox(height:7),
        const Text('Download and read quality notes for every subject.',
          style:TextStyle(color:MsColors.muted,fontSize:15.5)),
        const SizedBox(height:12),
        _searchBox(c,'Search notes and subjects',
          Container(margin:const EdgeInsets.all(6),width:44,
            decoration:const BoxDecoration(color:MsColors.yellow,shape:BoxShape.circle),
            child:const Icon(ExpoIcons.tune,size:21,color:MsColors.black)),
          (v)=>setState(()=>query=v)),
        const SizedBox(height:10),
        SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
          for(final f in filters) Padding(padding:const EdgeInsets.only(right:8),
            child:InkWell(onTap:()=>setState(()=>filter=f),
              borderRadius:BorderRadius.circular(24),
              child:Container(padding:const EdgeInsets.symmetric(horizontal:17,vertical:10),
                decoration:filter==f
                  ? BoxDecoration(color:MsColors.black,borderRadius:BorderRadius.circular(24),
                      boxShadow:const[BoxShadow(color:Color(0x26000000),blurRadius:12,offset:Offset(0,5))])
                  : msCardDecoration(c,radius:24),
                child:Row(mainAxisSize:MainAxisSize.min,children:[
                  if(f=='All') ...[Icon(ExpoIcons.grid_view_rounded,size:17,
                    color:filter==f?Colors.white:null),const SizedBox(width:7)],
                  Text(f,style:TextStyle(fontWeight:FontWeight.w900,fontSize:14.5,
                    color:filter==f?Colors.white:null)),
                ])))),
        ])),
        const SizedBox(height:12),
        if(loading||error!=null) LoadState(loading:loading,error:error,onRetry:load)
        else if(shown.isEmpty) const Padding(padding:EdgeInsets.all(32),
          child:Text('No notes match yet.',textAlign:TextAlign.center,
            style:TextStyle(color:MsColors.muted)))
        else for(final n in shown) ...[
          Builder(builder:(_){
            final subject='${n['subject']}';
            final col=colorOf(subject);
            final exams=(n['exams'] as List).map((e)=>'$e').toList();
            // Approved compact row (~72px): small book tile, subject
            // plus exam/years meta, star/download, green Read pill.
            return MsCard(padding:const EdgeInsets.symmetric(horizontal:13,vertical:11),
              radius:18,child:
              Row(children:[
                _bookTile(col,iconOf(subject)),
                const SizedBox(width:11),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
                  mainAxisSize:MainAxisSize.min,children:[
                  Text(subject,maxLines:1,overflow:TextOverflow.ellipsis,
                    style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900,
                      letterSpacing:-0.3,height:1.15)),
                  const SizedBox(height:5),
                  Wrap(spacing:5,runSpacing:4,children:[
                    for(final e in exams) Container(
                      padding:const EdgeInsets.symmetric(horizontal:7,vertical:2),
                      decoration:BoxDecoration(color:col.withValues(alpha:0.18),
                        borderRadius:BorderRadius.circular(7)),
                      child:Text(e,style:TextStyle(fontSize:11,fontWeight:FontWeight.w900,
                        color:col==MsColors.yellow?const Color(0xFF8A6100):col))),
                    if('${n['years']}'.isNotEmpty) Container(
                      padding:const EdgeInsets.symmetric(horizontal:7,vertical:2),
                      decoration:BoxDecoration(color:MsColors.grey,
                        borderRadius:BorderRadius.circular(7)),
                      child:Text('${n['years']}',maxLines:1,overflow:TextOverflow.ellipsis,
                        style:const TextStyle(
                        fontSize:11,fontWeight:FontWeight.w800,color:MsColors.muted))),
                  ]),
                  const SizedBox(height:5),
                  Text(_noteDesc(subject),maxLines:1,
                    overflow:TextOverflow.ellipsis,
                    style:const TextStyle(color:MsColors.muted,
                      fontSize:13,fontWeight:FontWeight.w600)),
                ])),
                const SizedBox(width:8),
                Column(crossAxisAlignment:CrossAxisAlignment.end,
                  mainAxisSize:MainAxisSize.min,children:[
                  Row(mainAxisSize:MainAxisSize.min,children:[
                    InkWell(onTap:()=>setState(()=>
                      starred.contains(subject)?starred.remove(subject):starred.add(subject)),
                      customBorder:const CircleBorder(),
                      child:Padding(padding:const EdgeInsets.all(2),
                        child:Icon(starred.contains(subject)?ExpoIcons.star_rounded:ExpoIcons.star_border_rounded,
                          color:MsColors.yellow,size:21))),
                    const SizedBox(width:3),
                    InkWell(onTap:()=>open(n),customBorder:const CircleBorder(),
                      child:Container(width:27,height:27,
                        decoration:msCardDecoration(c,radius:15),
                        child:const Icon(ExpoIcons.file_download_outlined,size:17))),
                  ]),
                  const SizedBox(height:4),
                  FilledButton(
                    style:FilledButton.styleFrom(backgroundColor:const Color(0xFF159947),
                      foregroundColor:Colors.white,minimumSize:Size.zero,
                      tapTargetSize:MaterialTapTargetSize.shrinkWrap,
                      padding:const EdgeInsets.symmetric(horizontal:17,vertical:9),
                      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(20))),
                    onPressed:()=>open(n),
                    child:const Row(mainAxisSize:MainAxisSize.min,children:[
                      Text('Read',style:TextStyle(fontWeight:FontWeight.w900,fontSize:13.5)),
                      SizedBox(width:5),Icon(ExpoIcons.arrow_forward_rounded,size:15)])),
                ]),
              ]));
          }),
          const SizedBox(height:9),
        ],
      ])));
  }
}

class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key});
  @override State<InviteScreen> createState()=>_InviteScreenState();
}
class _InviteScreenState extends State<InviteScreen> {
  String info='Loading your invite link...';
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    try{ final r=await ApiClient.instance.getJson('/api/invite');
      setState(()=>info='${(r as Map)['link'] ?? r['url'] ?? '${ApiClient.base}/invite/${ApiClient.instance.myId}'}');
    }catch(_){ setState(()=>info='${ApiClient.base}/invite/${ApiClient.instance.myId}'); }
  }
  @override Widget build(BuildContext c)=>Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:4),
    body:SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,24),children:[
      MsSectionHeader(action:_bell(c)),
      const SizedBox(height:18),
      Row(children:[
        InkWell(onTap:()=>Navigator.maybePop(c),customBorder:const CircleBorder(),
          child:Container(width:44,height:44,decoration:msCardDecoration(c,radius:22),
            child:const Icon(ExpoIcons.arrow_back_ios_new,size:19))),
        const SizedBox(width:13),
        Expanded(child:_sectionTitle('Invite Friends')),
        _confetti(),
      ]),
      const SizedBox(height:18),
      Container(padding:const EdgeInsets.all(20),
        decoration:BoxDecoration(color:MsColors.black,borderRadius:BorderRadius.circular(24),
          boxShadow:const[BoxShadow(color:Color(0x33000000),blurRadius:24,offset:Offset(0,12))]),
        child:Row(children:[
          _artTile(ExpoIcons.person_add_alt_1_rounded,MsColors.yellow,w:72,h:72,iconSize:38),
          const SizedBox(width:16),
          const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Bring your school friends in.',
              style:TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.w900,height:1.2)),
            SizedBox(height:6),
            Text('Share your link below. They join MiddleSchools free.',
              style:TextStyle(color:Colors.white70,height:1.4)),
          ])),
        ])),
      const SizedBox(height:14),
      MsCard(padding:const EdgeInsets.all(16),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Your invite link',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
        const SizedBox(height:10),
        Container(width:double.infinity,padding:const EdgeInsets.all(14),
          decoration:BoxDecoration(color:MsColors.grey,borderRadius:BorderRadius.circular(14)),
          child:SelectableText(info,style:const TextStyle(fontWeight:FontWeight.w700,height:1.4))),
        const SizedBox(height:14),
        SizedBox(width:double.infinity,height:50,child:FilledButton.icon(
          style:FilledButton.styleFrom(backgroundColor:MsColors.yellow,
            foregroundColor:MsColors.black,
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(15))),
          onPressed:()=>copyText(c,info),icon:const Icon(ExpoIcons.copy_rounded,size:20),
          label:const Text('Copy invite link',
            style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)))),
      ])),
    ])));
}

class MyClassesScreen extends StatelessWidget {
  const MyClassesScreen({super.key});
  Widget _row(BuildContext c,IconData icon,Color color,String name,String sub)=>
    MsCard(padding:const EdgeInsets.all(16),child:Row(children:[
      _artTile(icon,color,w:70,h:64,iconSize:34),
      const SizedBox(width:15),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(name,style:const TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
        if(sub.isNotEmpty) ...[const SizedBox(height:3),
          Text(sub,style:const TextStyle(color:MsColors.muted,fontWeight:FontWeight.w600))],
      ])),
      const Icon(ExpoIcons.chevron_right_rounded,color:MsColors.muted),
    ]));
  @override Widget build(BuildContext c)=>Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:2),
    body:SafeArea(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,12,16,4),
        child:MsSectionHeader(action:_bell(c))),
      Padding(padding:const EdgeInsets.fromLTRB(16,12,16,6),child:Row(children:[
        InkWell(onTap:()=>Navigator.maybePop(c),customBorder:const CircleBorder(),
          child:Container(width:44,height:44,decoration:msCardDecoration(c,radius:22),
            child:const Icon(ExpoIcons.arrow_back_ios_new,size:19))),
        const SizedBox(width:13),
        Expanded(child:_sectionTitle('My Classes')),
        _confetti(),
      ])),
      Expanded(child:FutureBuilder<dynamic>(
        future:ApiClient.instance.getJson('/api/communities'),
        builder:(c,snap){
          if(snap.connectionState!=ConnectionState.done) return const Center(
            child:CircularProgressIndicator(color:MsColors.black));
          if(snap.hasError) return LoadState(loading:false,error:'${snap.error}',onRetry:(){});
          final data=Map<String,dynamic>.from(snap.data as Map);
          final school=Map<String,dynamic>.from((data['school'] as Map?)??{});
          final klass=Map<String,dynamic>.from((data['class'] as Map?)??{});
          return ListView(padding:const EdgeInsets.fromLTRB(16,14,16,24),children:[
            _row(c,ExpoIcons.school_outlined,MsColors.yellow,
              '${school['name'] ?? 'School'}',
              school['memberCount']==null?'School community':'${school['memberCount']} members'),
            const SizedBox(height:12),
            _row(c,ExpoIcons.groups_outlined,MsColors.green,
              '${klass['name'] ?? 'Class'}',
              klass['memberCount']==null?'Class community':'${klass['memberCount']} classmates'),
          ]);
        })),
    ])));
}

/// Approved gold crown artwork for the Premium hero.
class _CrownPainter extends CustomPainter {
  const _CrownPainter();
  @override void paint(Canvas canvas,Size size){
    final w=size.width,h=size.height;
    // glow + orbit ellipse
    canvas.drawCircle(Offset(w*0.52,h*0.55),w*0.42,
      Paint()..color=MsColors.yellow.withValues(alpha:0.20)
      ..maskFilter=const MaskFilter.blur(BlurStyle.normal,22));
    canvas.save(); canvas.translate(w/2,h*0.86); canvas.rotate(-0.10);
    canvas.drawOval(Rect.fromCenter(center:Offset.zero,
      width:w*1.15,height:h*0.34),Paint()
      ..color=MsColors.yellow.withValues(alpha:0.75)
      ..style=PaintingStyle.stroke..strokeWidth=2);
    canvas.restore();
    final path=Path()
      ..moveTo(w*0.08,h*0.78)..lineTo(w*0.02,h*0.30)
      ..lineTo(w*0.30,h*0.52)..lineTo(w*0.50,h*0.14)
      ..lineTo(w*0.70,h*0.52)..lineTo(w*0.98,h*0.30)
      ..lineTo(w*0.92,h*0.78)..close();
    canvas.drawPath(path,Paint()..shader=const LinearGradient(
      begin:Alignment.topCenter,end:Alignment.bottomCenter,
      colors:[Color(0xFFFFE27A),Color(0xFFFFC531),Color(0xFFD99A00)])
      .createShader(Rect.fromLTWH(0,0,w,h)));
    canvas.drawRRect(RRect.fromRectAndRadius(
      Rect.fromLTWH(w*0.08,h*0.78,w*0.84,h*0.13),
      const Radius.circular(6)),Paint()..color=const Color(0xFFE8AC00));
    for(final x in [0.02,0.50,0.98])
      canvas.drawCircle(Offset(w*x,h*(x==0.50?0.10:0.26)),5.5,
        Paint()..color=const Color(0xFFFFD968));
    for(final x in [0.28,0.50,0.72])
      canvas.drawCircle(Offset(w*x,h*0.845),4,
        Paint()..color=const Color(0xFFFFF0C2));
    // sparkles
    for(final o in [Offset(w*0.06,h*0.08),Offset(w*0.92,h*0.06)]){
      final s=Paint()..color=MsColors.yellow..strokeWidth=2
        ..strokeCap=StrokeCap.round;
      canvas.drawLine(o+const Offset(-6,0),o+const Offset(6,0),s);
      canvas.drawLine(o+const Offset(0,-6),o+const Offset(0,6),s);
    }
  }
  @override bool shouldRepaint(covariant CustomPainter old)=>false;
}
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});
  @override State<PremiumScreen> createState()=>_PremiumScreenState();
}
class _PremiumScreenState extends State<PremiumScreen> {
  bool busy=false; String status='';
  Future<void> buy() async {
    setState(()=>busy=true);
    try{
      final r=await ApiClient.instance.postJson('/api/verified/checkout') as Map;
      final link='${r['link'] ?? ''}';
      if(link.isEmpty){ setState(()=>status='${r['message'] ?? 'Payment opening soon.'}'); }
      else {
        await launchUrl(Uri.parse(link),mode:LaunchMode.externalApplication);
        setState(()=>status='Complete bank transfer in Flutterwave, then tap Check payment. Webhook also confirms automatically.');
      }
    }catch(e){ setState(()=>status='$e'); }
    if(mounted) setState(()=>busy=false);
  }
  Future<void> check() async {
    try{ await ApiClient.instance.refreshMe();
      setState(()=>status=ApiClient.instance.isPremium
        ?'Premium active. Blue badge, calls and premium pack unlocked.'
        :'Payment not confirmed yet. If you paid, wait a moment and check again.');
    }catch(e){ setState(()=>status='$e'); }
  }
  // Approved compact row: small icon tile, title plus sub, trailing art,
  // so all five features and the CTA fit one phone screen.
  Widget feature(IconData icon,Color tint,String title,String body,Widget trailing)=>
    MsCard(padding:const EdgeInsets.symmetric(horizontal:15,vertical:13),
      radius:18,child:Row(children:[
      Container(width:50,height:50,
        decoration:BoxDecoration(color:tint.withValues(alpha:0.18),shape:BoxShape.circle),
        child:Icon(icon,size:26,color:tint==const Color(0xFF1D9BF0)?tint:MsColors.black)),
      const SizedBox(width:11),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
        mainAxisSize:MainAxisSize.min,children:[
        FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,
          child:Text(title,maxLines:1,softWrap:false,
            style:const TextStyle(fontSize:15.5,fontWeight:FontWeight.w900,letterSpacing:-0.3,height:1.15))),
        const SizedBox(height:2),
        Text(body,maxLines:2,overflow:TextOverflow.ellipsis,
          style:const TextStyle(color:MsColors.muted,height:1.32,fontSize:13)),
      ])),
      const SizedBox(width:8),trailing,
    ]));
  @override Widget build(BuildContext c){
    final me=ApiClient.instance.user??{};
    return Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:4),
    body:SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,24),children:[
      MsSectionHeader(action:_bell(c)),
      const SizedBox(height:12),
      Container(clipBehavior:Clip.antiAlias,
        decoration:BoxDecoration(borderRadius:BorderRadius.circular(26),
          gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,
            colors:[Color(0xFF1A1A1A),MsColors.black,Color(0xFF241A00)]),
          boxShadow:const[BoxShadow(color:Color(0x40000000),blurRadius:28,offset:Offset(0,14))]),
        child:Stack(children:[
          Positioned(right:-70,top:-90,child:Container(width:230,height:230,
            decoration:BoxDecoration(shape:BoxShape.circle,
              border:Border.all(color:MsColors.yellow.withValues(alpha:0.55),width:2)))),
          Positioned(right:-40,top:-60,child:Container(width:170,height:170,
            decoration:BoxDecoration(shape:BoxShape.circle,
              border:Border.all(color:MsColors.yellow.withValues(alpha:0.30),width:1.5)))),
          Positioned(right:26,top:96,child:Icon(ExpoIcons.auto_awesome,
            color:MsColors.yellow.withValues(alpha:0.9),size:20)),
          Positioned(right:104,top:132,child:Container(width:7,height:7,
            decoration:const BoxDecoration(color:MsColors.yellow,shape:BoxShape.circle))),
          Positioned(right:16,bottom:16,child:SizedBox(width:104,height:82,
            child:CustomPaint(painter:_CrownPainter()))),
          Padding(padding:const EdgeInsets.fromLTRB(17,15,17,15),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Container(width:78,height:78,
                decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),
                  border:Border.all(color:MsColors.yellow,width:2),
                  boxShadow:const[BoxShadow(color:Color(0x55FFC531),blurRadius:18,offset:Offset(0,6))]),
                child:ClipRRect(borderRadius:BorderRadius.circular(18),
                  child:Image.asset('assets/icon/icon-512.png',fit:BoxFit.cover))),
              const SizedBox(width:13),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:3),
                  decoration:BoxDecoration(borderRadius:BorderRadius.circular(16),
                    border:Border.all(color:MsColors.yellow)),
                  child:const Row(mainAxisSize:MainAxisSize.min,children:[
                    Icon(ExpoIcons.workspace_premium_rounded,size:15,color:MsColors.yellow),
                    SizedBox(width:5),
                    Text('PREMIUM',style:TextStyle(color:MsColors.yellow,
                      fontWeight:FontWeight.w900,fontSize:12,letterSpacing:1.4))])),
                const SizedBox(height:7),
                const Text('MiddleSchools',maxLines:1,softWrap:false,
                  style:TextStyle(color:Colors.white,fontSize:29,
                    fontWeight:FontWeight.w900,height:1.05,letterSpacing:-0.5)),
                const Text('Premium',style:TextStyle(color:MsColors.yellow,
                  fontSize:29,fontWeight:FontWeight.w900,height:1.05,letterSpacing:-0.5)),
              ])),
            ]),
            const SizedBox(height:10),
            const SizedBox(width:230,child:Text(
              'Unlock more ways to learn, connect and stand out.',
              style:TextStyle(color:Colors.white70,fontSize:14.5,height:1.32))),
            const SizedBox(height:12),
            Row(children:[
              Container(width:4,height:34,decoration:BoxDecoration(
                color:MsColors.yellow,borderRadius:BorderRadius.circular(2))),
              const SizedBox(width:12),
              const Text('\u20a61,000',style:TextStyle(color:Colors.white,
                fontSize:36,fontWeight:FontWeight.w900,letterSpacing:-0.8)),
              const Text(' / 30 days',style:TextStyle(color:Colors.white70,fontSize:15)),
            ]),
          ])),
        ])),
      const SizedBox(height:8),
      feature(ExpoIcons.verified,const Color(0xFF1D9BF0),'Blue verification badge',
        "Get a blue checkmark next to your name so classmates and teachers know it's you.",
        Container(padding:const EdgeInsets.fromLTRB(4,4,9,4),
          decoration:msCardDecoration(c,radius:24),
          child:Row(mainAxisSize:MainAxisSize.min,children:[
            MsAvatar(name:ApiClient.instance.myName,
              imageUrl:'${me['avatar'] ?? ''}',radius:13),
            const SizedBox(width:5),
            ConstrainedBox(constraints:const BoxConstraints(maxWidth:58),
              child:Text(ApiClient.instance.myName.split(' ').first,
                maxLines:1,overflow:TextOverflow.ellipsis,
                style:const TextStyle(fontWeight:FontWeight.w900,fontSize:12))),
            const SizedBox(width:4),
            const Icon(ExpoIcons.verified,color:Color(0xFF1D9BF0),size:15),
          ]))),
      const SizedBox(height:8),
      feature(ExpoIcons.video_call_outlined,MsColors.yellow,'Premium voice and video calls',
        'Crystal-clear voice and video calls with friends and classmates.',
        Row(mainAxisSize:MainAxisSize.min,children:[
          Container(width:33,height:31,alignment:Alignment.center,
            decoration:BoxDecoration(color:const Color(0xFFFFF0C2),
              borderRadius:BorderRadius.circular(11)),
            child:const Icon(ExpoIcons.call_rounded,size:19,color:MsColors.black)),
          Container(width:7,height:7,margin:const EdgeInsets.symmetric(horizontal:6),
            decoration:const BoxDecoration(color:MsColors.yellow,shape:BoxShape.circle)),
          Container(width:33,height:31,alignment:Alignment.center,
            decoration:BoxDecoration(color:const Color(0xFFFFF0C2),
              borderRadius:BorderRadius.circular(11)),
            child:const Icon(ExpoIcons.videocam_rounded,size:20,color:MsColors.black)),
        ])),
      const SizedBox(height:8),
      feature(ExpoIcons.emoji_emotions_outlined,MsColors.red,'Premium stickers',
        'Exclusive colourful sticker packs for chats and moments.',
        const SizedBox(width:58,height:40,child:Stack(children:[
          Positioned(left:0,top:1,child:Icon(ExpoIcons.star_rounded,color:MsColors.yellow,size:31)),
          Positioned(right:17,top:0,child:Icon(ExpoIcons.thumb_up_rounded,color:MsColors.green,size:25)),
          Positioned(right:0,top:4,child:Icon(ExpoIcons.favorite_rounded,color:MsColors.red,size:25)),
          Positioned(left:24,bottom:0,child:Icon(ExpoIcons.celebration_rounded,
            color:Color(0xFF8B5CF6),size:22)),
        ]))),
      const SizedBox(height:8),
      feature(ExpoIcons.person_outline,MsColors.green,'Animated profile picture',
        'Make your profile move with GIFs and animated avatars.',
        SizedBox(width:54,height:48,child:Stack(alignment:Alignment.center,children:[
          MsStoryRing(name:ApiClient.instance.myName,
            imageUrl:'${me['avatar'] ?? ''}',ring:MsColors.green,size:45),
          Positioned(right:0,bottom:0,child:Container(width:20,height:20,
            decoration:const BoxDecoration(color:MsColors.yellow,shape:BoxShape.circle),
            child:const Icon(ExpoIcons.play_arrow_rounded,size:13,color:MsColors.black))),
        ]))),
      const SizedBox(height:8),
      feature(ExpoIcons.palette_outlined,MsColors.yellow,'Premium profile themes',
        'Personalise your profile with exclusive colours and styles.',
        Row(mainAxisSize:MainAxisSize.min,children:[
          for(final col in [MsColors.black,MsColors.yellow,MsColors.red,MsColors.green])
            Container(width:19,height:19,margin:const EdgeInsets.only(left:2),
              decoration:BoxDecoration(color:col,shape:BoxShape.circle,
                border:Border.all(color:Colors.white,width:2.5),
                boxShadow:const[BoxShadow(color:Color(0x1A000000),blurRadius:6,offset:Offset(0,2))]))])),
      const SizedBox(height:13),
      SizedBox(height:54,child:FilledButton(
        style:FilledButton.styleFrom(backgroundColor:MsColors.black,
          foregroundColor:Colors.white,padding:EdgeInsets.zero,
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(30))),
        onPressed:busy?null:buy,
        child:busy
          ? const Text('Opening...',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900))
          : const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
              Icon(ExpoIcons.workspace_premium_rounded,color:MsColors.yellow,size:26),
              SizedBox(width:9),
              Text('Get Premium',style:TextStyle(color:MsColors.yellow,
                fontSize:18,fontWeight:FontWeight.w900)),
              Text(' - \u20a61,000 / 30 days',
                style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
            ]))),
      const SizedBox(height:9),
      SizedBox(height:46,child:OutlinedButton(onPressed:check,
        style:OutlinedButton.styleFrom(side:const BorderSide(color:MsColors.line),
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(25))),
        child:const Text('Check payment',style:TextStyle(fontWeight:FontWeight.w900)))),
      const SizedBox(height:10),
      const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
        Icon(ExpoIcons.lock_outline,size:16,color:MsColors.muted),SizedBox(width:6),
        Text('Pay securely. Cancel anytime.',style:TextStyle(color:MsColors.muted))]),
      if(status.isNotEmpty) Padding(padding:const EdgeInsets.only(top:14),
        child:MsCard(padding:const EdgeInsets.all(14),
          child:Text(status,style:const TextStyle(color:MsColors.muted,height:1.4)))),
    ])));
  }
}

class PromoteScreen extends StatefulWidget {
  final String postId;
  const PromoteScreen({super.key,required this.postId});
  @override State<PromoteScreen> createState()=>_PromoteScreenState();
}
class _PromoteScreenState extends State<PromoteScreen> {
  int days=7; String purpose='like'; bool busy=false; String status='';
  static const prices={7:2500,10:3500,12:4000,15:5000,30:9000};
  static const notes={7:'Great to start',10:'More reach',12:'Steady boost',
    15:'Popular choice',30:'Best value'};
  static const purposes=[
    ('like','Like',ExpoIcons.favorite,MsColors.red),
    ('visibility','Visibility',ExpoIcons.visibility_outlined,MsColors.black),
    ('click','Click',ExpoIcons.ads_click,MsColors.black),
    ('visit','Visit',ExpoIcons.location_on,MsColors.red),
    ('message','Message',ExpoIcons.mode_comment,MsColors.green),
    ('add_friend','Add friend',ExpoIcons.person_add_outlined,MsColors.black),
  ];
  Future<void> buy() async {
    setState(()=>busy=true);
    try{
      final r=await ApiClient.instance.postJson('/api/promote/checkout',
        {'postId':widget.postId,'days':days,'purpose':purpose}) as Map;
      final link='${r['link'] ?? ''}';
      if(link.isEmpty) setState(()=>status='${r['message'] ?? 'Payment opening soon.'}');
      else { await launchUrl(Uri.parse(link),mode:LaunchMode.externalApplication);
        setState(()=>status='Complete payment in Flutterwave. Promotion activates after verified payment.'); }
    }catch(e){ setState(()=>status='$e'); }
    if(mounted) setState(()=>busy=false);
  }
  String money(int v)=>'₦${v.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),(m)=>'${m[1]},')}';
  @override Widget build(BuildContext c)=>Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:0),
    body:SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,20),children:[
      MsSectionHeader(action:MsIconButton(icon:ExpoIcons.help_outline_rounded,
        onTap:()=>snack(c,'Promote reaches more students inside MiddleSchools.'))),
      const SizedBox(height:18),
      Row(children:[
        InkWell(onTap:()=>Navigator.pop(c),customBorder:const CircleBorder(),
          child:Container(width:46,height:46,decoration:msCardDecoration(c,radius:23),
            child:const Icon(ExpoIcons.arrow_back_ios_new,size:20))),
        const SizedBox(width:14),
        const Text('Promote',style:TextStyle(fontSize:37,fontWeight:FontWeight.w900,letterSpacing:-1)),
      ]),
      const Padding(padding:EdgeInsets.only(left:60,top:4),
        child:Text('Promote your post inside MiddleSchools.',
          style:TextStyle(color:MsColors.muted,fontSize:16))),
      const SizedBox(height:24),
      const Text('What do you want?',style:TextStyle(fontSize:21,fontWeight:FontWeight.w900)),
      const SizedBox(height:12),
      GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),
        gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount:3,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:1.18),
        itemCount:purposes.length,
        itemBuilder:(_,i){
          final p=purposes[i];
          final selected=purpose==p.$1;
          return InkWell(onTap:()=>setState(()=>purpose=p.$1),
            borderRadius:BorderRadius.circular(18),
            child:Container(
              decoration:msCardDecoration(c,radius:18,
                color:selected?const Color(0xFFFFF6DC):null).copyWith(
                border:Border.all(color:selected?MsColors.black:MsColors.line,
                  width:selected?1.8:1)),
              child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
                Icon(p.$3,size:34,color:p.$4),
                const SizedBox(height:9),
                Text(p.$2,style:const TextStyle(fontSize:16,fontWeight:FontWeight.w800)),
              ])));
        }),
      const SizedBox(height:24),
      Row(children:[
        const Expanded(child:Text('Choose duration',
          style:TextStyle(fontSize:21,fontWeight:FontWeight.w900))),
        Container(padding:const EdgeInsets.symmetric(horizontal:11,vertical:7),
          decoration:BoxDecoration(color:const Color(0xFFFFF0C2),
            borderRadius:BorderRadius.circular(16)),
          child:const Row(mainAxisSize:MainAxisSize.min,children:[
            Icon(ExpoIcons.auto_awesome,size:15,color:MsColors.black),SizedBox(width:5),
            Text('Best value on 30 days',
              style:TextStyle(fontSize:12,fontWeight:FontWeight.w900,color:MsColors.black))])),
      ]),
      const SizedBox(height:12),
      for(final d in prices.keys) ...[
        InkWell(onTap:()=>setState(()=>days=d),borderRadius:BorderRadius.circular(18),
          child:Container(padding:const EdgeInsets.all(16),
            decoration:msCardDecoration(c,radius:18,
              color:days==d?const Color(0xFFEAF8EE):null).copyWith(
              border:Border.all(color:days==d?MsColors.green:MsColors.line,
                width:days==d?1.8:1)),
            child:Row(children:[
              Container(width:48,height:48,
                decoration:BoxDecoration(
                  color:(d==7||d==30?MsColors.green:d==12?MsColors.red:MsColors.yellow)
                    .withValues(alpha:0.16),
                  borderRadius:BorderRadius.circular(12)),
                child:Icon(ExpoIcons.calendar_month_outlined,
                  color:d==7||d==30?MsColors.green:d==12?MsColors.red:MsColors.black)),
              const SizedBox(width:14),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text('$d days',style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
                Text(notes[d]!,style:const TextStyle(color:MsColors.muted)),
              ])),
              if(d==30) Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:5),
                margin:const EdgeInsets.only(right:10),
                decoration:BoxDecoration(color:MsColors.yellow,borderRadius:BorderRadius.circular(14)),
                child:const Text('Save more',style:TextStyle(fontWeight:FontWeight.w800,fontSize:12))),
              Text(money(prices[d]!),style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
              const SizedBox(width:12),
              Icon(days==d?ExpoIcons.check_circle:ExpoIcons.radio_button_unchecked,
                color:days==d?MsColors.green:MsColors.muted,size:28),
            ]))),
        const SizedBox(height:10),
      ],
      Container(padding:const EdgeInsets.all(14),
        decoration:BoxDecoration(color:const Color(0xFFEAF8EE),
          borderRadius:BorderRadius.circular(14)),
        child:const Row(children:[
          Icon(ExpoIcons.people_outline,color:MsColors.green),SizedBox(width:10),
          Expanded(child:Text('Reach more students in your school and beyond.',
            style:TextStyle(fontWeight:FontWeight.w700)))])),
      const SizedBox(height:16),
      FilledButton(
        style:FilledButton.styleFrom(backgroundColor:MsColors.yellow,
          foregroundColor:MsColors.black,padding:const EdgeInsets.symmetric(vertical:18),
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))),
        onPressed:busy?null:buy,
        child:busy
          ? const Text('Opening...',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900))
          : const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
              Text('Promote now',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
              SizedBox(width:10),Icon(ExpoIcons.arrow_forward_rounded,size:23)])),
      const SizedBox(height:12),
      const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
        Icon(ExpoIcons.verified_user_outlined,size:16,color:MsColors.green),SizedBox(width:6),
        Text('You can pause or stop anytime.',style:TextStyle(color:MsColors.muted))]),
      if(status.isNotEmpty) Padding(padding:const EdgeInsets.only(top:14),
        child:MsCard(padding:const EdgeInsets.all(14),
          child:Text(status,style:const TextStyle(color:MsColors.muted,height:1.4)))),
    ])));
}

class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});
  @override State<EventsScreen> createState()=>_EventsScreenState();
}
class _EventsScreenState extends State<EventsScreen> {
  List<dynamic> events=[]; bool loading=true; String? error; String school='';
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{ final r=await ApiClient.instance.getJson('/api/events') as Map;
      events=(r['events'] as List?)??[]; school='${r['school'] ?? ''}';
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  /// Anybody can create an event for their own school.
  Future<void> create() async {
    final title=TextEditingController(); final note=TextEditingController();
    DateTime? when; TimeOfDay? time;
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(
      builder:(c,setD)=>AlertDialog(title:const Text('Create school event'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          TextField(controller:title,decoration:const InputDecoration(labelText:'Event title')),
          TextField(controller:note,decoration:const InputDecoration(
            labelText:'Place and note (optional)')),
          const SizedBox(height:12),
          Row(children:[
            Expanded(child:OutlinedButton(onPressed:() async {
              final d=await showDatePicker(context:c,firstDate:DateTime.now(),
                lastDate:DateTime.now().add(const Duration(days:365)),
                initialDate:DateTime.now());
              if(d!=null) setD(()=>when=d);
            },child:Text(when==null?'Choose date':'${when!.day}/${when!.month}/${when!.year}'))),
            const SizedBox(width:8),
            Expanded(child:OutlinedButton(onPressed:() async {
              final t=await showTimePicker(context:c,initialTime:TimeOfDay.now());
              if(t!=null) setD(()=>time=t);
            },child:Text(time==null?'Choose time':time!.format(c)))),
          ]),
        ]),
        actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Create event'))])));
    if(ok==true){
      if(title.text.trim().isEmpty||when==null){ snack(context,'Add title and date.'); return; }
      final at=DateTime(when!.year,when!.month,when!.day,time?.hour??9,time?.minute??0);
      try{ await ApiClient.instance.postJson('/api/events',
        {'title':title.text.trim(),'note':note.text.trim(),
         'eventAt':at.millisecondsSinceEpoch});
        if(mounted) snack(context,'Event created'); load();
      }catch(e){ if(mounted) snack(context,'$e'); }
    }
  }
  /// Interested auto-adds to Android calendar and schedules alarm
  /// reminders 3 days before, 1 day before and same day.
  Future<void> interested(Map<String,dynamic> e) async {
    try{
      final r=await ApiClient.instance.postJson('/api/events/${e['id']}/interested') as Map;
      final nowInterested=r['interested']==true;
      if(nowInterested){
        final at=e['eventAt'] is num
          ?DateTime.fromMillisecondsSinceEpoch((e['eventAt'] as num).toInt()):null;
        if(at!=null){
          await scheduleEventReminders(e,at);
          await addToAndroidCalendar(e,at);
        }
        if(mounted) snack(context,'Interested. Added to calendar with reminders 3 days, 1 day and same day.');
      }
      load();
    }catch(err){ if(mounted) snack(context,'$err'); }
  }
  Future<void> addToAndroidCalendar(Map<String,dynamic> e,DateTime at) async {
    try{
      final intent=AndroidIntent(
        action:'android.intent.action.INSERT',
        type:'vnd.android.cursor.item/event',
        arguments:{
          'title':'${e['title']}',
          'description':'${e['note'] ?? ''} - MiddleSchools School Events',
          'beginTime':at.millisecondsSinceEpoch,
          'endTime':at.add(const Duration(hours:2)).millisecondsSinceEpoch,
          'eventLocation':'${e['note'] ?? school}',
          'hasAlarm':true,
          'availability':1,
        });
      await intent.launch();
    }catch(_){}
  }
  Future<void> scheduleEventReminders(Map<String,dynamic> e,DateTime at) async {
    try{
      tzdata.initializeTimeZones();
      final lagos=tz.getLocation('Africa/Lagos');
      final plugin=FlutterLocalNotificationsPlugin();
      await plugin.initialize(const InitializationSettings(
        android:AndroidInitializationSettings('@mipmap/ic_launcher')));
      try{
        await plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
        await plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()?.requestExactAlarmsPermission();
      }catch(_){}
      final base=('${e['id']}').hashCode.abs()%100000;
      final reminders=[
        (3,at.subtract(const Duration(days:3)),'in 3 days'),
        (1,at.subtract(const Duration(days:1)),'tomorrow'),
        (0,DateTime(at.year,at.month,at.day,7),'today'),
      ];
      for(var i=0;i<reminders.length;i++){
        final when=reminders[i].$2;
        if(when.isBefore(DateTime.now())) continue;
        await plugin.zonedSchedule(base*10+i,'School event ${reminders[i].$3}',
          '${e['title']} - ${e['note'] ?? school}',
          tz.TZDateTime.from(when,lagos),
          const NotificationDetails(android:AndroidNotificationDetails(
            'school_events','School Events',
            channelDescription:'School event reminders 3 days, 1 day and same day',
            importance:Importance.max,priority:Priority.high)),
          androidScheduleMode:AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime);
      }
    }catch(_){}
  }
  String monthName(int m)=>const ['January','February','March','April','May','June',
    'July','August','September','October','November','December'][m-1];
  String monthShort(int m)=>monthName(m).substring(0,3).toUpperCase();
  String clock(DateTime d){
    final h=d.hour%12==0?12:d.hour%12;
    return '$h:${d.minute.toString().padLeft(2,'0')} ${d.hour<12?'AM':'PM'}';
  }
  @override Widget build(BuildContext c){
    final now=DateTime.now();
    final monday=now.subtract(Duration(days:now.weekday-1));
    final week=[for(var i=0;i<7;i++) monday.add(Duration(days:i))];
    bool hasEvent(DateTime d)=>events.any((raw){
      final e=Map<String,dynamic>.from(raw as Map);
      if(e['eventAt'] is! num) return false;
      final at=DateTime.fromMillisecondsSinceEpoch((e['eventAt'] as num).toInt());
      return at.year==d.year&&at.month==d.month&&at.day==d.day;
    });
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:1),
      body:SafeArea(child:RefreshIndicator(onRefresh:load,
        child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,24),children:[
        Row(children:[
          ClipRRect(borderRadius:BorderRadius.circular(12),
            child:Image.asset('assets/icon/icon-512.png',width:52,height:52,fit:BoxFit.cover)),
          const SizedBox(width:12),
          const Expanded(child:Text('School Events',
            style:TextStyle(fontSize:32,fontWeight:FontWeight.w900))),
          _bell(c),
        ]),
        const SizedBox(height:8),
        Row(children:[const Icon(ExpoIcons.location_on,size:19),const SizedBox(width:6),
          Text('Your school only - ${school.isEmpty?'Saki, Oyo State':school}',
            style:const TextStyle(color:MsColors.muted,fontSize:16))]),
        const SizedBox(height:14),
        SizedBox(height:52,child:FilledButton.icon(
          onPressed:create,icon:const Icon(ExpoIcons.add_rounded,size:22),
          label:const Text('Create Event',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
          style:FilledButton.styleFrom(backgroundColor:MsColors.yellow,
            foregroundColor:MsColors.black,
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))))),
        const SizedBox(height:16),
        MsCard(padding:const EdgeInsets.all(18),radius:22,child:Column(children:[
            Row(children:[
              Text(monthName(now.month),
                style:const TextStyle(fontSize:22,fontWeight:FontWeight.w900)),
              const Spacer(),
              Text('${now.year}',style:const TextStyle(color:MsColors.muted,fontSize:17)),
              const Icon(ExpoIcons.chevron_right,color:MsColors.muted),
            ]),
            const SizedBox(height:16),
            Row(children:[for(final d in week) Expanded(child:Column(children:[
              Text(const ['MON','TUE','WED','THU','FRI','SAT','SUN'][d.weekday-1],
                style:const TextStyle(color:MsColors.muted,fontWeight:FontWeight.w700,fontSize:12)),
              const SizedBox(height:8),
              Container(width:46,height:46,alignment:Alignment.center,
                decoration:BoxDecoration(shape:BoxShape.circle,
                  color:d.day==now.day&&d.month==now.month?MsColors.black:Colors.transparent),
                child:Text('${d.day}',style:TextStyle(fontSize:20,fontWeight:FontWeight.w800,
                  color:d.day==now.day&&d.month==now.month?Colors.white:null))),
              const SizedBox(height:5),
              if(hasEvent(d)) Container(width:8,height:8,
                decoration:const BoxDecoration(color:MsColors.green,shape:BoxShape.circle))
              else const SizedBox(height:8),
            ]))]),
          ])),
        const SizedBox(height:22),
        const Text('Upcoming in your school',
          style:TextStyle(fontSize:23,fontWeight:FontWeight.w900,letterSpacing:-0.5)),
        const SizedBox(height:14),
        if(loading||error!=null) LoadState(loading:loading,error:error,onRetry:load)
        else if(events.isEmpty) const Padding(padding:EdgeInsets.all(28),
          child:Text('No school events yet. Anybody can create one.',
            textAlign:TextAlign.center,style:TextStyle(color:MsColors.muted,fontSize:16)))
        else for(var i=0;i<events.length;i++) ...[
          Builder(builder:(_){
            final e=Map<String,dynamic>.from(events[i] as Map);
            final at=e['eventAt'] is num
              ?DateTime.fromMillisecondsSinceEpoch((e['eventAt'] as num).toInt()):null;
            final isInterested=e['interested']==true;
            final cols=[const Color(0xFFFFD34D),const Color(0xFF8FE388),
              const Color(0xFFFF8A8A)];
            final col=cols[i%cols.length];
            return MsCard(padding:const EdgeInsets.all(16),radius:22,
              child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Container(width:78,height:90,alignment:Alignment.center,
                  decoration:BoxDecoration(color:col,
                    borderRadius:BorderRadius.circular(18),
                    boxShadow:const[BoxShadow(color:Color(0x1A000000),
                      blurRadius:10,offset:Offset(0,5))]),
                  child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
                    Text(at==null?'--':'${at.day}'.padLeft(2,'0'),
                      style:const TextStyle(fontSize:33,fontWeight:FontWeight.w900,
                        height:1,color:MsColors.black)),
                    Text(at==null?'':monthShort(at.month),
                      style:const TextStyle(fontWeight:FontWeight.w900,color:MsColors.black)),
                  ])),
                const SizedBox(width:16),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text('${e['title']}',
                    style:const TextStyle(fontSize:21,fontWeight:FontWeight.w900,height:1.15)),
                  const SizedBox(height:8),
                  Row(children:[const Icon(ExpoIcons.schedule,size:18),const SizedBox(width:7),
                    Expanded(child:Text('${at==null?'':clock(at)}'
                      '${'${e['note'] ?? ''}'.isNotEmpty?' - ${e['note']}':''}',
                      style:const TextStyle(fontSize:15)))]),
                  const SizedBox(height:5),
                  Row(children:[const Icon(ExpoIcons.people_outline,size:18),const SizedBox(width:7),
                    Text('${e['interestedCount'] ?? e['interested_count'] ?? 0} interested',
                      style:const TextStyle(color:MsColors.muted))]),
                  const SizedBox(height:14),
                  Row(children:[
                    Expanded(child:isInterested
                      ? FilledButton.icon(
                          style:FilledButton.styleFrom(backgroundColor:MsColors.black,
                            foregroundColor:Colors.white,
                            padding:const EdgeInsets.symmetric(vertical:13),
                            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24))),
                          onPressed:()=>interested(e),
                          icon:const Icon(ExpoIcons.check,size:19),
                          label:const Text('Interested',style:TextStyle(fontWeight:FontWeight.w900)))
                      : OutlinedButton(
                          style:OutlinedButton.styleFrom(padding:const EdgeInsets.symmetric(vertical:13),
                            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24))),
                          onPressed:()=>interested(e),
                          child:const Text('Interested',style:TextStyle(fontWeight:FontWeight.w900)))),
                    const SizedBox(width:10),
                    Expanded(child:InkWell(onTap:()=>interested(e),borderRadius:BorderRadius.circular(24),child:Container(
                      padding:const EdgeInsets.symmetric(vertical:12),
                      decoration:BoxDecoration(
                        color:isInterested?const Color(0xFFFFF0C2):MsColors.grey,
                        borderRadius:BorderRadius.circular(24)),
                      child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                        Icon(isInterested?ExpoIcons.notifications_active:ExpoIcons.notifications_none,
                          size:19,color:isInterested?MsColors.black:MsColors.muted),
                        const SizedBox(width:7),
                        Text(isInterested?'Reminder on':'Remind me',
                          style:TextStyle(fontWeight:FontWeight.w800,
                            color:isInterested?MsColors.black:MsColors.muted)),
                      ])))),
                  ]),
                ])),
              ]));
          }),
          const SizedBox(height:14),
        ],
      ]))));
  }
}
