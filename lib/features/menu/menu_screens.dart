
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../post/post_card.dart';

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
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{ final r=await ApiClient.instance.getJson('/api/clubs');
      clubs=((r as Map)['clubs'] as List?)??[];
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Groups and Clubs',style:TextStyle(fontWeight:FontWeight.w800))),
    body: loading||error!=null||clubs.isEmpty
      ? LoadState(loading:loading,error:error,onRetry:load,empty:clubs.isEmpty,emptyText:'No clubs yet.')
      : ListView(padding:const EdgeInsets.all(16),children:[
          for(final raw in clubs) ...[
            Builder(builder:(_){ final club=Map<String,dynamic>.from(raw as Map);
              final status='${club['my_status'] ?? ''}';
              return Card(child:ListTile(
                leading:const CircleAvatar(backgroundColor:MsColors.black,child:Icon(Icons.groups,color:Colors.white)),
                title:Text('${club['name']}',style:const TextStyle(fontWeight:FontWeight.w800)),
                subtitle:Text('${club['description'] ?? ''} - ${club['members'] ?? 0} members'),
                trailing: status=='approved'
                  ? const Text('Joined',style:TextStyle(color:MsColors.green,fontWeight:FontWeight.w800))
                  : status=='pending'
                    ? const Text('Pending',style:TextStyle(color:MsColors.muted,fontWeight:FontWeight.w700))
                    : FilledButton(onPressed:() async {
                        try{ await ApiClient.instance.postJson('/api/clubs/${club['id']}/join');
                          if(c.mounted) snack(c,'Join request sent'); load();
                        }catch(e){ if(c.mounted) snack(c,'$e'); }
                      },child:const Text('Join')),
              ));}),
            const SizedBox(height:10)],
        ]));
}

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});
  @override State<NotesScreen> createState()=>_NotesScreenState();
}
class _NotesScreenState extends State<NotesScreen> {
  Map<String,dynamic> data={}; bool loading=true; String? error;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{ final raw=await rootBundle.loadString('assets/data/pastquestions.json');
      data=Map<String,dynamic>.from(jsonDecode(raw) as Map);
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Notes Library',style:TextStyle(fontWeight:FontWeight.w800))),
    body: loading||error!=null||data.isEmpty
      ? LoadState(loading:loading,error:error,onRetry:load,empty:data.isEmpty,emptyText:'Notes are loading from MiddleSchools.')
      : ListView(padding:const EdgeInsets.all(16),children:[
          for(final exam in data.entries) ...[
            SectionTitle(title:exam.key),
            if(exam.value is Map)
              for(final subject in (exam.value as Map).entries) ...[
                Builder(builder:(_){
                  final v=subject.value is Map ? Map<String,dynamic>.from(subject.value as Map) : {};
                  return Card(child:ListTile(
                    leading:const Icon(Icons.menu_book_outlined,color:MsColors.green),
                    title:Text('${subject.key}',style:const TextStyle(fontWeight:FontWeight.w800)),
                    subtitle:Text('${v['years'] ?? ''}'),
                    trailing:const Icon(Icons.open_in_new),
                    onTap:() async {
                      final uri=Uri.tryParse('${v['url'] ?? ''}');
                      if(uri!=null && await canLaunchUrl(uri)) await launchUrl(uri,mode:LaunchMode.externalApplication);
                      else if(c.mounted) snack(c,'Download link unavailable');
                    },
                  ));}),
                const SizedBox(height:10)],
          ]]));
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
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('MiddleSchools Premium',style:TextStyle(fontWeight:FontWeight.w800))),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      const Card(child:Padding(padding:EdgeInsets.all(18),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('NGN 1,000 / 30 days',style:TextStyle(fontSize:24,fontWeight:FontWeight.w800)),
        SizedBox(height:10),
        Text('Blue verification badge, premium voice and video calls, animated profile picture, profile viewers, pinned post and premium pack. One-time bank transfer via Flutterwave. Renewal stacks.'),
      ]))),
      const SizedBox(height:14),
      FilledButton(onPressed:busy?null:buy,child:Text(busy?'Opening...':'Get Premium with Flutterwave')),
      const SizedBox(height:10),
      OutlinedButton(onPressed:check,child:const Text('Check payment')),
      if(status.isNotEmpty) Padding(padding:const EdgeInsets.only(top:14),
        child:Text(status,style:const TextStyle(color:MsColors.muted))),
    ]));
}
class PromoteScreen extends StatefulWidget {
  final String postId;
  const PromoteScreen({super.key,required this.postId});
  @override State<PromoteScreen> createState()=>_PromoteScreenState();
}
class _PromoteScreenState extends State<PromoteScreen> {
  int days=7; String purpose='visibility'; bool busy=false; String status='';
  static const prices={7:2500,10:3500,12:4000,15:5000,30:9000};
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
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Promote post',style:TextStyle(fontWeight:FontWeight.w800))),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      const Text('Choose duration',style:TextStyle(fontWeight:FontWeight.w800,fontSize:18)),
      const SizedBox(height:10),
      Wrap(spacing:8,children:[for(final d in prices.keys)
        ChoiceChip(label:Text('$d days - NGN ${prices[d]}'),selected:days==d,
          onSelected:(_)=>setState(()=>days=d))]),
      const SizedBox(height:18),
      const Text('Purpose',style:TextStyle(fontWeight:FontWeight.w800,fontSize:18)),
      const SizedBox(height:10),
      Wrap(spacing:8,children:[for(final p in ['visibility','like','click','visit','message','add_friend'])
        ChoiceChip(label:Text(p.replaceAll('_',' ')),selected:purpose==p,
          onSelected:(_)=>setState(()=>purpose=p))]),
      const SizedBox(height:20),
      FilledButton(onPressed:busy?null:buy,child:Text(busy?'Opening...':'Promote with Flutterwave')),
      if(status.isNotEmpty) Padding(padding:const EdgeInsets.only(top:14),
        child:Text(status,style:const TextStyle(color:MsColors.muted))),
    ]));
}
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});
  @override State<EventsScreen> createState()=>_EventsScreenState();
}
class _EventsScreenState extends State<EventsScreen> {
  List<dynamic> events=[]; bool loading=true; String? error;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{ final r=await ApiClient.instance.getJson('/api/events') as Map;
      events=(r['events'] as List?)??[];
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  Future<void> create() async {
    final title=TextEditingController(); final note=TextEditingController();
    DateTime? when;
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(
      builder:(c,setD)=>AlertDialog(title:const Text('Add school event'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          TextField(controller:title,decoration:const InputDecoration(labelText:'Event title')),
          TextField(controller:note,decoration:const InputDecoration(labelText:'Note (optional)')),
          const SizedBox(height:10),
          OutlinedButton(onPressed:() async {
            final d=await showDatePicker(context:c,firstDate:DateTime.now(),
              lastDate:DateTime.now().add(const Duration(days:365)),initialDate:DateTime.now());
            if(d!=null) setD(()=>when=d);
          },child:Text(when==null?'Choose date':'${when!.day}/${when!.month}/${when!.year}')),
        ]),
        actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Add event'))])));
    if(ok==true){
      if(title.text.trim().isEmpty||when==null){ snack(context,'Add title and date.'); return; }
      try{ await ApiClient.instance.postJson('/api/events',
        {'title':title.text.trim(),'note':note.text.trim(),
         'eventAt':when!.millisecondsSinceEpoch});
        if(mounted) snack(context,'Event added'); load();
      }catch(e){ if(mounted) snack(context,'$e'); }
    }
  }
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('School Events',style:TextStyle(fontWeight:FontWeight.w800))),
    floatingActionButton:FloatingActionButton(backgroundColor:MsColors.black,
      foregroundColor:Colors.white,onPressed:create,child:const Icon(Icons.add)),
    body: loading||error!=null||events.isEmpty
      ? LoadState(loading:loading,error:error,onRetry:load,empty:events.isEmpty,emptyText:'No school events yet. Add one.')
      : RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
          for(final raw in events) ...[Builder(builder:(_){
            final e=Map<String,dynamic>.from(raw as Map);
            final at=e['eventAt'] is num?DateTime.fromMillisecondsSinceEpoch((e['eventAt'] as num).toInt()):null;
            return Card(child:ListTile(
              leading:const Icon(Icons.event_outlined,color:MsColors.red),
              title:Text('${e['title']}',style:const TextStyle(fontWeight:FontWeight.w800)),
              subtitle:Text('${e['note'] ?? ''}${at!=null?' - ${at.day}/${at.month}/${at.year}':''} - by ${e['addedBy'] ?? ''}'),
              trailing:IconButton(
                icon:Icon(e['interested']==true?Icons.star:Icons.star_border,
                  color:e['interested']==true?MsColors.yellow:null),
                onPressed:() async {
                  try{ await ApiClient.instance.postJson('/api/events/${e['id']}/interested'); load(); }
                  catch(err){ if(c.mounted) snack(c,'$err'); }
                }),
            ));}),const SizedBox(height:10)],
        ])));
}
