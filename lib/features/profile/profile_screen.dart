
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../post/post_card.dart';
import '../menu/menu_screens.dart';
import '../friends/friends_screen.dart';
import '../create_post/create_post_screen.dart';
import 'package:flutter/services.dart';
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
  Future<void> editProfile(Map<String,dynamic> u) async {
    final ctl=TextEditingController(text:'${u['bio'] ?? ''}');
    final ok=await showDialog<bool>(context:context,builder:(_)=>AlertDialog(
      title:const Text('Edit profile'),
      content:TextField(controller:ctl,maxLines:3,decoration:const InputDecoration(hintText:'About you')),
      actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('Save'))]));
    if(ok==true){
      try{await ApiClient.instance.postJson('/api/profile',{'bio':ctl.text.trim()});
        if(mounted) snack(context,'Profile updated'); load();
      }catch(e){if(mounted) snack(context,'$e');}
    }
  }
  Future<void> pickUpload(String kind) async {
    final f=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85);
    if(f==null) return;
    try{await ApiClient.instance.uploadMedia(f.path,kind,f.mimeType??'image/jpeg');
      if(mounted) snack(context,kind=='avatar'?'Profile picture updated':'Cover updated'); load();
    }catch(e){if(mounted) snack(context,'$e');}
  }
  Widget stat(String value,String label)=>Expanded(child:Column(children:[
    Text(value,style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
    Text(label,style:const TextStyle(color:MsColors.muted,fontSize:12)),
  ]));
  @override Widget build(BuildContext c){
    if(loading||error!=null) return LoadState(loading:loading,error:error,onRetry:load);
    final u=me ?? ApiClient.instance.user ?? {};
    final cover=ApiClient.instance.mediaUrl(u['cover'] ?? u['cover_key']);
    final isAdmin=['Zenas Ayansipe','MiddleSchools'].contains('${u['name']}');
    return RefreshIndicator(onRefresh:load,child:ListView(
      padding:const EdgeInsets.only(bottom:24),children:[
      Stack(clipBehavior:Clip.none,children:[
        Container(height:190,width:double.infinity,color:MsColors.black,
          child:cover.isNotEmpty?Image.network(cover,fit:BoxFit.cover,
            errorBuilder:(_,__,___)=>const SizedBox.shrink())
          :CustomPaint(painter:_CoverPainter())),
        Positioned(top:14,right:16,child:Container(
          padding:const EdgeInsets.symmetric(horizontal:10,vertical:6),
          decoration:BoxDecoration(color:const Color(0xCC000000),
            borderRadius:BorderRadius.circular(9)),
          child:const Row(mainAxisSize:MainAxisSize.min,children:[
            Icon(Icons.emoji_events,color:MsColors.yellow,size:15),SizedBox(width:5),
            Text('CLASS OF 2025',style:TextStyle(color:Colors.white,
              fontSize:11,fontWeight:FontWeight.w900))])),
        ),
        Positioned(right:16,bottom:18,child:Material(color:Colors.white,
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10)),
          child:IconButton(icon:const Icon(Icons.photo_camera_outlined),
            tooltip:'Change cover',onPressed:()=>pickUpload('cover')))),
        Positioned(left:18,bottom:-42,child:Stack(children:[
          Container(decoration:BoxDecoration(shape:BoxShape.circle,
            border:Border.all(color:Colors.white,width:4)),
            child:MsAvatar(name:'${u['name'] ?? 'Student'}',
              imageUrl:'${u['avatar'] ?? ''}',radius:48)),
          Positioned(right:0,bottom:2,child:Container(
            padding:const EdgeInsets.all(5),
            decoration:const BoxDecoration(color:MsColors.pink,shape:BoxShape.circle),
            child:const Icon(Icons.emoji_events,color:Colors.white,size:16))),
        ])),
      ]),
      const SizedBox(height:50),
      Padding(padding:const EdgeInsets.symmetric(horizontal:18),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Expanded(child:VerifiedName(name:'${u['name'] ?? 'Student'}',size:25,
            badge:hasVerifiedBadge(u)||isAdmin,pink:isPinkBadge('${u['name']}')||isAdmin)),
          CircleAvatar(backgroundColor:MsColors.black,
            child:IconButton(icon:const Icon(Icons.share_outlined,color:Colors.white,size:19),
              tooltip:'Share profile',
              onPressed:() async {
                await Clipboard.setData(ClipboardData(
                  text:'https://middleschools.pages.dev/u/${ApiClient.instance.myId}'));
                if(c.mounted) snack(c,'Profile link copied');
              })),
        ]),
        const SizedBox(height:7),
        Wrap(spacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
          if(isAdmin) Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:4),
            decoration:BoxDecoration(color:MsColors.black,borderRadius:BorderRadius.circular(12)),
            child:const Text('Admin',style:TextStyle(color:Colors.white,
              fontSize:11,fontWeight:FontWeight.w800))),
          Text('${u['school'] ?? ''} - ${u['class_level'] ?? u['classLevel'] ?? ''}',
            style:const TextStyle(fontWeight:FontWeight.w700)),
        ]),
        const SizedBox(height:6),
        Text('Saki, Nigeria - Member since 2023',
          style:const TextStyle(color:MsColors.muted,fontSize:12)),
        if('${u['bio'] ?? ''}'.isNotEmpty) Padding(
          padding:const EdgeInsets.only(top:8),child:Text('${u['bio']}')),
        const SizedBox(height:18),
        Row(children:[
          stat('${friends.length}','Friends'),
          stat('${myPosts.length}','Posts'),
          stat('${discover.length}','Classmates'),
        ]),
        const SizedBox(height:16),
        Row(children:[
          Expanded(child:FilledButton.icon(onPressed:()=>editProfile(u),
            icon:const Icon(Icons.edit_outlined,size:18),label:const Text('Edit Profile'))),
          const SizedBox(width:10),
          Expanded(child:OutlinedButton.icon(onPressed:() async {
              await Clipboard.setData(ClipboardData(
                text:'https://middleschools.pages.dev/u/${ApiClient.instance.myId}'));
              if(c.mounted) snack(c,'Profile link copied');
            },icon:const Icon(Icons.share_outlined,size:18),
            label:const Text('Share Profile'))),
          const SizedBox(width:8),
          OutlinedButton(onPressed:()=>pickUpload('avatar'),
            child:const Icon(Icons.more_horiz)),
        ]),
        const SizedBox(height:14),
        FilledButton.icon(onPressed:()=>Navigator.push(c,MaterialPageRoute(
            builder:(_)=>const PremiumScreen())),
          icon:const Icon(Icons.verified),
          label:Text(ApiClient.instance.isPremium?'Premium active'
            :'Get MiddleSchools Premium - NGN 1,000'),
          style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(46))),
        const SizedBox(height:22),
        Row(children:[const Expanded(child:Text('Friends',
          style:TextStyle(fontSize:19,fontWeight:FontWeight.w900))),
          TextButton(onPressed:()=>Navigator.push(c,MaterialPageRoute(
            builder:(_)=>const FriendsScreen())),
            child:const Text('See all  ->'))]),
        Text('${friends.length} friends',style:const TextStyle(color:MsColors.muted,fontSize:12)),
        const SizedBox(height:12),
        if(friends.isEmpty) const Text('No friends yet. Discover students in Friends.',
          style:TextStyle(color:MsColors.muted))
        else Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          for(final raw in friends.take(4)) Expanded(child:Builder(builder:(_){
            final f=Map<String,dynamic>.from(raw as Map);
            return Column(children:[
              MsAvatar(name:'${f['name'] ?? 'Student'}',imageUrl:'${f['avatar'] ?? ''}',
                radius:34,online:f['online']==true),
              const SizedBox(height:6),
              Text('${f['name'] ?? ''}'.split(' ').first,
                style:const TextStyle(fontWeight:FontWeight.w800,fontSize:13),
                maxLines:1,overflow:TextOverflow.ellipsis),
              Text('${f['class_level'] ?? f['classLevel'] ?? ''}',
                style:const TextStyle(color:MsColors.muted,fontSize:11)),
            ]);
          })),
        ]),
        if(friends.isNotEmpty) Card(margin:const EdgeInsets.only(top:14),
          child:ListTile(dense:true,
            leading:const Icon(Icons.groups_outlined),
            title:Text('Mutual friends: ${friends.take(2).map((e)=>'${(e as Map)['name']}'.split(' ').first).join(', ')}'
              '${friends.length>2?' + ${friends.length-2} others':''}',
              style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600)),
            trailing:const Icon(Icons.chevron_right),
            onTap:()=>Navigator.push(c,MaterialPageRoute(
              builder:(_)=>const FriendsScreen())))),
        const SizedBox(height:22),
        Row(children:[
          const Text('Friend Requests',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
          if(incoming.isNotEmpty) Container(margin:const EdgeInsets.only(left:8),
            padding:const EdgeInsets.symmetric(horizontal:8,vertical:2),
            decoration:BoxDecoration(color:MsColors.red,borderRadius:BorderRadius.circular(11)),
            child:Text('${incoming.length}',style:const TextStyle(
              color:Colors.white,fontWeight:FontWeight.w900,fontSize:11))),
          const Spacer(),
          TextButton(onPressed:()=>Navigator.push(c,MaterialPageRoute(
            builder:(_)=>const FriendsScreen())),
            child:const Text('View all',style:TextStyle(color:MsColors.red))),
        ]),
        Text('${incoming.length} pending requests',
          style:const TextStyle(color:MsColors.muted,fontSize:12)),
        const SizedBox(height:10),
        if(incoming.isEmpty) const Text('No pending friend requests.',
          style:TextStyle(color:MsColors.muted)),
        for(final raw in incoming.take(3)) Builder(builder:(_){
          final f=Map<String,dynamic>.from(raw as Map);
          return Padding(padding:const EdgeInsets.only(bottom:12),child:Row(children:[
            MsAvatar(name:'${f['name'] ?? 'Student'}',imageUrl:'${f['avatar'] ?? ''}',radius:24),
            const SizedBox(width:11),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('${f['name'] ?? 'Student'}',style:const TextStyle(fontWeight:FontWeight.w800)),
              Text('${f['school'] ?? ''}',style:const TextStyle(
                color:MsColors.muted,fontSize:12)),
            ])),
            FilledButton(onPressed:()=>friendAction('/api/friends/respond',
              {'userId':f['id'],'accept':true},'Friend added'),
              style:FilledButton.styleFrom(backgroundColor:MsColors.red),
              child:const Text('Accept')),
            const SizedBox(width:8),
            OutlinedButton(onPressed:()=>friendAction('/api/friends/respond',
              {'userId':f['id'],'accept':false},'Request declined'),
              child:const Text('Decline')),
          ]));
        }),
        const SizedBox(height:14),
        Row(children:[const Expanded(child:Text('Posts',
          style:TextStyle(fontSize:20,fontWeight:FontWeight.w900))),
          TextButton.icon(onPressed:()=>Navigator.push(c,MaterialPageRoute(
              builder:(_)=>const CreatePostScreen())),
            icon:const Icon(Icons.add),label:const Text('New Post'))]),
        Container(width:42,height:3,color:MsColors.yellow),
        const SizedBox(height:14),
        if(myPosts.isEmpty) const Text('Your posts will appear here.',
          style:TextStyle(color:MsColors.muted)),
        for(final raw in myPosts) ...[
          PostCard(post:Map<String,dynamic>.from(raw as Map),onChanged:load),
          const SizedBox(height:14)],
      ])),
    ]));
  }
}
class _CoverPainter extends CustomPainter {
  @override void paint(Canvas canvas,Size size){
    canvas.drawRect(Offset.zero&size,Paint()..color=MsColors.black);
    canvas.drawPath(Path()..moveTo(0,size.height)..lineTo(size.width*0.48,0)
      ..lineTo(size.width*0.72,0)..lineTo(size.width*0.24,size.height)..close(),
      Paint()..color=MsColors.yellow);
    canvas.drawPath(Path()..moveTo(size.width*0.72,0)..lineTo(size.width,0)
      ..lineTo(size.width,size.height)..lineTo(size.width*0.48,size.height)..close(),
      Paint()..color=const Color(0xFF2A2118));
  }
  @override bool shouldRepaint(covariant CustomPainter old)=>false;
}
