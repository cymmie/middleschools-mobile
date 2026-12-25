
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../post/post_card.dart';
import '../menu/menu_screens.dart';
import 'package:image_picker/image_picker.dart';

/// Profile tab. Friends live inside Profile. Side menu button is
/// provided by the host shell only on this tab.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override State<ProfileScreen> createState()=>_ProfileScreenState();
}
class _ProfileScreenState extends State<ProfileScreen> {
  Map<String,dynamic>? me;
  List<dynamic> friends=[]; List<dynamic> incoming=[]; List<dynamic> discover=[];
  List<dynamic> myPosts=[];
  bool loading=true; String? error;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{
      me=await ApiClient.instance.refreshMe();
      final f=await ApiClient.instance.getJson('/api/friends');
      friends=((f as Map)['friends'] as List?)??[];
      incoming=(f['incoming'] as List?)??[];
      try{ final d=await ApiClient.instance.getJson('/api/discover');
        discover=((d as Map)['users'] as List?) ?? (d['students'] as List?) ?? (d['results'] as List?) ?? [];
      }catch(_){}
      try{ final p=await ApiClient.instance.getJson('/api/posts?scope=home');
        myPosts=(((p as Map)['posts'] as List?)??[])
          .where((e)=>'${(e as Map)['uid']}'==ApiClient.instance.myId).toList();
      }catch(_){}
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  Future<void> friendAction(String path, Map<String,dynamic> body, String ok) async {
    try{ await ApiClient.instance.postJson(path,body);
      if(mounted) snack(context,ok); load();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Widget personRow(Map<String,dynamic> u, Widget trailing) => Card(child:ListTile(
    leading:MsAvatar(name:'${u['name'] ?? 'Student'}',imageUrl:'${u['avatar'] ?? ''}'),
    title:Text('${u['name'] ?? 'Student'}',style:const TextStyle(fontWeight:FontWeight.w800)),
    subtitle:Text('${u['school'] ?? ''} ${u['class_level'] ?? u['classLevel'] ?? ''}'),
    trailing:trailing));
  @override Widget build(BuildContext c){
    if(loading||error!=null) return LoadState(loading:loading,error:error,onRetry:load);
    final u=me ?? ApiClient.instance.user ?? {};
    return RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.only(bottom:24),children:[
      Container(height:110,color:MsColors.black,
        child:const Align(alignment:Alignment.bottomCenter,child:AccentArcs())),
      const SizedBox(height:12),
      Center(child:MsAvatar(name:'${u['name'] ?? 'Student'}',imageUrl:'${u['avatar'] ?? ''}',radius:46)),
      const SizedBox(height:10),
      Center(child:VerifiedName(name:'${u['name'] ?? 'Student'}',size:22,
        badge:u['verified']==true||u['badge']!=null,
        pink:['Zenas Ayansipe','MiddleSchools','MiddleSchools Premium'].contains('${u['name']}'))),
      Center(child:Text('${u['school'] ?? ''} - ${u['class_level'] ?? u['classLevel'] ?? ''}',
        style:const TextStyle(color:MsColors.muted))),
      if('${u['bio'] ?? ''}'.isNotEmpty) Padding(padding:const EdgeInsets.fromLTRB(24,8,24,0),
        child:Text('${u['bio']}',textAlign:TextAlign.center)),
      Padding(padding:const EdgeInsets.all(16),child:Row(children:[
        Expanded(child:OutlinedButton.icon(onPressed:() async {
          final f=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85);
          if(f==null) return;
          try{ await ApiClient.instance.uploadMedia(f.path,'avatar',f.mimeType??'image/jpeg');
            if(c.mounted) snack(c,'Profile picture updated'); load();
          }catch(e){ if(c.mounted) snack(c,'$e'); }
        },icon:const Icon(Icons.photo_camera_outlined),label:const Text('Photo'))),
        const SizedBox(width:8),
        Expanded(child:OutlinedButton.icon(onPressed:() async {
          final f=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85);
          if(f==null) return;
          try{ await ApiClient.instance.uploadMedia(f.path,'cover',f.mimeType??'image/jpeg');
            if(c.mounted) snack(c,'Cover updated'); load();
          }catch(e){ if(c.mounted) snack(c,'$e'); }
        },icon:const Icon(Icons.image_outlined),label:const Text('Cover'))),
        const SizedBox(width:8),
        Expanded(child:FilledButton(onPressed:() async {
          final ctl=TextEditingController(text:'${u['bio'] ?? ''}');
          final ok=await showDialog<bool>(context:c,builder:(_)=>AlertDialog(
            title:const Text('Edit bio'),
            content:TextField(controller:ctl,maxLines:3,decoration:const InputDecoration(hintText:'About you')),
            actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
              FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Save'))]));
          if(ok==true){
            try{ await ApiClient.instance.postJson('/api/profile',{'bio':ctl.text.trim()});
              if(c.mounted) snack(c,'Profile updated'); load();
            }catch(e){ if(c.mounted) snack(c,'$e'); }
          }
        },child:const Text('Edit profile'))),
      ])),
      Padding(padding:const EdgeInsets.fromLTRB(16,0,16,4),child:FilledButton.icon(
        onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>const PremiumScreen())),
        icon:const Icon(Icons.verified),label:Text(ApiClient.instance.isPremium
          ?'Premium active':'Get MiddleSchools Premium - NGN 1,000'))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
        SectionTitle(title:'Friends (${friends.length})'),
        if(friends.isEmpty) const Text('No friends yet. Discover students below.',
          style:TextStyle(color:MsColors.muted)),
        for(final raw in friends) ...[
          personRow(Map<String,dynamic>.from(raw as Map),const Icon(Icons.chevron_right)),
          const SizedBox(height:10)],
        if(incoming.isNotEmpty) ...[
          const SectionTitle(title:'Friend requests'),
          for(final raw in incoming) ...[
            Builder(builder:(_){ final u2=Map<String,dynamic>.from(raw as Map);
              return personRow(u2,Row(mainAxisSize:MainAxisSize.min,children:[
                FilledButton(onPressed:()=>friendAction('/api/friends/respond',
                  {'userId':u2['id'],'accept':true},'Friend added'),child:const Text('Accept')),
                IconButton(onPressed:()=>friendAction('/api/friends/respond',
                  {'userId':u2['id'],'accept':false},'Request declined'),
                  icon:const Icon(Icons.close)),
              ]));}),
            const SizedBox(height:10)],
        ],
        const SectionTitle(title:'Discover students'),
        for(final raw in discover.take(20)) ...[
          Builder(builder:(_){ final u2=Map<String,dynamic>.from(raw as Map);
            final status='${u2['friendStatus'] ?? 'none'}';
            return personRow(u2, status=='friends'
              ? const Text('Friends',style:TextStyle(color:MsColors.muted,fontWeight:FontWeight.w700))
              : status=='requested'
                ? OutlinedButton(onPressed:()=>friendAction('/api/friends/cancel',
                    {'userId':u2['id']},'Request cancelled'),child:const Text('Cancel'))
                : FilledButton(onPressed:()=>friendAction('/api/friends/request',
                    {'userId':u2['id']},'Request sent'),child:const Text('Add')));}),
          const SizedBox(height:10)],
        const SectionTitle(title:'My posts'),
        if(myPosts.isEmpty) const Text('Your posts will appear here.',
          style:TextStyle(color:MsColors.muted)),
        for(final raw in myPosts) ...[
          PostCard(post:Map<String,dynamic>.from(raw as Map),onChanged:load),
          const SizedBox(height:14)],
      ])),
    ]));
  }
}
