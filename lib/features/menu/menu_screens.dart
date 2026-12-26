
import 'dart:convert';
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
    appBar:AppBar(title:Text(widget.title,style:const TextStyle(fontWeight:FontWeight.w800))),
    body: loading||error!=null||items.isEmpty
      ? LoadState(loading:loading,error:error,onRetry:load,empty:items.isEmpty,emptyText:widget.emptyText)
      : RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
          for(final e in items) ...[
            if(e is Map && e['text']!=null && (e['author']!=null||e['name']!=null))
              PostCard(post:Map<String,dynamic>.from(e),onChanged:load)
            else if(e is Map)
              Card(child:ListTile(
                leading:MsAvatar(name:'${e['name'] ?? e['title'] ?? widget.title}',
                  imageUrl:'${e['avatar'] ?? e['image'] ?? ''}'),
                title:Text('${e['name'] ?? e['title'] ?? ''}',style:const TextStyle(fontWeight:FontWeight.w800)),
                subtitle:Text([e['description'],e['school'],e['note'],e['points']!=null?'${e['points']} points':null,
                  e['members']!=null?'${e['members']} members':null]
                  .where((x)=>x!=null && '$x'.isNotEmpty && '$x'!='null').join(' - ')),
                trailing: e['rank']!=null ? Text('#${e['rank']}',style:const TextStyle(fontWeight:FontWeight.w800)) : null,
              ))
            else Card(child:ListTile(title:Text('$e'))),
            const SizedBox(height:10),
          ]])));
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
    if(n.contains('science')) return (Icons.science_outlined,MsColors.yellow);
    if(n.contains('press')) return (Icons.newspaper_outlined,MsColors.red);
    if(n.contains('drama')) return (Icons.theater_comedy_outlined,MsColors.green);
    if(n.contains('football')||n.contains('sport')) return (Icons.sports_soccer,MsColors.yellow);
    if(n.contains('debate')) return (Icons.forum_outlined,MsColors.red);
    if(n.contains('cultural')) return (Icons.celebration_outlined,MsColors.green);
    if(n.contains('choir')||n.contains('music')) return (Icons.music_note,MsColors.red);
    if(n.contains('jets')||n.contains('tech')||n.contains('coding')) return (Icons.settings_outlined,MsColors.yellow);
    return (Icons.groups_outlined,MsColors.green);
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
      body:SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,20),children:[
        MsSectionHeader(action:IconButton(icon:const Icon(Icons.notifications_none,size:28),
          onPressed:()=>Navigator.pop(c))),
        const SizedBox(height:14),
        const Text('Clubs and Societies',
          style:TextStyle(fontSize:32,fontWeight:FontWeight.w900)),
        Container(width:56,height:5,margin:const EdgeInsets.only(top:4,bottom:10),
          decoration:BoxDecoration(color:MsColors.yellow,borderRadius:BorderRadius.circular(3))),
        const Text('Find your people. Join a club today.',style:TextStyle(fontSize:16)),
        const SizedBox(height:6),
        Row(children:[const Icon(Icons.circle,size:10,color:MsColors.green),
          const SizedBox(width:6),
          Text('${clubs.length} clubs at your school',
            style:const TextStyle(fontWeight:FontWeight.w700))]),
        const SizedBox(height:14),
        TextField(decoration:InputDecoration(hintText:'Search clubs',
          prefixIcon:const Icon(Icons.search),
          suffixIcon:Container(margin:const EdgeInsets.all(6),
            decoration:BoxDecoration(color:MsColors.black,borderRadius:BorderRadius.circular(10)),
            child:const Icon(Icons.tune,color:Colors.white,size:20)),
          filled:true,fillColor:Colors.white,
          border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),
            borderSide:const BorderSide(color:MsColors.line)),
          enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),
            borderSide:const BorderSide(color:MsColors.line))),
          onChanged:(v)=>setState(()=>query=v)),
        const SizedBox(height:12),
        SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
          for(final f in filters) Padding(padding:const EdgeInsets.only(right:8),
            child:ChoiceChip(label:Text(f,style:TextStyle(fontWeight:FontWeight.w700,
                color:filter==f?MsColors.yellow:MsColors.black)),
              selected:filter==f,showCheckmark:false,selectedColor:MsColors.black,
              backgroundColor:Colors.white,side:const BorderSide(color:MsColors.line),
              shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)),
              onSelected:(_)=>setState(()=>filter=f))),
        ])),
        const SizedBox(height:16),
        if(loading||error!=null) LoadState(loading:loading,error:error,onRetry:load)
        else if(shown.isEmpty) const Padding(padding:EdgeInsets.all(32),
          child:Text('No clubs match yet.',textAlign:TextAlign.center,
            style:TextStyle(color:MsColors.muted)))
        else GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),
          gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount:2,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:0.82),
          itemCount:shown.length,
          itemBuilder:(_,i){
            final club=shown[i];
            final status='${club['my_status'] ?? ''}';
            final ic=iconOf('${club['name'] ?? ''}');
            return Container(padding:const EdgeInsets.all(12),
              decoration:BoxDecoration(color:Colors.white,
                borderRadius:BorderRadius.circular(18),
                border:Border.all(color:MsColors.line)),
              child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Container(width:64,height:56,
                  decoration:BoxDecoration(color:ic.$2.withValues(alpha:0.18),
                    borderRadius:BorderRadius.circular(14)),
                  child:Icon(ic.$1,size:34,color:MsColors.black)),
                const SizedBox(height:10),
                Text('${club['name']}',maxLines:1,overflow:TextOverflow.ellipsis,
                  style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
                Text('${club['description'] ?? ''}',maxLines:2,overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:MsColors.muted,fontSize:13)),
                const SizedBox(height:6),
                Row(children:[const Icon(Icons.people_outline,size:16,color:MsColors.muted),
                  const SizedBox(width:4),
                  Text('${club['members'] ?? 0} members',
                    style:const TextStyle(color:MsColors.muted,fontSize:13))]),
                const Spacer(),
                SizedBox(width:double.infinity,child:
                  status=='approved'
                    ? Container(padding:const EdgeInsets.symmetric(vertical:10),
                        decoration:BoxDecoration(color:const Color(0xFFDFF5E5),
                          borderRadius:BorderRadius.circular(12)),
                        child:const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                          Icon(Icons.check_circle_outline,size:17,color:MsColors.green),
                          SizedBox(width:6),
                          Text('Joined',style:TextStyle(color:MsColors.green,fontWeight:FontWeight.w800))]))
                    : status=='pending'
                      ? Container(padding:const EdgeInsets.symmetric(vertical:10),
                          decoration:BoxDecoration(color:MsColors.grey,borderRadius:BorderRadius.circular(12)),
                          child:const Center(child:Text('Pending',style:TextStyle(fontWeight:FontWeight.w800))))
                      : FilledButton(
                          style:FilledButton.styleFrom(backgroundColor:MsColors.yellow,
                            foregroundColor:MsColors.black,
                            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))),
                          onPressed:() async {
                            try{ await ApiClient.instance.postJson('/api/clubs/${club['id']}/join');
                              if(c.mounted) snack(c,'Join request sent'); load();
                            }catch(e){ if(c.mounted) snack(c,'$e'); }
                          },child:const Text('Join',style:TextStyle(fontWeight:FontWeight.w900)))),
              ]));
          }),
      ])));
  }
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
    return bySubject.values.where((n)=>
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
  @override Widget build(BuildContext c){
    final shown=notes;
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:0),
      body:SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,20),children:[
        MsSectionHeader(action:Row(mainAxisSize:MainAxisSize.min,children:[
          IconButton(icon:const Icon(Icons.bookmark_border,size:27),onPressed:()=>Navigator.pop(c)),
          IconButton(icon:const Icon(Icons.notifications_none,size:27),onPressed:()=>Navigator.pop(c)),
        ])),
        const Text('Learn - Share - Grow',style:TextStyle(color:MsColors.muted)),
        const SizedBox(height:16),
        Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
          const Expanded(child:Text('Notes Library',
            style:TextStyle(fontSize:34,fontWeight:FontWeight.w900))),
          Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),
            decoration:BoxDecoration(color:const Color(0xFFFFF0C2),
              borderRadius:BorderRadius.circular(24)),
            child:Row(mainAxisSize:MainAxisSize.min,children:[
              const Icon(Icons.menu_book_outlined,size:18),const SizedBox(width:6),
              Text('$totalNotes Notes',style:const TextStyle(fontWeight:FontWeight.w800))])),
        ]),
        const SizedBox(height:6),
        const Text('Download and read quality notes for every subject.',
          style:TextStyle(color:MsColors.muted,fontSize:15)),
        const SizedBox(height:14),
        TextField(decoration:InputDecoration(hintText:'Search notes and subjects',
          prefixIcon:const Icon(Icons.search),
          suffixIcon:Container(margin:const EdgeInsets.all(6),
            decoration:const BoxDecoration(color:MsColors.yellow,shape:BoxShape.circle),
            child:const Icon(Icons.tune,size:20)),
          filled:true,fillColor:Colors.white,
          border:OutlineInputBorder(borderRadius:BorderRadius.circular(28),
            borderSide:const BorderSide(color:MsColors.line)),
          enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(28),
            borderSide:const BorderSide(color:MsColors.line))),
          onChanged:(v)=>setState(()=>query=v)),
        const SizedBox(height:12),
        SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
          for(final f in filters) Padding(padding:const EdgeInsets.only(right:8),
            child:ChoiceChip(label:Text(f,style:TextStyle(fontWeight:FontWeight.w800,
                color:filter==f?Colors.white:MsColors.black)),
              selected:filter==f,showCheckmark:false,selectedColor:MsColors.black,
              backgroundColor:Colors.white,side:const BorderSide(color:MsColors.line),
              shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24)),
              onSelected:(_)=>setState(()=>filter=f))),
        ])),
        const SizedBox(height:16),
        if(loading||error!=null) LoadState(loading:loading,error:error,onRetry:load)
        else if(shown.isEmpty) const Padding(padding:EdgeInsets.all(32),
          child:Text('No notes match yet.',textAlign:TextAlign.center,
            style:TextStyle(color:MsColors.muted)))
        else for(final n in shown) ...[
          Builder(builder:(_){
            final subject='${n['subject']}';
            final col=colorOf(subject);
            final exams=(n['exams'] as List).join(' - ');
            return Container(padding:const EdgeInsets.all(14),
              decoration:BoxDecoration(color:Colors.white,
                borderRadius:BorderRadius.circular(20),
                border:Border.all(color:MsColors.line)),
              child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Container(width:72,height:84,
                  decoration:BoxDecoration(color:col.withValues(alpha:0.16),
                    borderRadius:BorderRadius.circular(16)),
                  child:Icon(Icons.menu_book,size:40,color:col)),
                const SizedBox(width:14),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Row(children:[
                    Expanded(child:Text(subject,maxLines:1,overflow:TextOverflow.ellipsis,
                      style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900))),
                    InkWell(onTap:()=>setState(()=>
                      starred.contains(subject)?starred.remove(subject):starred.add(subject)),
                      child:Icon(starred.contains(subject)?Icons.star:Icons.star_border,
                        color:MsColors.yellow,size:24)),
                    const SizedBox(width:8),
                    InkWell(onTap:()=>open(n),child:Container(
                      width:38,height:38,
                      decoration:BoxDecoration(shape:BoxShape.circle,
                        border:Border.all(color:MsColors.line)),
                      child:const Icon(Icons.download,size:20))),
                  ]),
                  const SizedBox(height:6),
                  Text('$exams${'${n['years']}'.isNotEmpty?' - ${n['years']}':''}',
                    style:const TextStyle(color:MsColors.muted,fontSize:13)),
                  const SizedBox(height:10),
                  Align(alignment:Alignment.centerRight,child:FilledButton(
                    style:FilledButton.styleFrom(backgroundColor:MsColors.green,
                      foregroundColor:Colors.white,
                      padding:const EdgeInsets.symmetric(horizontal:22,vertical:10),
                      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24))),
                    onPressed:()=>open(n),
                    child:const Row(mainAxisSize:MainAxisSize.min,children:[
                      Text('Read',style:TextStyle(fontWeight:FontWeight.w900)),
                      SizedBox(width:6),Icon(Icons.arrow_forward,size:17)]))),
                ])),
              ]));
          }),
          const SizedBox(height:12),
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
    appBar:AppBar(title:const Text('Invite Friends',style:TextStyle(fontWeight:FontWeight.w800))),
    body:Padding(padding:const EdgeInsets.all(16),child:Column(children:[
      const Card(child:Padding(padding:EdgeInsets.all(16),child:Text(
        'Invite your school friends to MiddleSchools. Share your link below.',
        style:TextStyle(height:1.4)))),
      const SizedBox(height:14),
      Card(child:ListTile(title:SelectableText(info),
        trailing:IconButton(icon:const Icon(Icons.copy),onPressed:()=>copyText(c,info)))),
    ])));
}

