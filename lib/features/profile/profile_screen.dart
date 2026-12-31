
import 'dart:io';
import 'package:flutter/material.dart';
import '../../host/expo_icons.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../../host/lite_media.dart';
import '../../host/media_cache.dart';
import '../post/post_card.dart';
import '../feed/feed_screen.dart'
    show PromotedCard, msPromoteProfilePosts,
        msPromoteProfilePromotions;
import '../menu/menu_screens.dart';
import '../friends/friends_screen.dart';
import '../create_post/create_post_screen.dart';
import '../chats/chats_screen.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// Correction 10: tapping a student's avatar or name anywhere
/// (Home, School, Class, comments, chat, notifications) opens
/// that student's profile, exactly like the PWA.
void openUserProfile(BuildContext context, Map<String,dynamic> user) {
  final id='${user['id'] ?? user['uid'] ?? user['user_id'] ?? ''}';
  final name='${user['name'] ?? ''}';
  if(id.isEmpty && name.isEmpty) return;
  Navigator.push(context,MaterialPageRoute(builder:(_)=>
    UserProfileScreen(user:user,userId:id.isEmpty?null:id,
      name:name.isEmpty?null:name)));
}

/// Merge a freshly fetched profile over what is already known
/// without letting a null/empty avatar or cover from one endpoint
/// (search rows carry no cover; some rows carry avatar:null) erase
/// a real picture another endpoint already gave us. That overwrite
/// blanked the visiting-profile picture.
Map<String,dynamic> mergeProfileUser(Map<String,dynamic> base,
    Map<String,dynamic> incoming) {
  final out={...base,...incoming};
  for(final field in ['avatar','cover','avatar_key','cover_key']){
    final v='${incoming[field] ?? ''}'.trim();
    if(v.isEmpty || v=='null') {
      if(base[field]!=null) out[field]=base[field];
      else out.remove(field);
    }
  }
  return out;
}

/// Correction 2: the profile header is four separate lines,
/// full name, then school alone, then class alone, then
/// city and state alone, because a long school name needs
/// the whole line and must never squeeze the class onto it.
/// The badge stays beside the name, the Admin pill stays
/// beside the name on the student's own profile, and the
/// crown on the picture, stats and buttons are untouched.
/// An empty school or class (official accounts) drops only
/// its own line.
class MsProfileHeaderLines extends StatelessWidget {
  final String name; final bool badge; final bool pink;
  final String school; final String klass; final bool admin;
  const MsProfileHeaderLines({super.key,required this.name,
    this.badge=false,this.pink=false,this.school='',
    this.klass='',this.admin=false});
  @override Widget build(BuildContext c)=>Column(
    crossAxisAlignment:CrossAxisAlignment.start,children:[
    Row(children:[
      Flexible(child:VerifiedName(name:name,size:27,
        badge:badge,pink:pink)),
      if(admin) ...[
        const SizedBox(width:8),
        Container(padding:const EdgeInsets.symmetric(
            horizontal:9,vertical:4),
          decoration:BoxDecoration(color:MsColors.black,
            borderRadius:BorderRadius.circular(12)),
          child:const Row(mainAxisSize:MainAxisSize.min,children:[
            Icon(ExpoIcons.workspace_premium_rounded,
              color:MsColors.pink,size:13),
            SizedBox(width:4),
            Text('Admin',style:TextStyle(color:Colors.white,
              fontSize:11,fontWeight:FontWeight.w900))])),
      ],
    ]),
    if(school.trim().isNotEmpty) ...[
      const SizedBox(height:7),
      Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Icon(ExpoIcons.school_outlined,size:16,
          color:MsColors.muted),
        const SizedBox(width:5),
        Expanded(child:Text(school.trim(),
          style:const TextStyle(fontWeight:FontWeight.w800,
            fontSize:13.5))),
      ]),
    ],
    if(klass.trim().isNotEmpty) ...[
      const SizedBox(height:7),
      Row(children:[
        const Icon(ExpoIcons.groups_outlined,size:16,
          color:MsColors.muted),
        const SizedBox(width:5),
        Expanded(child:Text(klass.trim(),
          style:const TextStyle(fontWeight:FontWeight.w800,
            fontSize:13.5))),
      ]),
    ],
    const SizedBox(height:7),
    const Row(children:[
      Icon(ExpoIcons.location_on_rounded,size:15,
        color:MsColors.yellow),
      SizedBox(width:4),
      Text('Saki, Oyo State',
        style:TextStyle(color:MsColors.muted,fontSize:12.5,
          fontWeight:FontWeight.w600)),
    ]),
  ]);
}

/// PWA watchword: Edit Bio edits the bio only (POST /api/profile
/// {bio}, 160 characters max). Name and school/class can never
/// be changed here; picture/cover live in the three-dots menu.
Future<void> msEditBio(BuildContext context,Map<String,dynamic> u,VoidCallback onDone) async {
  final ctl=TextEditingController(text:'${u['bio'] ?? ''}');
  final bio=await showDialog<String>(context:context,builder:(d)=>
    AlertDialog(title:const Text('Edit Bio',
        style:TextStyle(fontWeight:FontWeight.w900)),
      content:TextField(controller:ctl,maxLength:160,maxLines:3,
        autofocus:true,
        decoration:const InputDecoration(
          hintText:'Write a short bio')),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(d),
          child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(d,ctl.text.trim()),
          style:FilledButton.styleFrom(backgroundColor:MsColors.black,
            foregroundColor:Colors.white),
          child:const Text('Save',style:TextStyle(fontWeight:FontWeight.w900))),
      ]));
  if(bio==null) return;
  try{
    await ApiClient.instance.postJson('/api/profile',{'bio':bio});
    if(context.mounted) snack(context,'Bio updated');
    onDone();
  }catch(e){ if(context.mounted) snack(context,'$e'); }
}
Future<void> msCopyProfileLink(BuildContext context,String name) async {
  await Clipboard.setData(ClipboardData(text:msProfileLink(name)));
  if(context.mounted) snack(context,'Profile link copied');
}
/// Replacing picture/cover uploads with kind avatar/cover; the
/// backend stores the new R2 object and deletes the old one.
/// Picture or looping video (Premium animated picture/cover).
Future<void> msPickUploadProfileMedia(BuildContext context,String kind,Map<String,dynamic>? current,VoidCallback onDone) async {
  bool? video;
  await showActionSheet(context,[
    (ExpoIcons.image_outlined,'Choose picture',() async { video=false; }),
    (ExpoIcons.videocam_outlined,'Choose video',() async { video=true; }),
  ]);
  if(video==null || !context.mounted) return;
  final picker=ImagePicker();
  // No imageQuality/maxWidth resize here: re-encoding a GIF or
  // animated WebP profile picture/banner to a still JPEG was
  // killing the Premium animation before upload. The original
  // file uploads as picked; the server caps picture/cover at
  // 5MB and gates animated media to Premium.
  final f=video!
    ? await picker.pickVideo(source:ImageSource.gallery)
    : await picker.pickImage(source:ImageSource.gallery);
  if(f==null) return;
  final ext=f.path.split('.').last.toLowerCase();
  final mime=f.mimeType ?? (video!
    ? (ext=='webm'?'video/webm':ext=='mov'?'video/quicktime':'video/mp4')
    : (ext=='png'?'image/png':ext=='gif'?'image/gif':
       ext=='webp'?'image/webp':ext=='heic'?'image/heic':
       ext=='heif'?'image/heif':'image/jpeg'));
  if(!video! && await File(f.path).length()>5*1024*1024){
    if(context.mounted) snack(context,
      'That picture is too big - 5MB max. Choose a smaller picture or a short animated loop.');
    return;
  }
  try{
    // Lite: a video picture/cover compresses on the phone first
    // (LowQuality 24fps MP4, no poster upload), so the looping
    // avatar other students download once is small. The old path
    // uploaded the camera original straight to R2.
    await uploadLiteMedia(f.path,kind,mime,poster:false);
    // Drop any cached copy under the old URL so the new picture
    // shows everywhere at once, never the stale one.
    final old=ApiClient.instance.userMedia(current ?? ApiClient.instance.user,kind);
    if(old.isNotEmpty) {
      // Drop the old picture from the disk cache too, so
      // no surface can serve the stale file again.
      await MsMediaCache.evict(msCanonicalPhotoUrl(old));
    }
    if(context.mounted) snack(context,
      kind=='avatar'?'Profile picture updated':'Cover updated');
    onDone();
  }catch(e){if(context.mounted) snack(context,'$e');}
}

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
      friends=msDedupePeople(((f as Map)['friends'] as List?)??[]);
      incoming=(f['incoming'] as List?)??[];
      try{ final d=await ApiClient.instance.getJson('/api/discover');
        discover=((d as Map)['users'] as List?) ?? (d['students'] as List?) ?? (d['results'] as List?) ?? [];
      }catch(_){}
      // One-user posts endpoint first (item 9); the old
      // whole-home-feed filter is only the fallback while
      // the backend endpoint is not there yet.
      final mine=await ApiClient.instance
          .userPosts(ApiClient.instance.myId);
      if(mine!=null){ myPosts=mine; }
      else try{ final p=await ApiClient.instance.getJson('/api/posts?scope=home');
        myPosts=(((p as Map)['posts'] as List?)??[]).where((e){
          final m=e as Map;
          final authorId=m['author'] is Map
            ? '${(m['author'] as Map)['id']}' : '${m['uid'] ?? ''}';
          return authorId==ApiClient.instance.myId;
        }).toList();
      }catch(_){}
      // Own avatar/cover backfill from the on-device cache
      // only (animated still, video low200/poster). Nothing
      // is downloaded just to backfill old media.
      final u=me ?? ApiClient.instance.user;
      for(final field in ['avatar','cover']){
        final url=ApiClient.instance.userMedia(u,field);
        if(url.isNotEmpty) MsLiteBackfill.maybeBackfillUrl(url);
      }
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  Future<void> friendAction(String path, Map<String,dynamic> body, String ok) async {
    try{ await ApiClient.instance.postJson(path,body);
      if(mounted) snack(context,ok); load();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> editBio(Map<String,dynamic> u)=>msEditBio(context,u,load);
  Future<void> copyProfileLink(String name)=>msCopyProfileLink(context,name);
  Future<void> pickUpload(String kind)=>
    msPickUploadProfileMedia(context,kind,me,load);
  Widget stat(String value,String label)=>Expanded(child:Column(children:[
    Text(value,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    const SizedBox(height:2),
    Text(label,style:const TextStyle(color:MsColors.muted,fontSize:12,
      fontWeight:FontWeight.w600)),
  ]));
  Future<void> profileMenu(Map<String,dynamic> u) async {
    await showActionSheet(context,[
      // Three dots beside Share Profile: copy profile link, view
      // picture, view cover, edit picture, edit cover. No name or
      // school editing anywhere in Profile; bio has Edit Bio.
      (ExpoIcons.copy_outlined,'Copy profile link',
        () async => copyProfileLink('${u['name'] ?? ''}')),
      if(ApiClient.instance.userMedia(u,'avatar').isNotEmpty)
        (ExpoIcons.person_circle_outline,'View profile picture',
          () async => showMsImageViewer(context,
            ApiClient.instance.userMedia(u,'avatar'),title:'Profile picture')),
      if(ApiClient.instance.userMedia(u,'cover').isNotEmpty)
        (ExpoIcons.image_outlined,'View cover photo',
          () async => showMsImageViewer(context,
            ApiClient.instance.userMedia(u,'cover'),title:'Cover photo')),
      (ExpoIcons.photo_camera_outlined,'Edit profile picture',() async => pickUpload('avatar')),
      (ExpoIcons.image_outlined,'Edit cover photo',() async => pickUpload('cover')),
    ]);
  }
  @override Widget build(BuildContext c){
    if(loading||error!=null) return Scaffold(body:SafeArea(child:Center(child:LoadState(loading:loading,error:error,onRetry:load))));
    final u=me ?? ApiClient.instance.user ?? {};
    final cover=ApiClient.instance.userMedia(u,'cover');
    final avatar=ApiClient.instance.userMedia(u,'avatar');
    final isAdmin=['Zenas Ayansipe','MiddleSchools'].contains('${u['name']}');
    final premium=isAdmin||ApiClient.instance.isPremium||hasVerifiedBadge(u);
    return RefreshIndicator(onRefresh:load,child:ListView(
      padding:const EdgeInsets.only(bottom:24),children:[
      Stack(clipBehavior:Clip.none,children:[
        InkWell(onTap:cover.isEmpty?null:()=>showMsImageViewer(c,cover,title:'Cover photo'),
          child:Container(height:150,width:double.infinity,color:MsColors.black,
            child:cover.isEmpty?CustomPaint(painter:_CoverPainter())
            :isVideoMediaUrl(cover)
              ? MsLoopingVideo(key:ValueKey(cover),url:msCacheBustedMediaUrl(cover),
                  fallback:CustomPaint(painter:_CoverPainter()))
              // Animated banner shrinks way down with Data
              // Saver OFF, still picture with it ON.
              : MsCachedImage(url:cover,key:ValueKey(cover),
                  fit:BoxFit.cover,decodeWidth:720,
                  animatedDecodeWidth:kAnimatedBannerDecodeWidth,
                  shrinkAnimated:true,stillWhenDataSaver:true,
                  errorBuilder:()=>CustomPaint(painter:_CoverPainter())))),
        if('${u['class_level'] ?? u['classLevel'] ?? ''}'.isNotEmpty)
          Positioned(top:14,right:16,child:Container(
            padding:const EdgeInsets.symmetric(horizontal:11,vertical:6),
            decoration:BoxDecoration(color:const Color(0xCC000000),
              borderRadius:BorderRadius.circular(9)),
            child:Row(mainAxisSize:MainAxisSize.min,children:[
              const Icon(ExpoIcons.workspace_premium_rounded,color:MsColors.yellow,size:15),
              const SizedBox(width:5),
              Text('${u['class_level'] ?? u['classLevel'] ?? ''}',
                style:const TextStyle(color:Colors.white,
                  fontSize:11,fontWeight:FontWeight.w900,letterSpacing:0.6))]))),
        Positioned(right:16,bottom:16,child:Material(color:Colors.white,
          elevation:3,shadowColor:const Color(0x33000000),
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(11)),
          child:IconButton(icon:const Icon(ExpoIcons.photo_camera_outlined,color:MsColors.black),
            tooltip:'Change cover',onPressed:()=>pickUpload('cover')))),
        Positioned(left:18,bottom:-40,child:Stack(children:[
          InkWell(onTap:avatar.isEmpty?null:()=>showMsImageViewer(c,avatar,
              title:'Profile picture'),
            customBorder:const CircleBorder(),
            child:Container(decoration:BoxDecoration(shape:BoxShape.circle,
              border:Border.all(color:Colors.white,width:4),
              boxShadow:const[BoxShadow(color:Color(0x2A000000),blurRadius:16,offset:Offset(0,6))]),
              child:MsAvatar(name:'${u['name'] ?? 'Student'}',
                imageUrl:avatar,radius:42))),
          // Approved: pink scalloped Premium crown on the picture
          // itself. The verification seal stays beside the name only.
          if(premium)
            Positioned(right:0,bottom:0,child:Image.asset(
              'assets/art/profile-premium-crown.png',
              width:31,height:31,fit:BoxFit.contain)),
        ])),
      ]),
      const SizedBox(height:50),
      Padding(padding:const EdgeInsets.symmetric(horizontal:18),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
        MsProfileHeaderLines(name:'${u['name'] ?? 'Student'}',
          badge:hasVerifiedBadge(u)||isAdmin,
          pink:isPinkBadge('${u['name']}')||isAdmin,
          school:'${u['school'] ?? ''}',
          klass:'${u['class_level'] ?? u['classLevel'] ?? ''}',
          admin:isAdmin),
        if('${u['bio'] ?? ''}'.isNotEmpty) Padding(
          padding:const EdgeInsets.only(top:8),child:Text('${u['bio']}')),
        const SizedBox(height:18),
        Row(children:[
          stat('${friends.length}','Friends'),
          Container(width:1,height:36,color:MsColors.line),
          stat('${myPosts.length}','Posts'),
          Container(width:1,height:36,color:MsColors.line),
          stat('${discover.length}','Classmates'),
        ]),
        const SizedBox(height:16),
        Row(children:[
          Expanded(flex:11,child:SizedBox(height:40,child:FilledButton.icon(
            onPressed:()=>editBio(u),
            style:FilledButton.styleFrom(backgroundColor:MsColors.black,
              foregroundColor:Colors.white,padding:EdgeInsets.zero,
              shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10))),
            icon:const Icon(ExpoIcons.edit,size:15),
            label:const Text('Edit Bio',style:TextStyle(fontWeight:FontWeight.w900,fontSize:13.5))))),
          const SizedBox(width:8),
          Expanded(flex:10,child:SizedBox(height:40,child:OutlinedButton.icon(
            onPressed:()=>copyProfileLink('${u['name'] ?? ''}'),style:OutlinedButton.styleFrom(side:const BorderSide(color:MsColors.line),
              padding:EdgeInsets.zero,
              shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10))),
            icon:const Icon(ExpoIcons.share_outlined,size:15),
            label:const Text('Share Profile',style:TextStyle(fontWeight:FontWeight.w900,fontSize:13.5))))),
          const SizedBox(width:8),
          SizedBox(width:44,height:40,child:OutlinedButton(
            onPressed:()=>profileMenu(u),
            style:OutlinedButton.styleFrom(padding:EdgeInsets.zero,
              side:const BorderSide(color:MsColors.line),
              shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10))),
            child:const Icon(ExpoIcons.more_horiz_rounded,size:19))),
        ]),
        if(!premium) ...[
          const SizedBox(height:12),
          SizedBox(height:52,child:FilledButton(
            onPressed:()=>Navigator.push(c,MaterialPageRoute(
              builder:(_)=>const PremiumScreen())),
            style:FilledButton.styleFrom(backgroundColor:MsColors.black,
              foregroundColor:Colors.white,
              shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(26))),
            child:const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
              MsVerifiedBadge(size:23),
              SizedBox(width:9),
              Text('Get Verified',
                style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
            ]))),
        ],
        const SizedBox(height:24),
        Column(
          crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[const Expanded(child:Text('Friends',
            style:TextStyle(fontSize:19,fontWeight:FontWeight.w900))),
            InkWell(onTap:()=>Navigator.push(c,MaterialPageRoute(
              builder:(_)=>const FriendsScreen(initialTab:2))),
              child:const Row(mainAxisSize:MainAxisSize.min,children:[
                Text('See all',style:TextStyle(fontWeight:FontWeight.w800)),
                SizedBox(width:3),Icon(ExpoIcons.arrow_forward_rounded,size:17)]))]),
          const SizedBox(height:3),
          Row(children:[
            Container(width:8,height:8,decoration:const BoxDecoration(
              color:MsColors.green,shape:BoxShape.circle)),
            const SizedBox(width:6),
            Text('${friends.length} friends',
              style:const TextStyle(color:MsColors.muted,fontSize:12.5,
                fontWeight:FontWeight.w600)),
          ]),
          const SizedBox(height:14),
          if(friends.isEmpty) const Text('No friends yet. Discover students in Friends.',
            style:TextStyle(color:MsColors.muted))
          else Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            for(final raw in friends.take(4)) Expanded(child:Builder(builder:(_){
              final f=Map<String,dynamic>.from(raw as Map);
              return InkWell(onTap:()=>openUserProfile(c,f),
                borderRadius:BorderRadius.circular(14),
                child:Column(children:[
                MsAvatar(name:'${f['name'] ?? 'Student'}',imageUrl:ApiClient.instance.userMedia(f,'avatar'),
                  radius:35,online:f['online']==true),
                const SizedBox(height:7),
                Text('${f['name'] ?? ''}'.split(' ').first,
                  style:const TextStyle(fontWeight:FontWeight.w900,fontSize:13),
                  maxLines:1,overflow:TextOverflow.ellipsis),
                Text('${f['class_level'] ?? f['classLevel'] ?? ''}',
                  style:const TextStyle(color:MsColors.muted,fontSize:11)),
              ]));
            })),
          ]),
          if(friends.isNotEmpty) ...[
            const SizedBox(height:14),
            InkWell(onTap:()=>Navigator.push(c,MaterialPageRoute(
                builder:(_)=>const FriendsScreen(initialTab:2))),
              borderRadius:BorderRadius.circular(13),
              child:Container(padding:const EdgeInsets.symmetric(horizontal:13,vertical:11),
                decoration:BoxDecoration(color:MsColors.grey,
                  borderRadius:BorderRadius.circular(13)),
                child:Row(children:[
                  SizedBox(width:52,height:26,child:Stack(children:[
                    for(var i=0;i<friends.take(3).length;i++)
                      Positioned(left:i*15.0,child:Container(
                        decoration:BoxDecoration(shape:BoxShape.circle,
                          border:Border.all(color:Colors.white,width:2)),
                        child:MsAvatar(
                          name:'${(friends[i] as Map)['name'] ?? 'Student'}',
                          imageUrl:ApiClient.instance.userMedia(
                            Map<String,dynamic>.from(friends[i] as Map),'avatar'),
                          radius:12))),
                  ])),
                  const SizedBox(width:8),
                  Expanded(child:Text(
                    'Mutual friends: ${friends.take(2).map((e)=>'${(e as Map)['name']}'.split(' ').first).join(', ')}'
                    '${friends.length>2?' + ${friends.length-2} others':''}',
                    style:const TextStyle(fontSize:12.5,fontWeight:FontWeight.w700))),
                  const Icon(ExpoIcons.chevron_right_rounded,color:MsColors.muted),
                ]))),
          ],
        ]),
        const SizedBox(height:22),
        Column(
          crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[
            const Text('Friend Requests',
              style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
            if(incoming.isNotEmpty) Container(margin:const EdgeInsets.only(left:8),
              padding:const EdgeInsets.symmetric(horizontal:8,vertical:2),
              decoration:BoxDecoration(color:MsColors.red,borderRadius:BorderRadius.circular(11)),
              child:Text('${incoming.length}',style:const TextStyle(
                color:Colors.white,fontWeight:FontWeight.w900,fontSize:11))),
            const Spacer(),
            InkWell(onTap:()=>Navigator.push(c,MaterialPageRoute(
                builder:(_)=>const FriendsScreen(initialTab:1))),
              child:const Text('View all',style:TextStyle(
                color:MsColors.red,fontWeight:FontWeight.w800))),
          ]),
          const SizedBox(height:3),
          Text('${incoming.length} pending requests',
            style:const TextStyle(color:MsColors.muted,fontSize:12.5)),
          const SizedBox(height:12),
          if(incoming.isEmpty) const Text('No pending friend requests.',
            style:TextStyle(color:MsColors.muted)),
          for(final raw in incoming.take(3)) Builder(builder:(_){
            final f=Map<String,dynamic>.from(raw as Map);
            return Padding(padding:const EdgeInsets.only(bottom:14),child:Row(children:[
              InkWell(onTap:()=>openUserProfile(c,f),customBorder:const CircleBorder(),
                child:MsAvatar(name:'${f['name'] ?? 'Student'}',imageUrl:ApiClient.instance.userMedia(f,'avatar'),radius:25)),
              const SizedBox(width:11),
              Expanded(child:InkWell(onTap:()=>openUserProfile(c,f),
                child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                VerifiedName(name:'${f['name'] ?? 'Student'}',size:15,
                  badge:hasVerifiedBadge(f),pink:isPinkBadge('${f['name']}')),
                const SizedBox(height:2),
                Text('${f['school'] ?? ''}',maxLines:1,overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:MsColors.muted,fontSize:12)),
              ]))),
              SizedBox(height:40,child:FilledButton(
                style:FilledButton.styleFrom(backgroundColor:MsColors.black,
                  foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(horizontal:16),
                  shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(11))),
                onPressed:()=>friendAction('/api/friends/respond',
                  {'userId':f['id'],'accept':true},'Friend added'),
                child:const Text('Confirm',style:TextStyle(fontWeight:FontWeight.w900)))),
              const SizedBox(width:8),
              SizedBox(height:40,child:OutlinedButton(
                style:OutlinedButton.styleFrom(foregroundColor:MsColors.black,
                  backgroundColor:MsColors.grey,side:BorderSide.none,
                  padding:const EdgeInsets.symmetric(horizontal:14),
                  shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(11))),
                onPressed:()=>friendAction('/api/friends/respond',
                  {'userId':f['id'],'accept':false},'Request removed'),
                child:const Text('Remove',style:TextStyle(fontWeight:FontWeight.w800)))),
            ]));
          }),
        ]),
        const SizedBox(height:24),
        Row(children:[const Expanded(child:Text('Posts',
          style:TextStyle(fontSize:20,fontWeight:FontWeight.w900))),
          InkWell(onTap:()=>Navigator.push(c,MaterialPageRoute(
              builder:(_)=>const CreatePostScreen())),
            borderRadius:BorderRadius.circular(20),
            child:Container(padding:const EdgeInsets.symmetric(horizontal:13,vertical:8),
              decoration:BoxDecoration(color:const Color(0xFFFFF0C2),
                borderRadius:BorderRadius.circular(20)),
              child:const Row(mainAxisSize:MainAxisSize.min,children:[
                Icon(ExpoIcons.add_rounded,size:18,color:MsColors.black),SizedBox(width:5),
                Text('New Post',style:TextStyle(fontWeight:FontWeight.w900,
                  color:MsColors.black,fontSize:13))])))]),
        Container(width:42,height:4,margin:const EdgeInsets.only(top:5),
          decoration:BoxDecoration(color:MsColors.yellow,
            borderRadius:BorderRadius.circular(2))),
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
    canvas.drawPath(Path()..moveTo(0,size.height)..lineTo(size.width*0.46,0)
      ..lineTo(size.width*0.70,0)..lineTo(size.width*0.22,size.height)..close(),
      Paint()..color=MsColors.yellow);
    canvas.drawPath(Path()..moveTo(size.width*0.70,0)..lineTo(size.width,0)
      ..lineTo(size.width,size.height)..lineTo(size.width*0.46,size.height)..close(),
      Paint()..color=const Color(0xFF2A2118));
    for(final (col,off) in [(MsColors.red,0.0),(MsColors.yellow,9.0),(MsColors.green,18.0)]){
      canvas.drawPath(Path()..moveTo(size.width*0.55,size.height+4)
        ..quadraticBezierTo(size.width*0.82,size.height*0.35-off,
          size.width+8,size.height*0.30-off),
        Paint()..color=col..style=PaintingStyle.stroke..strokeWidth=4
          ..strokeCap=StrokeCap.round);
    }
    canvas.drawCircle(Offset(size.width*0.86,size.height*0.30),5,
      Paint()..color=MsColors.yellow);
  }
  @override bool shouldRepaint(covariant CustomPainter old)=>false;
}