class MyClassesScreen extends StatelessWidget {
  const MyClassesScreen({super.key});
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('My Classes',style:TextStyle(fontWeight:FontWeight.w800))),
    body:FutureBuilder<dynamic>(
      future:ApiClient.instance.getJson('/api/communities'),
      builder:(c,snap){
        if(snap.connectionState!=ConnectionState.done) return const Center(child:CircularProgressIndicator(color:MsColors.black));
        if(snap.hasError) return LoadState(loading:false,error:'${snap.error}',onRetry:(){});
        final data=Map<String,dynamic>.from(snap.data as Map);
        final school=Map<String,dynamic>.from((data['school'] as Map?)??{});
        final klass=Map<String,dynamic>.from((data['class'] as Map?)??{});
        return ListView(padding:const EdgeInsets.all(16),children:[
          Card(child:ListTile(leading:const Icon(Icons.school_outlined),
            title:Text('${school['name'] ?? 'School'}',style:const TextStyle(fontWeight:FontWeight.w800)),
            subtitle:Text('${school['memberCount'] ?? ''} members'))),
          const SizedBox(height:10),
          Card(child:ListTile(leading:const Icon(Icons.groups_outlined),
            title:Text('${klass['name'] ?? 'Class'}',style:const TextStyle(fontWeight:FontWeight.w800)),
            subtitle:Text('${klass['memberCount'] ?? ''} classmates'))),
        ]);
      }));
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
  Widget feature(IconData icon,Color tint,String title,String body,Widget trailing)=>
    Container(padding:const EdgeInsets.all(16),
      decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(20),
        border:Border.all(color:MsColors.line)),
      child:Row(children:[
        Container(width:58,height:58,
          decoration:BoxDecoration(color:tint.withValues(alpha:0.18),shape:BoxShape.circle),
          child:Icon(icon,size:30,color:MsColors.black)),
        const SizedBox(width:14),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(title,style:const TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
          const SizedBox(height:4),
          Text(body,style:const TextStyle(color:MsColors.muted,height:1.35)),
        ])),
        const SizedBox(width:10),trailing,
      ]));
  @override Widget build(BuildContext c)=>Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:4),
    body:SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,20),children:[
      MsSectionHeader(action:IconButton(icon:const Icon(Icons.notifications_none,size:28),
        onPressed:()=>Navigator.pop(c))),
      const SizedBox(height:14),
      Container(padding:const EdgeInsets.all(20),
        decoration:BoxDecoration(color:MsColors.black,borderRadius:BorderRadius.circular(24)),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Container(width:72,height:72,
              decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),
                border:Border.all(color:MsColors.yellow,width:2)),
              child:ClipRRect(borderRadius:BorderRadius.circular(18),
                child:Image.asset('assets/icon/icon-512.png',fit:BoxFit.cover))),
            const SizedBox(width:16),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:4),
                decoration:BoxDecoration(borderRadius:BorderRadius.circular(16),
                  border:Border.all(color:MsColors.yellow)),
                child:const Row(mainAxisSize:MainAxisSize.min,children:[
                  Icon(Icons.workspace_premium,size:15,color:MsColors.yellow),
                  SizedBox(width:5),
                  Text('PREMIUM',style:TextStyle(color:MsColors.yellow,
                    fontWeight:FontWeight.w900,fontSize:12,letterSpacing:1.2))])),
              const SizedBox(height:10),
              const Text('MiddleSchools',maxLines:1,softWrap:false,style:TextStyle(color:Colors.white,
                fontSize:25,fontWeight:FontWeight.w900,height:1.05)),
              const Text('Premium',style:TextStyle(color:MsColors.yellow,
                fontSize:25,fontWeight:FontWeight.w900,height:1.05)),
            ])),
            const Icon(Icons.workspace_premium,color:MsColors.yellow,size:40),
          ]),
          const SizedBox(height:14),
          const Text('Unlock more ways to learn, connect and stand out.',
            style:TextStyle(color:Colors.white70,fontSize:16,height:1.35)),
          const SizedBox(height:18),
          Row(children:[
            Container(width:4,height:40,color:MsColors.yellow),
            const SizedBox(width:12),
            const Text('₦1,000',style:TextStyle(color:Colors.white,
              fontSize:34,fontWeight:FontWeight.w900)),
            const Text(' / 30 days',style:TextStyle(color:Colors.white70,fontSize:17)),
          ]),
        ])),
      const SizedBox(height:16),
      feature(Icons.verified,const Color(0xFF1D9BF0),'Blue verification badge',
        "Get a blue checkmark next to your name so classmates and teachers know it's you.",
        const Icon(Icons.verified,color:Color(0xFF1D9BF0),size:30)),
      const SizedBox(height:12),
      feature(Icons.video_call_outlined,MsColors.yellow,'Premium voice and video calls',
        'Crystal-clear voice and video calls with friends and classmates.',
        const Row(mainAxisSize:MainAxisSize.min,children:[
          Icon(Icons.call,size:24),SizedBox(width:8),Icon(Icons.videocam,size:26)])),
      const SizedBox(height:12),
      feature(Icons.emoji_emotions_outlined,MsColors.red,'Premium stickers',
        'Exclusive colourful sticker packs for chats and moments.',
        const Icon(Icons.star,color:MsColors.yellow,size:34)),
      const SizedBox(height:12),
      feature(Icons.person_outline,MsColors.green,'Animated profile picture',
        'Make your profile move with GIFs and animated avatars.',
        const Icon(Icons.play_circle_fill,color:MsColors.yellow,size:38)),
      const SizedBox(height:12),
      feature(Icons.palette_outlined,MsColors.yellow,'Premium profile themes',
        'Personalise your profile with exclusive colours and styles.',
        Row(mainAxisSize:MainAxisSize.min,children:[
          for(final col in [MsColors.black,MsColors.yellow,MsColors.red,MsColors.green])
            Container(width:24,height:24,margin:const EdgeInsets.only(left:2),
              decoration:BoxDecoration(color:col,shape:BoxShape.circle,
                border:Border.all(color:Colors.white,width:2)))])),
      const SizedBox(height:18),
      FilledButton(
        style:FilledButton.styleFrom(backgroundColor:MsColors.black,
          foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:18),
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(28))),
        onPressed:busy?null:buy,
        child:Text(busy?'Opening...':'Get Premium - ₦1,000 / 30 days',
          style:const TextStyle(fontSize:18,fontWeight:FontWeight.w900))),
      const SizedBox(height:10),
      OutlinedButton(onPressed:check,child:const Text('Check payment')),
      const SizedBox(height:12),
      const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
        Icon(Icons.lock_outline,size:16,color:MsColors.muted),SizedBox(width:6),
        Text('Pay securely. Cancel anytime.',style:TextStyle(color:MsColors.muted))]),
      if(status.isNotEmpty) Padding(padding:const EdgeInsets.only(top:14),
        child:Text(status,style:const TextStyle(color:MsColors.muted))),
    ])));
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
    ('like','Like',Icons.favorite,MsColors.red),
    ('visibility','Visibility',Icons.visibility_outlined,MsColors.black),
    ('click','Click',Icons.ads_click,MsColors.black),
    ('visit','Visit',Icons.location_on,MsColors.red),
    ('message','Message',Icons.mode_comment,MsColors.green),
    ('add_friend','Add friend',Icons.person_add_outlined,MsColors.black),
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
      MsSectionHeader(action:IconButton(icon:const Icon(Icons.help_outline,size:28),
        onPressed:()=>snack(c,'Promote reaches more students inside MiddleSchools.'))),
      const SizedBox(height:18),
      Row(children:[
        InkWell(onTap:()=>Navigator.pop(c),customBorder:const CircleBorder(),
          child:Container(width:46,height:46,
            decoration:BoxDecoration(shape:BoxShape.circle,color:Colors.white,
              border:Border.all(color:MsColors.line)),
            child:const Icon(Icons.arrow_back_ios_new,size:20))),
        const SizedBox(width:14),
        const Text('Promote',style:TextStyle(fontSize:36,fontWeight:FontWeight.w900)),
      ]),
      const Padding(padding:EdgeInsets.only(left:60,top:4),
        child:Text('Promote your post inside MiddleSchools.',
          style:TextStyle(color:MsColors.muted,fontSize:16))),
      const SizedBox(height:24),
      const Text('What do you want?',style:TextStyle(fontSize:21,fontWeight:FontWeight.w900)),
      const SizedBox(height:12),
      GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),
        gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount:3,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:1.25),
        itemCount:purposes.length,
        itemBuilder:(_,i){
          final p=purposes[i];
          final selected=purpose==p.$1;
          return InkWell(onTap:()=>setState(()=>purpose=p.$1),
            borderRadius:BorderRadius.circular(16),
            child:Container(
              decoration:BoxDecoration(
                color:selected?const Color(0xFFFFF6DC):Colors.white,
                borderRadius:BorderRadius.circular(16),
                border:Border.all(color:selected?MsColors.black:MsColors.line,
                  width:selected?1.6:1)),
              child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
                Icon(p.$3,size:32,color:p.$4),
                const SizedBox(height:8),
                Text(p.$2,style:const TextStyle(fontSize:16,fontWeight:FontWeight.w700)),
              ])));
        }),
      const SizedBox(height:24),
      Row(children:[
        const Expanded(child:Text('Choose duration',
          style:TextStyle(fontSize:21,fontWeight:FontWeight.w900))),
        Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:6),
          decoration:BoxDecoration(color:const Color(0xFFFFF0C2),
            borderRadius:BorderRadius.circular(16)),
          child:const Text('Best value on 30 days',
            style:TextStyle(fontSize:12,fontWeight:FontWeight.w800))),
      ]),
      const SizedBox(height:12),
      for(final d in prices.keys) ...[
        InkWell(onTap:()=>setState(()=>days=d),borderRadius:BorderRadius.circular(18),
          child:Container(padding:const EdgeInsets.all(16),
            decoration:BoxDecoration(
              color:days==d?const Color(0xFFEAF8EE):Colors.white,
              borderRadius:BorderRadius.circular(18),
              border:Border.all(color:days==d?MsColors.green:MsColors.line,
                width:days==d?1.6:1)),
            child:Row(children:[
              Container(width:48,height:48,
                decoration:BoxDecoration(
                  color:(d==7||d==30?MsColors.green:d==12?MsColors.red:MsColors.yellow)
                    .withValues(alpha:0.16),
                  borderRadius:BorderRadius.circular(12)),
                child:Icon(Icons.calendar_month_outlined,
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
              Text(money(prices[d]!),style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
              const SizedBox(width:12),
              Icon(days==d?Icons.check_circle:Icons.radio_button_unchecked,
                color:days==d?MsColors.green:MsColors.muted,size:28),
            ]))),
        const SizedBox(height:10),
      ],
      Container(padding:const EdgeInsets.all(14),
        decoration:BoxDecoration(color:const Color(0xFFEAF8EE),
          borderRadius:BorderRadius.circular(14)),
        child:const Row(children:[
          Icon(Icons.people_outline,color:MsColors.green),SizedBox(width:10),
          Expanded(child:Text('Reach more students in your school and beyond.',
            style:TextStyle(fontWeight:FontWeight.w700)))])),
      const SizedBox(height:16),
      FilledButton(
        style:FilledButton.styleFrom(backgroundColor:MsColors.yellow,
          foregroundColor:MsColors.black,padding:const EdgeInsets.symmetric(vertical:18),
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))),
        onPressed:busy?null:buy,
        child:Text(busy?'Opening...':'Promote now',
          style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900))),
      const SizedBox(height:12),
      const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
        Icon(Icons.verified_user_outlined,size:16,color:MsColors.green),SizedBox(width:6),
        Text('You can pause or stop anytime.',style:TextStyle(color:MsColors.muted))]),
      if(status.isNotEmpty) Padding(padding:const EdgeInsets.only(top:14),
        child:Text(status,style:const TextStyle(color:MsColors.muted))),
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
          IconButton(icon:const Icon(Icons.notifications_none,size:29),
            onPressed:()=>Navigator.push(c,MaterialPageRoute(
              builder:(_)=>const NotificationsScreen()))),
        ]),
        const SizedBox(height:8),
        Row(children:[const Icon(Icons.location_on,size:19),const SizedBox(width:6),
          Text('Your school only - ${school.isEmpty?'Saki, Oyo State':school}',
            style:const TextStyle(color:MsColors.muted,fontSize:16))]),
        const SizedBox(height:14),
        Align(alignment:Alignment.centerLeft,child:FilledButton.icon(
          onPressed:create,icon:const Icon(Icons.add,size:19),
          label:const Text('Create event',style:TextStyle(fontWeight:FontWeight.w900)),
          style:FilledButton.styleFrom(backgroundColor:MsColors.black,
            foregroundColor:Colors.white,
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24))))),
        const SizedBox(height:16),
        Container(padding:const EdgeInsets.all(18),
          decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(22),
            border:Border.all(color:MsColors.line)),
          child:Column(children:[
            Row(children:[
              Text(monthName(now.month),
                style:const TextStyle(fontSize:22,fontWeight:FontWeight.w900)),
              const Spacer(),
              Text('${now.year}',style:const TextStyle(color:MsColors.muted,fontSize:17)),
              const Icon(Icons.chevron_right,color:MsColors.muted),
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
                  color:d.day==now.day&&d.month==now.month?Colors.white:MsColors.black))),
              const SizedBox(height:5),
              if(hasEvent(d)) Container(width:8,height:8,
                decoration:const BoxDecoration(color:MsColors.green,shape:BoxShape.circle))
              else const SizedBox(height:8),
            ]))]),
          ])),
        const SizedBox(height:22),
        const Row(children:[
          Expanded(child:Text('Upcoming in your school',
            style:TextStyle(fontSize:23,fontWeight:FontWeight.w900))),
          Text('See all',style:TextStyle(fontWeight:FontWeight.w700)),
          Icon(Icons.chevron_right),
        ]),
        const SizedBox(height:14),
        if(loading||error!=null) LoadState(loading:loading,error:error,onRetry:load)
        else if(events.isEmpty) const Padding(padding:EdgeInsets.all(28),
          child:Text('No school events yet. Anybody can create one with +.',
            textAlign:TextAlign.center,style:TextStyle(color:MsColors.muted,fontSize:16)))
        else for(var i=0;i<events.length;i++) ...[
          Builder(builder:(_){
            final e=Map<String,dynamic>.from(events[i] as Map);
            final at=e['eventAt'] is num
              ?DateTime.fromMillisecondsSinceEpoch((e['eventAt'] as num).toInt()):null;
            final isInterested=e['interested']==true;
            final cols=[MsColors.yellow,MsColors.green,MsColors.red];
            final col=cols[i%cols.length];
            return Container(padding:const EdgeInsets.all(16),
              decoration:BoxDecoration(color:Colors.white,
                borderRadius:BorderRadius.circular(22),
                border:Border.all(color:MsColors.line)),
              child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Container(width:78,height:88,alignment:Alignment.center,
                  decoration:BoxDecoration(color:col.withValues(alpha:0.5),
                    borderRadius:BorderRadius.circular(18)),
                  child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
                    Text(at==null?'--':'${at.day}'.padLeft(2,'0'),
                      style:const TextStyle(fontSize:32,fontWeight:FontWeight.w900,height:1)),
                    Text(at==null?'':monthShort(at.month),
                      style:const TextStyle(fontWeight:FontWeight.w900)),
                  ])),
                const SizedBox(width:16),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text('${e['title']}',
                    style:const TextStyle(fontSize:21,fontWeight:FontWeight.w900,height:1.15)),
                  const SizedBox(height:8),
                  Row(children:[const Icon(Icons.schedule,size:18),const SizedBox(width:7),
                    Expanded(child:Text('${at==null?'':clock(at)}'
                      '${'${e['note'] ?? ''}'.isNotEmpty?' - ${e['note']}':''}',
                      style:const TextStyle(fontSize:15)))]),
                  const SizedBox(height:5),
                  Row(children:[const Icon(Icons.people_outline,size:18),const SizedBox(width:7),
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
                          icon:const Icon(Icons.check,size:19),
                          label:const Text('Interested',style:TextStyle(fontWeight:FontWeight.w900)))
                      : OutlinedButton(
                          style:OutlinedButton.styleFrom(foregroundColor:MsColors.black,
                            padding:const EdgeInsets.symmetric(vertical:13),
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
                        Icon(isInterested?Icons.notifications_active:Icons.notifications_none,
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