/// Another student's profile, opened from a tag/@mention (or any
/// student reference). Same approved profile layout: cover (video
/// banner loops muted), avatar (video picture loops muted), name
/// with badge, school/class, bio and their real posts. Details are
/// enriched from /api/search when only an id/name is known.
class UserProfileScreen extends StatefulWidget {
  final String? userId;
  final String? name;
  final Map<String,dynamic>? user;
  const UserProfileScreen({super.key,this.userId,this.name,this.user});
  @override State<UserProfileScreen> createState()=>_UserProfileScreenState();
}
class _UserProfileScreenState extends State<UserProfileScreen> {
  Map<String,dynamic> u={};
  List<dynamic> posts=[];
  /// Promote profile only: active promotions the official
  /// Promote account carries (Mercy creator, MiddleSchools
  /// Premium, student/external), shown as PromotedCards in
  /// Posts instead of "No posts yet" (v0.3.43).
  List<dynamic> promotions=[];
  bool loading=true; String? error; bool requested=false;
  String get uid=>'${widget.userId ?? u['id'] ?? ''}';
  bool get isMe=>uid.isNotEmpty && uid==ApiClient.instance.myId;
  @override void initState(){
    super.initState();
    if(widget.user!=null) u=Map.of(widget.user!);
    if(isMe && ApiClient.instance.user!=null) {
      u={...u,...ApiClient.instance.user!};
    }
    if((u['name'] ?? '').toString().isEmpty && widget.name!=null) {
      u['name']=widget.name;
    }
    load();
  }
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{
      // PWA viewProfile: /api/users/:id carries friendStatus,
      // following, blockedByMe and friendCount/friends. Posts
      // come from the one-user endpoint (item 9) when the
      // backend has it, else posts embedded here, else the
      // old home-feed filter below.
      // Promote profile sources, kept apart so an empty
      // one-user posts answer can never erase promoted
      // entries embedded here (the "No posts yet" bug).
      List<dynamic> embeddedPosts=[];
      List<dynamic> embeddedPromoted=[];
      if(uid.isNotEmpty){
        try{
          final r=await ApiClient.instance.getJson('/api/users/$uid') as Map;
          if(r['user'] is Map) {
            u=mergeProfileUser(u,
              Map<String,dynamic>.from(r['user'] as Map));
          }
          if(r['posts'] is List) {
            posts=r['posts'] as List;
            embeddedPosts=posts;
          }
          if(r['promoted'] is List) {
            embeddedPromoted=r['promoted'] as List;
          } else if(r['promotions'] is List) {
            embeddedPromoted=r['promotions'] as List;
          }
        }catch(_){}
      }
      final knownName='${u['name'] ?? widget.name ?? ''}'.trim();
      if(!isMe && knownName.isNotEmpty && u['friendStatus']==null){
        try{
          final r=await ApiClient.instance.getJson(
            '/api/search?q=${Uri.encodeQueryComponent(knownName)}') as Map;
          final students=(r['students'] as List?) ??
            (r['users'] as List?) ?? (r['results'] as List?) ?? [];
          for(final e in students){
            if(e is Map){
              final found=Map<String,dynamic>.from(e);
              if(uid.isNotEmpty && '${found['id']}'==uid ||
                 '${found['name']}'.toLowerCase()==knownName.toLowerCase()){
                u=mergeProfileUser(u,found);
                break;
              }
            }
          }
        }catch(_){}
      }
      final profileName='${u['name'] ?? widget.name ?? ''}'.trim();
      if(profileName=='Promote'){
        // Promote carries promotions, it does not author the
        // posts: its Posts are the active promotions it
        // carries. Sources merge and dedupe in
        // msPromoteProfilePromotions: promoted entries from
        // /api/users/:id/posts (promo-shaped or post-shaped,
        // posts/promoted/promotions keys) plus the
        // /api/promoted active list the feeds use, so Mercy
        // and Premium show whichever contract the backend
        // answers, each once, with real counts and the
        // Premium Get Verified button on the Premium card.
        List<dynamic> endpointPosts=[];
        List<dynamic> endpointPromoted=[];
        bool endpointAnswered=false;
        if(uid.isNotEmpty){
          try{
            final r=await ApiClient.instance.getJson(
              '/api/users/${Uri.encodeComponent(uid)}/posts');
            endpointAnswered=true;
            if(r is List) {
              endpointPosts=r;
            } else if(r is Map) {
              for(final key in const ['posts','items','data']){
                if(r[key] is List) {
                  endpointPosts=r[key] as List;
                  break;
                }
              }
              if(r['promoted'] is List) {
                endpointPromoted=r['promoted'] as List;
              } else if(r['promotions'] is List) {
                endpointPromoted=r['promotions'] as List;
              }
            }
          }catch(_){}
        }
        List<dynamic> promotedFallback=[];
        try{
          final r=await ApiClient.instance.getJson('/api/promoted');
          if(r is List) {
            promotedFallback=r;
          } else if(r is Map) {
            for(final key in const ['promoted','promotions',
                'items','data']){
              if(r[key] is List) {
                promotedFallback=r[key] as List;
                break;
              }
            }
          }
        }catch(_){}
        final profileEntries=[...embeddedPosts,...embeddedPromoted,
          ...endpointPosts,...endpointPromoted];
        promotions=msPromoteProfilePromotions(
          profileEntries:profileEntries,
          promotedFallback:promotedFallback,
          promoteAccountId:uid);
        posts=msPromoteProfilePosts(profileEntries,promotions);
        if(promotions.isEmpty && posts.isEmpty &&
            !endpointAnswered && uid.isNotEmpty) try{
          // Last resort only, same home-feed filter as other
          // profiles; copy posts drop out in the merge above.
          final p=await ApiClient.instance
              .getJson('/api/posts?scope=home') as Map;
          final mine=(((p)['posts'] as List?) ?? []).where((e){
            final m=e as Map;
            final authorId=m['author'] is Map
              ? '${(m['author'] as Map)['id']}' : '';
            return '${m['uid']}'==uid || authorId==uid;
          }).toList();
          promotions=msPromoteProfilePromotions(
            profileEntries:mine,promoteAccountId:uid);
          posts=msPromoteProfilePosts(mine,promotions);
        }catch(_){}
      } else {
        promotions=[];
        final theirs=uid.isEmpty
            ? null : await ApiClient.instance.userPosts(uid);
        if(theirs!=null) posts=theirs;
        if(posts.isEmpty && theirs==null) try{
          final p=await ApiClient.instance.getJson('/api/posts?scope=home') as Map;
          posts=(((p)['posts'] as List?) ?? []).where((e){
            final m=e as Map;
            final authorId=m['author'] is Map
              ? '${(m['author'] as Map)['id']}' : '';
            return uid.isNotEmpty &&
              ('${m['uid']}'==uid || authorId==uid);
          }).toList();
        }catch(_){}
      }
    }catch(e){ error='$e'; }
    if(mounted) setState(()=>loading=false);
  }
  Future<void> addFriend() async {
    try{
      await ApiClient.instance.postJson('/api/friends/request',
        {'userId':uid});
      if(mounted){ setState(()=>requested=true); snack(context,'Request sent'); }
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> toggleFollow() async {
    try{
      final r=await ApiClient.instance.postJson('/api/follow/$uid') as Map;
      if(mounted){
        setState(()=>u['following']=r['following']==true);
        snack(context,r['following']==true
          ? 'Followed - announcements will reach you.'
          : 'Unfollowed MiddleSchools.');
      }
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> respond(bool accept) async {
    try{
      await ApiClient.instance.postJson('/api/friends/respond',
        {'userId':uid,'accept':accept});
      if(mounted) snack(context,accept?'Friend added':'Request removed');
      load();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> cancelRequest() async {
    try{
      await ApiClient.instance.postJson('/api/friends/cancel',
        {'userId':uid});
      if(mounted){ setState(()=>requested=false); snack(context,'Request cancelled'); }
      load();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  /// Block opens Block / Block and Report, exactly like the PWA.
  Future<void> blockMenu(String name) async {
    await showActionSheet(context,[
      (ExpoIcons.block_outlined,'Block',() async => doBlock(name,false)),
      (ExpoIcons.flag_outlined,'Block and Report',
        () async => doBlock(name,true)),
    ]);
  }
  Future<void> doBlock(String name,bool report) async {
    try{
      if(report) {
        await ApiClient.instance.postJson('/api/report-user/$uid',
          {'reason':'Blocked and reported by a friend'});
      }
      await ApiClient.instance.postJson('/api/block/$uid');
      if(mounted){
        setState((){ u['blockedByMe']=true; u['friendStatus']='none'; });
        snack(context,report
          ? '$name blocked and reported. Thank you - admins will review.'
          : '$name blocked.');
      }
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> unblock() async {
    try{
      await ApiClient.instance.deleteJson('/api/block/$uid');
      if(mounted){ setState(()=>u['blockedByMe']=false); snack(context,'Unblocked.'); }
      load();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> copyProfileLink(String name)=>
    msCopyProfileLink(context,name);
  void openMessage(String name,String avatar) {
    Navigator.push(context,MaterialPageRoute(builder:(_)=>DmScreen(
      userId:uid,name:name,avatar:avatar,
      online:u['online']==true,verified:hasVerifiedBadge(u),
      pinkBadge:isPinkBadge(name))));
  }
  void showFriendsList(List<dynamic> rawFriends) {
    final friends=msDedupePeople(rawFriends);
    showModalBottomSheet<void>(context:context,showDragHandle:true,
      builder:(sheet)=>SafeArea(child:ListView(shrinkWrap:true,children:[
        const Padding(padding:EdgeInsets.fromLTRB(18,4,18,8),
          child:Text('Friends',style:TextStyle(fontSize:18,
            fontWeight:FontWeight.w900))),
        if(friends.isEmpty) const Padding(
          padding:EdgeInsets.fromLTRB(18,0,18,18),
          child:Text('No friends yet.',style:TextStyle(color:MsColors.muted))),
        for(final raw in friends) Builder(builder:(_){
          final f=Map<String,dynamic>.from(raw as Map);
          return ListTile(
            leading:MsAvatar(name:'${f['name'] ?? 'Student'}',
              imageUrl:ApiClient.instance.userMedia(f,'avatar'),radius:21),
            title:VerifiedName(name:'${f['name'] ?? 'Student'}',size:15,
              badge:hasVerifiedBadge(f),pink:isPinkBadge('${f['name']}')),
            subtitle:Text('${f['school'] ?? ''}',
              maxLines:1,overflow:TextOverflow.ellipsis),
            onTap:(){ Navigator.pop(sheet); openUserProfile(context,f); });
        }),
      ])));
  }
  @override Widget build(BuildContext c){
    final name='${u['name'] ?? widget.name ?? 'Student'}';
    final cover=ApiClient.instance.userMedia(u,'cover');
    final avatar=ApiClient.instance.userMedia(u,'avatar');
    final klass='${u['class_level'] ?? u['classLevel'] ?? ''}';
    final status='${u['friendStatus'] ?? 'none'}';
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:4),
      body:SafeArea(child:loading && u.isEmpty
        ? Center(child:LoadState(loading:true,error:null,onRetry:load))
        : RefreshIndicator(onRefresh:load,child:ListView(
          padding:const EdgeInsets.only(bottom:24),children:[
          Stack(clipBehavior:Clip.none,children:[
            InkWell(onTap:cover.isEmpty?null:()=>
                showMsImageViewer(c,cover,title:'Cover photo'),
              child:Container(height:150,width:double.infinity,
                color:MsColors.black,
                child:cover.isEmpty
                  ? CustomPaint(painter:_CoverPainter())
                  : isVideoMediaUrl(cover)
                    ? MsLoopingVideo(key:ValueKey(cover),url:msCacheBustedMediaUrl(cover),
                        fallback:CustomPaint(painter:_CoverPainter()))
                    : MsCachedImage(url:cover,key:ValueKey(cover),
                        fit:BoxFit.cover,decodeWidth:720,
                        animatedDecodeWidth:kAnimatedBannerDecodeWidth,
                        shrinkAnimated:true,stillWhenDataSaver:true,
                        errorBuilder:()=>
                          CustomPaint(painter:_CoverPainter())))),
            Positioned(left:8,top:8,child:Material(
              color:const Color(0x66000000),shape:const CircleBorder(),
              child:IconButton(icon:const Icon(ExpoIcons.arrow_back,
                  color:Colors.white),
                tooltip:'Back',onPressed:()=>Navigator.maybePop(c)))),
            if(klass.isNotEmpty)
              Positioned(top:14,right:16,child:Container(
                padding:const EdgeInsets.symmetric(horizontal:11,vertical:6),
                decoration:BoxDecoration(color:const Color(0xCC000000),
                  borderRadius:BorderRadius.circular(9)),
                child:Text(klass,style:const TextStyle(color:Colors.white,
                  fontSize:11,fontWeight:FontWeight.w900,letterSpacing:0.6)))),
            Positioned(left:18,bottom:-40,child:InkWell(
              onTap:avatar.isEmpty?null:()=>
                showMsImageViewer(c,avatar,title:'Profile picture'),
              customBorder:const CircleBorder(),
              child:Container(decoration:BoxDecoration(shape:BoxShape.circle,
                border:Border.all(color:Colors.white,width:4),
                boxShadow:const[BoxShadow(color:Color(0x2A000000),
                  blurRadius:16,offset:Offset(0,6))]),
                child:MsAvatar(name:name,imageUrl:avatar,radius:42)))),
          ]),
          const SizedBox(height:50),
          Padding(padding:const EdgeInsets.symmetric(horizontal:18),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,
              children:[
            MsProfileHeaderLines(name:name,
              badge:hasVerifiedBadge(u),pink:isPinkBadge(name),
              school:'${u['school'] ?? ''}',klass:klass),
            if('${u['bio'] ?? ''}'.isNotEmpty) Padding(
              padding:const EdgeInsets.only(top:8),
              child:Text('${u['bio']}')),
            if(uid.isNotEmpty) ...[
              const SizedBox(height:16),
              // PWA profile buttons: officials Follow / Get Verified /
              // Promote (never Add Friend); friend Message + Block;
              // student nonfriend Add Friend; own Edit Bio + Share.
              // Three dots: Copy profile link, plus view/edit own only.
              Row(children:[
                if(isMe) ...[
                  Expanded(child:SizedBox(height:42,child:FilledButton.icon(
                    onPressed:()=>msEditBio(c,u,load),
                    style:FilledButton.styleFrom(backgroundColor:MsColors.black,
                      foregroundColor:Colors.white,
                      shape:RoundedRectangleBorder(
                        borderRadius:BorderRadius.circular(11))),
                    icon:const Icon(ExpoIcons.edit,size:16),
                    label:const Text('Edit Bio',
                      style:TextStyle(fontWeight:FontWeight.w900))))),
                  const SizedBox(width:8),
                  Expanded(child:SizedBox(height:42,child:OutlinedButton.icon(
                    onPressed:()=>copyProfileLink(name),
                    style:OutlinedButton.styleFrom(
                      side:const BorderSide(color:MsColors.line),
                      shape:RoundedRectangleBorder(
                        borderRadius:BorderRadius.circular(11))),
                    icon:const Icon(ExpoIcons.share_outlined,size:16),
                    label:const Text('Share Profile',
                      style:TextStyle(fontWeight:FontWeight.w900))))),
                ] else if(name=='MiddleSchools') ...[
                  Expanded(child:SizedBox(height:42,child:
                    u['following']==true
                    ? OutlinedButton.icon(onPressed:toggleFollow,
                        style:OutlinedButton.styleFrom(
                          side:const BorderSide(color:MsColors.line),
                          shape:RoundedRectangleBorder(
                            borderRadius:BorderRadius.circular(11))),
                        icon:const Icon(ExpoIcons.check_circle_outline,size:17),
                        label:const Text('Followed',
                          style:TextStyle(fontWeight:FontWeight.w900)))
                    : FilledButton.icon(onPressed:toggleFollow,
                        style:FilledButton.styleFrom(
                          backgroundColor:MsColors.black,
                          foregroundColor:Colors.white,
                          shape:RoundedRectangleBorder(
                            borderRadius:BorderRadius.circular(11))),
                        icon:const Icon(ExpoIcons.add_rounded,size:17),
                        label:const Text('Follow',
                          style:TextStyle(fontWeight:FontWeight.w900))))),
                ] else if(name=='MiddleSchools Premium') ...[
                  Expanded(child:SizedBox(height:42,child:FilledButton.icon(
                    onPressed:ApiClient.instance.isPremium ? null
                      : ()=>Navigator.push(c,MaterialPageRoute(
                          builder:(_)=>const PremiumScreen())),
                    style:FilledButton.styleFrom(
                      backgroundColor:MsColors.black,
                      foregroundColor:Colors.white,
                      shape:RoundedRectangleBorder(
                        borderRadius:BorderRadius.circular(11))),
                    icon:const MsVerifiedBadge(size:19),
                    label:Text(ApiClient.instance.isPremium
                        ? 'Verified' : 'Get Verified',
                      style:const TextStyle(fontWeight:FontWeight.w900))))),
                ] else if(name=='Promote') ...[
                  Expanded(child:SizedBox(height:42,child:FilledButton.icon(
                    // PWA Advertise entry: real Promote screen,
                    // student picks one of their own posts there.
                    onPressed:()=>Navigator.push(c,MaterialPageRoute(
                      builder:(_)=>const PromoteScreen())),
                    style:FilledButton.styleFrom(
                      backgroundColor:MsColors.black,
                      foregroundColor:Colors.white,
                      shape:RoundedRectangleBorder(
                        borderRadius:BorderRadius.circular(11))),
                    icon:const Icon(ExpoIcons.auto_awesome,size:17),
                    label:const Text('Promote',
                      style:TextStyle(fontWeight:FontWeight.w900))))),
                ] else if(u['blockedByMe']==true) ...[
                  Expanded(child:SizedBox(height:42,child:OutlinedButton(
                    onPressed:unblock,
                    style:OutlinedButton.styleFrom(
                      side:const BorderSide(color:MsColors.line),
                      shape:RoundedRectangleBorder(
                        borderRadius:BorderRadius.circular(11))),
                    child:const Text('Unblock',
                      style:TextStyle(fontWeight:FontWeight.w900))))),
                ] else if(status=='friends') ...[
                  Expanded(child:SizedBox(height:42,child:FilledButton.icon(
                    onPressed:()=>openMessage(name,avatar),
                    style:FilledButton.styleFrom(
                      backgroundColor:MsColors.black,
                      foregroundColor:Colors.white,
                      shape:RoundedRectangleBorder(
                        borderRadius:BorderRadius.circular(11))),
                    icon:const Icon(ExpoIcons.chatbubble_ellipses_outline,size:17),
                    label:const Text('Message',
                      style:TextStyle(fontWeight:FontWeight.w900))))),
                  const SizedBox(width:8),
                  Expanded(child:SizedBox(height:42,child:OutlinedButton.icon(
                    onPressed:()=>blockMenu(name),
                    style:OutlinedButton.styleFrom(
                      foregroundColor:MsColors.red,
                      side:const BorderSide(color:MsColors.red),
                      shape:RoundedRectangleBorder(
                        borderRadius:BorderRadius.circular(11))),
                    icon:const Icon(ExpoIcons.block_outlined,size:17),
                    label:const Text('Block',
                      style:TextStyle(fontWeight:FontWeight.w900))))),
                ] else if(status=='incoming') ...[
                  Expanded(child:SizedBox(height:42,child:FilledButton(
                    onPressed:()=>respond(true),
                    style:FilledButton.styleFrom(
                      backgroundColor:MsColors.black,
                      foregroundColor:Colors.white,
                      shape:RoundedRectangleBorder(
                        borderRadius:BorderRadius.circular(11))),
                    child:const Text('Accept friend request',
                      style:TextStyle(fontWeight:FontWeight.w900))))),
                ] else if(requested||status=='requested') ...[
                  Expanded(child:SizedBox(height:42,child:OutlinedButton(
                    onPressed:cancelRequest,
                    style:OutlinedButton.styleFrom(
                      side:const BorderSide(color:MsColors.line),
                      shape:RoundedRectangleBorder(
                        borderRadius:BorderRadius.circular(11))),
                    child:const Text('Cancel request',
                      style:TextStyle(fontWeight:FontWeight.w900))))),
                ] else ...[
                  Expanded(child:SizedBox(height:42,child:FilledButton.icon(
                    onPressed:addFriend,
                    style:FilledButton.styleFrom(
                      backgroundColor:MsColors.black,
                      foregroundColor:Colors.white,
                      shape:RoundedRectangleBorder(
                        borderRadius:BorderRadius.circular(11))),
                    icon:const Icon(ExpoIcons.person_add_outlined,size:17),
                    label:const Text('Add Friend',
                      style:TextStyle(fontWeight:FontWeight.w900))))),
                ],
                const SizedBox(width:8),
                SizedBox(width:44,height:42,child:OutlinedButton(
                  onPressed:()=>showActionSheet(c,[
                    (ExpoIcons.copy_outlined,'Copy profile link',
                      () async => copyProfileLink(name)),
                    if(isMe && avatar.isNotEmpty)
                      (ExpoIcons.person_circle_outline,'View profile picture',
                        () async => showMsImageViewer(c,avatar,
                          title:'Profile picture')),
                    if(isMe && cover.isNotEmpty)
                      (ExpoIcons.image_outlined,'View cover photo',
                        () async => showMsImageViewer(c,cover,
                          title:'Cover photo')),
                    if(isMe)
                      (ExpoIcons.photo_camera_outlined,'Edit profile picture',
                        () async => msPickUploadProfileMedia(
                          c,'avatar',u,load)),
                    if(isMe)
                      (ExpoIcons.image_outlined,'Edit cover photo',
                        () async => msPickUploadProfileMedia(
                          c,'cover',u,load)),
                  ]),
                  style:OutlinedButton.styleFrom(padding:EdgeInsets.zero,
                    side:const BorderSide(color:MsColors.line),
                    shape:RoundedRectangleBorder(
                      borderRadius:BorderRadius.circular(11))),
                  child:const Icon(ExpoIcons.more_horiz_rounded,size:19))),
              ]),
            ],
            if(u['friends'] is List &&
               (u['friends'] as List).isNotEmpty) ...[
              const SizedBox(height:22),
              Row(children:[
                const Expanded(child:Text('Friends',
                  style:TextStyle(fontSize:19,fontWeight:FontWeight.w900))),
                InkWell(onTap:()=>showFriendsList(u['friends'] as List),
                  child:const Row(mainAxisSize:MainAxisSize.min,children:[
                    Text('See all',style:TextStyle(fontWeight:FontWeight.w800)),
                    SizedBox(width:3),
                    Icon(ExpoIcons.arrow_forward_rounded,size:17)])),
              ]),
              const SizedBox(height:12),
              Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                for(final raw in msDedupePeople(u['friends'] as List).take(4))
                  Expanded(child:Builder(builder:(_){
                    final f=Map<String,dynamic>.from(raw as Map);
                    return InkWell(onTap:()=>openUserProfile(c,f),
                      borderRadius:BorderRadius.circular(14),
                      child:Column(children:[
                        MsAvatar(name:'${f['name'] ?? 'Student'}',
                          imageUrl:ApiClient.instance.userMedia(f,'avatar'),
                          radius:32,online:f['online']==true),
                        const SizedBox(height:7),
                        Text('${f['name'] ?? ''}'.split(' ').first,
                          style:const TextStyle(fontWeight:FontWeight.w900,
                            fontSize:13),
                          maxLines:1,overflow:TextOverflow.ellipsis),
                      ]));
                  })),
              ]),
            ],
            const SizedBox(height:24),
            const Text('Posts',style:TextStyle(fontSize:20,
              fontWeight:FontWeight.w900)),
            Container(width:42,height:4,margin:const EdgeInsets.only(top:5),
              decoration:BoxDecoration(color:MsColors.yellow,
                borderRadius:BorderRadius.circular(2))),
            const SizedBox(height:14),
            if(loading) const Center(child:Padding(
              padding:EdgeInsets.all(18),
              child:CircularProgressIndicator(color:MsColors.black)))
            else if(posts.isEmpty && promotions.isEmpty)
              const Text('No posts yet.',
                style:TextStyle(color:MsColors.muted))
            else ...[
              // Promote profile: carried promotions first, as
              // the feed PromotedCard (counts, Premium Get
              // Verified), then any ordinary posts left.
              for(var i=0;i<promotions.length;i++) ...[
                PromotedCard(
                  key:ValueKey('promote-profile-'
                    '${(promotions[i] as Map)['promo_id'] ?? (promotions[i] as Map)['post_id'] ?? i}'),
                  promo:Map<String,dynamic>.from(
                    promotions[i] as Map),
                  scope:'profile',onPromoteProfile:true),
                const SizedBox(height:14)],
              for(final raw in posts) ...[
                PostCard(post:Map<String,dynamic>.from(raw as Map),
                  onChanged:load),
                const SizedBox(height:14)],
            ],
          ])),
        ]))));
  }
}
