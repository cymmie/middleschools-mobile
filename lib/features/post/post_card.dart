import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:math' show Random;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:video_player/video_player.dart';
import '../../host/expo_icons.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../../host/media_cache.dart';
import '../../host/network.dart';
import '../../host/lite_media.dart';
import '../../host/video_playback.dart';
import '../../host/stickers.dart';
export '../../host/video_playback.dart' show visibleFractionOf,
    viewportFractionOf, shouldAutoplayVideo, videoAutoplayAllowed,
    kVideoAutoplayVisibility, kVideoAutoplayViewportShare;
import '../menu/menu_screens.dart';
import '../profile/profile_screen.dart';

/// Real post card backed by /api/posts data and actions:
/// like, comments, save, share (copy), report, edit and delete own.
///
/// Premium approved layout (ui-approved/home, post, school, class):
/// white card, 20px radius, layered soft shadow, 14px inner gutter,
/// avatar + bold name + badge, muted school/class line, body,
/// image rounded 16, then the action row. Home/Post use icon +
/// count with a bookmark on the right; School/Class use the divided
/// Like / Comment / Share labelled row from their approved screens.

/// Exact three-dot post options. Own post: Promote, Edit, Share,
/// Save, Pin, Delete. Another student's post: Share, Save, Report.
List<String> postMenuLabels({required bool own, required bool pinned,
    required bool saved}) => own
  ? ['Promote','Edit', 'Share', saved ? 'Saved' : 'Save',
     pinned ? 'Unpin' : 'Pin', 'Delete']
  : ['Share', saved ? 'Saved' : 'Save', 'Report'];

/// Forward-to-friend preview-card payload, sent as the plain chat
/// payload JSON (same envelope as chats_screen plainDmBody:
/// {to, plain:"<this JSON>", payload:{...}, clientId, plainText,
/// encrypted:false} to POST /api/messages). Exact shared
/// PWA/mobile/worker format {kind:'post',postId,title,
/// author:{id,name,avatar},authorName,media,thumb,forwarded:1};
/// worker parsePlainPayload accepts it and normalizePostPayload
/// rebuilds the preview from the real post row before storage, so
/// it cannot be spoofed. Media/avatar must be /media/ paths (the
/// only form the worker keeps); anything else becomes null and the
/// worker fills the real values in. Receiver renders it as an
/// in-app preview card that opens the post by postId.
Map<String,dynamic> postSharePayload(Map<String,dynamic> post) {
  final a = post['author'] is Map
      ? Map<String,dynamic>.from(post['author'] as Map)
      : <String,dynamic>{'id':post['uid'],'name':post['name'],
          'avatar':post['avatar'] ?? (post['avatar_key']==null
            ? null : '/media/${post['avatar_key']}')};
  String? mediaPath(dynamic v) {
    final t = '${v ?? ''}'.trim();
    return t.startsWith('/media/') && !t.contains('..') ? t : null;
  }
  final text = '${post['text'] ?? ''}'.trim();
  final title = text.isNotEmpty ? text : '${post['type'] ?? 'MiddleSchools post'}';
  final media = mediaPath(post['image'] ?? post['media'] ??
      (post['image_key']==null ? null : '/media/${post['image_key']}'));
  final isVideo = media != null &&
      RegExp(r'\.(mp4|webm|mov)$', caseSensitive:false).hasMatch(media);
  final name = '${a['name'] ?? 'Student'}';
  return {
    'kind':'post',
    'postId':'${post['id'] ?? ''}',
    'title':title.length > 200 ? title.substring(0,200) : title,
    'author':{'id':'${a['id'] ?? ''}','name':name,
      'avatar':mediaPath(a['avatar'] ??
          (a['avatar_key']==null ? null : '/media/${a['avatar_key']}'))},
    'authorName':name,
    'media':media,
    'thumb':isVideo ? null : media,
    'forwarded':1,
  };
}

String _newClientId() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40; b[8] = (b[8] & 0x3f) | 0x80;
  String h(int i, int n) => b.sublist(i, i+n)
      .map((e) => e.toRadixString(16).padLeft(2,'0')).join();
  return '${h(0,4)}-${h(4,2)}-${h(6,2)}-${h(8,2)}-${h(10,6)}';
}

/// Public share link for a post, via the server share code like
/// the PWA sharePost; falls back to /p/<id> if that fails.
Future<String> postShareLink(String postId) async {
  try {
    final r = await ApiClient.instance
        .getJson('/api/posts/$postId/share-code') as Map;
    final code = '${r['code'] ?? ''}';
    if (code.isNotEmpty) return '${ApiClient.base}/p/$code';
  } catch (_) {}
  return '${ApiClient.base}/p/$postId';
}

/// Send the preview-card payload to one friend. The worker
/// validates the post and rebuilds the preview server-side; a
/// post that is not available surfaces as an error, never a
/// text fallback carrying a dead link.
Future<void> forwardPostToFriend(Map<String,dynamic> post,
    Map<String,dynamic> friend) async {
  final payload = postSharePayload(post);
  final plain = jsonEncode(payload);
  await ApiClient.instance.postJson('/api/messages', {
    'to':'${friend['id']}', 'plain':plain, 'payload':payload,
    'clientId':_newClientId(), 'plainText':plain, 'encrypted':false});
}

/// Correction 12: share count on the post. Forwarding to a
/// friend raises it once per student (server keeps the
/// unique count); locally the card only optimistically
/// adds one the first time this student forwards, when
/// that is known from the payload or this session.
int msPostShareCount(Map post){
  final v=post['share_count'] ?? post['shares'] ??
    post['shareCount'] ?? 0;
  return v is num ? v.toInt() : int.tryParse('$v') ?? 0;
}
bool msAlreadyShared(Map post,Set<String> sessionShared)=>
  post['sharedByMe']==true || post['shared_by_me']==true ||
  post['myShare']==true || post['shared']==true ||
  sessionShared.contains('${post['id'] ?? ''}');
int msShareCountAfterForward(Map post,
    Set<String> sessionShared)=>
  msPostShareCount(post) +
    (msAlreadyShared(post,sessionShared) ? 0 : 1);
final msSessionSharedPostIds=<String>{};

/// Correction 6: post views, exactly like the PWA. The
/// server sends views (the count) only to the post author
/// and null to everyone else, so a non-null value here is
/// the owner's own count. Absent or unparseable stays null
/// and nothing renders.
int? msPostViews(Map post){
  final v=post['views'];
  if(v is num) return v.toInt();
  if(v is String) return int.tryParse(v.trim());
  return null;
}

/// Correction 6 (build151 batch): every post by the official
/// MiddleSchools Premium account carries the PWA gold button in
/// the counts row, in place of the comments count. A basic
/// student sees active "Get Verified"; a Premium, admin or
/// official viewer sees disabled "Verified" (PWA verifiedBtnHTML
/// + isPremiumMe, postHTML counts row).
bool msIsPremiumOfficialPost(Map post){
  final a=post['author'];
  final name=a is Map ? '${a['name'] ?? ''}' : '${post['name'] ?? ''}';
  return name.trim()=='MiddleSchools Premium';
}
String msPremiumPostButtonLabel(bool viewerPremium)=>
    viewerPremium ? 'Verified' : 'Get Verified';
bool msIsPromoteOfficialPost(Map post){
  final a=post['author'];
  final name=a is Map ? '${a['name'] ?? ''}' : '${post['name'] ?? ''}';
  return name.trim()=='Promote';
}

/// Correction 6: record one view per post per app session,
/// like the PWA IntersectionObserver (threshold 0.5, once,
/// seed posts skipped, own posts recorded too, failures
/// silent, no retry). Keyed by viewer so signing in as a
/// different student in the same app session records that
/// student's views afresh. The displayed count is never
/// incremented locally; it refreshes on the next fetch,
/// exactly like the PWA.
final msSessionViewedPostIds=<String>{};
bool msRecordPostViewOnce(String postId,
    {String? viewerId,
     Future<dynamic> Function(String path)? poster}){
  final id=postId.trim();
  if(id.isEmpty || id.startsWith('seed')) return false;
  final viewer=viewerId ?? ApiClient.instance.myId;
  if(viewer.isEmpty) return false;
  if(!msSessionViewedPostIds.add('$viewer:$id')) return false;
  final send=poster ??
      ((path)=>ApiClient.instance.postJson(path, const {}));
  // Fire and forget: never block scroll, never retry.
  send('/api/posts/$id/view').catchError((_)=>null);
  return true;
}

/// At least half the card in view, or a tall card covering
/// at least half the viewport (half of itself can be
/// unreachable for a tall picture post, the same rule the
/// looping-video visibility uses).
bool msPostViewEligible(double fraction,
        [double viewportFraction=0]) =>
    fraction>=0.5 || viewportFraction>=0.5;

/// Share sheet used by the Like/Comment/Share row (and the
/// three-dot Share option): Copy link, or Forward to a friend
/// inside MiddleSchools as a preview card.
Future<void> showPostShareSheet(BuildContext context,
    Map<String,dynamic> post,
    {VoidCallback? onForwarded}) async {
  final postId = '${post['id'] ?? ''}';
  await showModalBottomSheet<void>(context:context, showDragHandle:true,
    builder:(sheet) => SafeArea(child:Column(mainAxisSize:MainAxisSize.min,
      children:[
        ListTile(leading:const Icon(ExpoIcons.copy_outlined),
          title:const Text('Copy link',
            style:TextStyle(fontWeight:FontWeight.w800)),
          onTap:() async {
            Navigator.pop(sheet);
            copyText(context, await postShareLink(postId));
          }),
        ListTile(leading:const Icon(ExpoIcons.share_outlined),
          title:const Text('Forward to friend',
            style:TextStyle(fontWeight:FontWeight.w800)),
          subtitle:const Text('Send this post inside MiddleSchools'),
          onTap:() async {
            Navigator.pop(sheet);
            await _forwardPostPicker(context, post,
              onForwarded:onForwarded);
          }),
      ])));
}

Future<void> _forwardPostPicker(BuildContext context,
    Map<String,dynamic> post,
    {VoidCallback? onForwarded}) async {
  List<dynamic> friends = [];
  try {
    final r = await ApiClient.instance.getJson('/api/friends') as Map;
    friends = (r['friends'] as List?) ?? [];
  } catch (e) {
    if (context.mounted) snack(context, '$e');
    return;
  }
  if (!context.mounted) return;
  final picked = await showModalBottomSheet<Map<String,dynamic>>(
    context:context, showDragHandle:true, isScrollControlled:true,
    builder:(sheet) => SafeArea(child:Padding(
      padding:const EdgeInsets.fromLTRB(16,2,16,16),
      child:Column(mainAxisSize:MainAxisSize.min,
        crossAxisAlignment:CrossAxisAlignment.start, children:[
        const Text('Forward to friend',
          style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
        const SizedBox(height:3),
        const Text('It stays inside MiddleSchools.',
          style:TextStyle(color:MsColors.muted,fontSize:12.5)),
        const SizedBox(height:10),
        if (friends.isEmpty)
          const Padding(padding:EdgeInsets.symmetric(vertical:18),
            child:Text('No friends yet to forward to.',
              style:TextStyle(color:MsColors.muted,
                fontWeight:FontWeight.w700)))
        else ConstrainedBox(constraints:const BoxConstraints(maxHeight:360),
          child:ListView.builder(shrinkWrap:true,
            itemCount:friends.length,
            itemBuilder:(_,i) {
              final f = Map<String,dynamic>.from(friends[i] as Map);
              return ListTile(
                leading:MsAvatar(name:'${f['name'] ?? 'Student'}',
                  imageUrl:ApiClient.instance.userMedia(f,'avatar'), radius:21),
                title:VerifiedName(name:'${f['name'] ?? 'Student'}',
                  size:14.5, badge:hasVerifiedBadge(f),
                  pink:isPinkBadge('${f['name'] ?? ''}')),
                subtitle:Text('${f['school'] ?? ''}', maxLines:1,
                  overflow:TextOverflow.ellipsis),
                onTap:() => Navigator.pop(sheet, f));
            })),
      ]))));
  if (picked == null || !context.mounted) return;
  try {
    await forwardPostToFriend(post, picked);
    onForwarded?.call();
    if (context.mounted) {
      snack(context, 'Forwarded to ${picked['name'] ?? 'friend'}');
    }
  } catch (e) {
    if (context.mounted) snack(context, '$e');
  }
}

class PostCard extends StatefulWidget {
  final Map<String,dynamic> post;
  final VoidCallback? onChanged;
  /// 'home' (default), 'school' or 'class' - picks the approved
  /// meta line and action row for that surface.
  final String scope;
  const PostCard({super.key, required this.post, this.onChanged,
    this.scope='home'});
  @override State<PostCard> createState()=>_PostCardState();
}
class _PostCardState extends State<PostCard>
    with WidgetsBindingObserver, MsVideoVisibility {
  late Map<String,dynamic> p;
  bool busy=false; bool saved=false;
  @override void initState(){super.initState();vpInit();
    p=Map.of(widget.post);saved=p['saved']==true;
    // Owner backfill, opportunistic and local-only: an own
    // or official post whose media is already cached on this
    // phone gets its low200/poster/still companions generated
    // here. No cached file means no download and no request.
    if(own || const {'Zenas Ayansipe','MiddleSchools'}
        .contains('${author['name'] ?? ''}')){
      final img=ApiClient.instance.mediaUrl(p['image'] ??
        (p['image_key']!=null?'/media/${p['image_key']}':null));
      if(img.isNotEmpty) MsLiteBackfill.maybeBackfillUrl(img);
    }}
  @override void didChangeDependencies(){
    super.didChangeDependencies(); vpDeps();
  }
  @override void didUpdateWidget(covariant PostCard old){
    super.didUpdateWidget(old);
    // Silent background merge: adopt fresher server counts in
    // place (same card, same scroll position, no refresh blink).
    p=Map.of(widget.post);
    vpSchedule();
  }
  @override void dispose(){ vpDispose(); super.dispose(); }
  /// Correction 6: the shared video visibility tracking
  /// (scroll, covered route, hidden tab, app lifecycle)
  /// drives view recording too. One tiny POST per distinct
  /// post per session, deduped across every list this card
  /// renders in; nothing is recorded while covered/hidden.
  @override void vpEvaluate(){
    if(!mounted || !vpSurfaceVisible) return;
    if(msPostViewEligible(vpFraction, vpViewportFraction)){
      msRecordPostViewOnce(id);
    }
  }
  String get id=>'${p['id'] ?? ''}';
  Map<String,dynamic> get author {
    final a=p['author'];
    if (a is Map) return Map<String,dynamic>.from(a);
    return {'id':p['uid'],'name':p['name'],'school':p['school'],'class_level':p['class_level'],'avatar':ApiClient.instance.userMedia(p,'avatar')};
  }
  bool get own => '${author['id'] ?? ''}' == ApiClient.instance.myId;
  /// Correction 7: actions update this card in place. The feed is
  /// never reloaded for a Like (that refreshed every post and
  /// blinked the whole Home). Only delete/report notify the parent,
  /// and the parent then merges silently in the background.
  Future<void> act(Future<dynamic> Function() fn, [String? ok,
      bool notifyParent=false]) async {
    if (busy) return; setState(()=>busy=true);
    try { await fn(); if (ok!=null && mounted) snack(context,ok);
      if (notifyParent) widget.onChanged?.call(); }
    catch(e){ if(mounted) snack(context,'$e'); }
    finally { if(mounted) setState(()=>busy=false); }
  }
  Future<void> like() async {
    // Feed counts the reactions table and liked state comes from
    // myReaction. The old /like endpoint counts a separate likes
    // table, so tapping reset the visible count to 1. Use /react
    // exactly like the PWA heart.
    // Optimistic, in place, realtime: heart and count change the
    // instant the student taps, server answer reconciles quietly,
    // failure reverts. No feed refresh, no scroll jump.
    final wasLiked=p['liked']==true||p['myReaction']!=null||
      p['my_reaction']!=null;
    final oldCount=int.tryParse('${p['like_count'] ?? p['likes'] ?? 0}') ?? 0;
    setState((){ p['liked']=!wasLiked;
      p['myReaction']=wasLiked?null:'love';
      p['my_reaction']=p['myReaction'];
      p['likes']=oldCount+(wasLiked?-1:1);
      p['like_count']=p['likes']; });
    try {
      final r=await ApiClient.instance.postJson('/api/posts/$id/react',
        {'reaction':'love'}) as Map;
      if(mounted) setState((){ p['likes']=r['likes']; p['like_count']=r['likes'];
        p['myReaction']=r['myReaction']; p['my_reaction']=r['myReaction'];
        p['liked']=r['myReaction']!=null; });
    } catch(e) {
      if(mounted) setState((){ p['liked']=wasLiked;
        p['myReaction']=wasLiked?'love':null;
        p['my_reaction']=p['myReaction'];
        p['likes']=oldCount; p['like_count']=oldCount; });
      rethrow;
    }
  }
  Future<void> save() async {
    if (saved) {
      await ApiClient.instance.deleteJson('/api/save/$id');
      if(mounted) setState(()=>saved=false);
    } else {
      await ApiClient.instance.postJson('/api/save/$id');
      if(mounted) setState(()=>saved=true);
    }
  }
  Future<void> pin() async {
    final r=await ApiClient.instance.postJson('/api/posts/$id/pin') as Map;
    if(mounted) setState(()=>p['pinned']=r['pinned']==true);
    widget.onChanged?.call();
  }
  void openComments()=>Navigator.push(context,MaterialPageRoute(
    builder:(_)=>CommentsScreen(postId:id,post:p)));
  /// Forward raises the visible share count once for this
  /// student (correction 12); repeat forwards do not.
  void sharePost(){
    showPostShareSheet(context,p,onForwarded:(){
      if(!mounted) return;
      final next=msShareCountAfterForward(p,msSessionSharedPostIds);
      msSessionSharedPostIds.add(id);
      setState((){
        p['share_count']=next; p['shares']=next;
        p['sharedByMe']=true;
      });
    });
  }
  Future<void> edit() async {
    final ctl=TextEditingController(text:'${p['text'] ?? ''}');
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Edit post'),
      content:TextField(controller:ctl,maxLines:5,decoration:const InputDecoration(hintText:'Write something')),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Save'))]));
    if (ok==true && ctl.text.trim().isNotEmpty) {
      await act(()=>ApiClient.instance.patchJson('/api/posts/$id',{'text':ctl.text.trim()}),'Post updated');
      setState(()=>p['text']=ctl.text.trim());
    }
  }
  /// Three-dot post options, exact list: own post Promote, Edit,
  /// Share, Save, Pin, Delete; another student's Share, Save,
  /// Report. Long press opens the same menu.
  void longPress() {
    final pinned=p['pinned']==true;
    showActionSheet(context,[
      if (own) (ExpoIcons.campaign_outlined,'Promote',() async {
        await Navigator.push(context,MaterialPageRoute(
          builder:(_)=>PromoteScreen(postId:id)));
      }),
      if (own) (ExpoIcons.edit,'Edit',edit),
      (ExpoIcons.share_outlined,'Share',() async => sharePost()),
      (saved?ExpoIcons.bookmark:ExpoIcons.bookmark_outline,
        saved?'Saved':'Save',
        ()=>act(save,saved?'Removed from saved':'Saved')),
      if (own) (ExpoIcons.push_pin,pinned?'Unpin':'Pin',
        ()=>act(pin,pinned?'Post unpinned':'Post pinned')),
      if (own) (ExpoIcons.delete_forever_outlined,'Delete',() async {
        await act(()=>ApiClient.instance.deleteJson('/api/posts/$id'),'Post deleted',true);
      }),
      if (!own) (ExpoIcons.flag_outlined,'Report',()=>act(()=>ApiClient.instance.postJson('/api/posts/$id/report',{'reason':'Reported from mobile app'}),'Reported. Thank you.',true)),
    ]);
  }

  /// Approved meta lines: Home "Saki Secondary School - 2h",
  /// School "Event - 2h ago", Class "2h ago - Group Project".
  String metaLine(Map<String,dynamic> a){
    final rawAgo=timeAgo(p['created_at'] ?? p['createdAt']);
    final ago=rawAgo=='now' ? 'now' : rawAgo;
    final agoLong=ago.isEmpty||ago=='now' ? ago : '$ago ago';
    final type='${p['type'] ?? ''}'.trim();
    final school='${a['school'] ?? ''}'.trim();
    final klass='${a['class_level'] ?? a['classLevel'] ?? ''}'.trim();
    List<String> parts;
    if (widget.scope=='school' && type.isNotEmpty) {
      parts=[type, if(agoLong.isNotEmpty) agoLong];
    } else if (widget.scope=='class' && type.isNotEmpty) {
      parts=[if(agoLong.isNotEmpty) agoLong, type];
    } else {
      parts=[if(school.isNotEmpty) school else if(klass.isNotEmpty) klass,
        if(ago.isNotEmpty) ago];
    }
    return parts.where((e)=>e.isNotEmpty && e!='null').join(' \u2022 ');
  }

  /// Body text with #hashtags and @mentions picked out bold,
  /// like the approved post screen. Tapping a tag/@mention opens
  /// that student's profile.
  Widget bodyText(BuildContext c,String text){
    final dark=Theme.of(c).brightness==Brightness.dark;
    final base=TextStyle(fontSize:13.5,height:1.38,fontWeight:FontWeight.w600,
      color:dark?Colors.white:const Color(0xFF262626));
    final spans=<TextSpan>[
      for(final seg in parseMsMentions(text))
        if(seg.isMention)
          TextSpan(text:seg.text,
            style:const TextStyle(fontWeight:FontWeight.w900),
            recognizer:TapGestureRecognizer()
              ..onTap=()=>openMention(c,seg))
        else if(seg.isHashtag)
          TextSpan(text:seg.text,
            style:const TextStyle(fontWeight:FontWeight.w900))
        else
          TextSpan(text:seg.text),
    ];
    return Text.rich(TextSpan(style:base,children:spans));
  }

  /// Resolve a tapped tag/@mention to a real profile (shared
  /// with comments, see openMsMention below).
  Future<void> openMention(BuildContext c,MsTextSegment seg) =>
    openMsMention(c,seg,source:p);

  Widget countAction({required Widget icon,required String count,
      required VoidCallback? onTap})=>InkWell(
    onTap:onTap,borderRadius:BorderRadius.circular(10),
    child:Padding(padding:const EdgeInsets.symmetric(horizontal:4,vertical:5),
      child:Row(mainAxisSize:MainAxisSize.min,children:[
        icon,const SizedBox(width:5),
        Text(count,style:const TextStyle(fontSize:12.5,
          fontWeight:FontWeight.w800)),
      ])));

  /// Approved curved share arrow.
  // Approved share glyph: Expo arrow-redo-outline, no flip trick.
  Widget shareIcon(Color color,[double size=20])=>
    Icon(ExpoIcons.share_outlined,size:size,color:color);

  /// Correction 6: owner-only views, PWA counts-row text
  /// after shares. It wraps onto its own line under the
  /// counts/action row so the exact text fits a 390px card
  /// in full with no overflow and no ellipsis.
  Widget viewsLine(int views,Color ink)=>Padding(
    padding:const EdgeInsets.fromLTRB(4,1,4,5),
    child:Row(mainAxisSize:MainAxisSize.min,children:[
      Icon(ExpoIcons.visibility_outlined,size:15,color:ink),
      const SizedBox(width:4),
      Flexible(child:Text.rich(
        TextSpan(children:[
          TextSpan(text:'$views',style:const TextStyle(
            fontSize:12.5,fontWeight:FontWeight.w800)),
          const TextSpan(text:' views \u00b7 only you can see this',
            style:TextStyle(fontSize:12.5,
              fontWeight:FontWeight.w600,color:MsColors.muted)),
        ]),
        key:const ValueKey('post-views'),
        maxLines:1,overflow:TextOverflow.ellipsis)),
    ]));

  /// Correction 6 (build151 batch): the PWA gold-btn on every
  /// MiddleSchools Premium post, exact gradient, pill, shield
  /// and dark-gold text. Basic taps through to the Premium
  /// screen (the mobile Get Verified checkout, same as the
  /// Premium profile button); Premium/admin/official sees it
  /// disabled as "Verified", exactly like the PWA.
  Widget premiumPostButton(BuildContext c){
    final premium=ApiClient.instance.isPremium;
    return Semantics(
      button:true,enabled:!premium,
      label:msPremiumPostButtonLabel(premium),
      child:Material(color:Colors.transparent,
        borderRadius:BorderRadius.circular(999),
        child:InkWell(
          key:const ValueKey('premium-post-verified-button'),
          borderRadius:BorderRadius.circular(999),
          onTap:premium ? null : ()=>Navigator.push(c,
            MaterialPageRoute(builder:(_)=>const PremiumScreen())),
          child:Ink(
            decoration:BoxDecoration(
              borderRadius:BorderRadius.circular(999),
              gradient:const LinearGradient(
                begin:Alignment.topLeft,end:Alignment.bottomRight,
                colors:[Color(0xFFF6C453),Color(0xFFD4A017),
                  Color(0xFFF9E08A)]),
              boxShadow:const[BoxShadow(
                color:Color(0x73D4A017),blurRadius:10,
                offset:Offset(0,2))]),
            child:Padding(
              padding:const EdgeInsets.symmetric(
                horizontal:12,vertical:7),
              child:Row(mainAxisSize:MainAxisSize.min,children:[
                const Icon(ExpoIcons.shield_outlined,size:15,
                  color:Color(0xFF4A3200)),
                const SizedBox(width:5),
                Text(msPremiumPostButtonLabel(premium),
                  maxLines:1,softWrap:false,
                  style:const TextStyle(fontSize:13,
                    fontWeight:FontWeight.w800,
                    color:Color(0xFF4A3200))),
              ]))))));
  }

  Widget promotePostButton(BuildContext c)=>Semantics(
    button:true,label:'Promote',
    child:Material(color:Colors.transparent,
      borderRadius:BorderRadius.circular(999),
      child:InkWell(
        key:const ValueKey('promote-post-button'),
        borderRadius:BorderRadius.circular(999),
        onTap:()=>Navigator.push(c,MaterialPageRoute(
          builder:(_)=>const PromoteScreen())),
        child:Ink(
          decoration:BoxDecoration(
            borderRadius:BorderRadius.circular(999),
            gradient:const LinearGradient(
              begin:Alignment.topLeft,end:Alignment.bottomRight,
              colors:[Color(0xFFF6C453),Color(0xFFD4A017),
                Color(0xFFF9E08A)]),
            boxShadow:const[BoxShadow(
              color:Color(0x73D4A017),blurRadius:10,
              offset:Offset(0,2))]),
          child:const Padding(
            padding:EdgeInsets.symmetric(horizontal:12,vertical:7),
            child:Row(mainAxisSize:MainAxisSize.min,children:[
              Icon(ExpoIcons.campaign_outlined,size:15,
                color:Color(0xFF4A3200)),
              SizedBox(width:5),
              Text('Promote',maxLines:1,softWrap:false,
                style:TextStyle(fontSize:13,
                  fontWeight:FontWeight.w800,
                  color:Color(0xFF4A3200))),
            ]))))));
  Widget labelledAction({required Widget icon,required String label,
      String? count,required VoidCallback? onTap})=>Expanded(child:InkWell(
    onTap:onTap,
    child:Padding(padding:const EdgeInsets.symmetric(vertical:8),
      child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
        icon,const SizedBox(width:6),
        // Flexible so the labelled row never overflows a
        // narrow (390px) card.
        Flexible(child:Text(label,maxLines:1,
          overflow:TextOverflow.ellipsis,
          style:const TextStyle(fontSize:12.5,
            fontWeight:FontWeight.w800))),
        if(count!=null) ...[const SizedBox(width:6),
          Text(count,style:const TextStyle(fontSize:12,
            fontWeight:FontWeight.w600,color:MsColors.muted))],
      ]))));

  @override Widget build(BuildContext c){
    // Layout shifts (silent sync merging posts above) can
    // bring this card into view without a scroll.
    vpSchedule();
    final a=author;
    final name='${a['name'] ?? 'Student'}';
    final meta=metaLine(a);
    final image=ApiClient.instance.mediaUrl(p['image'] ?? (p['image_key']!=null?'/media/${p['image_key']}':null));
    final liked=p['liked']==true||p['myReaction']!=null||p['my_reaction']!=null;
    final dark=Theme.of(c).brightness==Brightness.dark;
    final ink=dark?Colors.white:MsColors.black;
    final likes='${p['like_count'] ?? p['likes'] ?? 0}';
    final comments='${p['comment_count'] ?? p['comments'] ?? 0}';
    final shares='${msPostShareCount(p)}';
    final views=msPostViews(p);
    final premiumPost=msIsPremiumOfficialPost(p);
    final promotePost=msIsPromoteOfficialPost(p);
    final scoped=widget.scope=='school' || widget.scope=='class';
    return Container(decoration:msCardDecoration(c),
      child:Material(color:Colors.transparent,
        borderRadius:BorderRadius.circular(20),clipBehavior:Clip.antiAlias,
        child:InkWell(onLongPress:longPress,onTap:openComments,
          child:Padding(padding:EdgeInsets.fromLTRB(14,11,14,scoped?2:4),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[
                InkWell(onTap:()=>openUserProfile(c,a),
                  customBorder:const CircleBorder(),
                  child:MsAvatar(name:name,imageUrl:ApiClient.instance.userMedia(a,'avatar'),radius:18)),
                const SizedBox(width:9),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  InkWell(onTap:()=>openUserProfile(c,a),
                    child:VerifiedName(name:name,size:14.5,
                      badge:hasVerifiedBadge({...a,'name':name}),
                      pink:isPinkBadge(name))),
                  if(meta.isNotEmpty) Padding(padding:const EdgeInsets.only(top:1),
                    child:Text(meta,maxLines:1,overflow:TextOverflow.ellipsis,
                      style:const TextStyle(color:MsColors.muted,fontSize:11.5,
                        fontWeight:FontWeight.w600))),
                ])),
                if (p['pinned']==true) const Padding(
                  padding:EdgeInsets.only(right:2),
                  child:Icon(ExpoIcons.push_pin,size:16,
                    color:Color(0xFFB8860B))),
                IconButton(icon:const Icon(ExpoIcons.more_horiz,size:20,
                    color:MsColors.muted),
                  visualDensity:VisualDensity.compact,
                  constraints:const BoxConstraints(minWidth:30,minHeight:30),
                  padding:EdgeInsets.zero,onPressed:longPress),
              ]),
              if ('${p['text'] ?? ''}'.isNotEmpty) ...[const SizedBox(height:8),
                bodyText(c,'${p['text']}')],
              if ('${p['text'] ?? ''}'.startsWith('POLL:')) PollVote(postId:id,text:'${p['text']}'),
              if (image.isNotEmpty) ...[const SizedBox(height:9),
                ClipRRect(borderRadius:BorderRadius.circular(14),
                  child:Stack(children:[
                    // Full media, never cropped: the picture keeps
                    // its own aspect at full card width and tapping
                    // opens the fullscreen viewer; video autoplays
                    // with sound at its own aspect ratio.
                    isVideoMediaUrl(image)
                      ? PostVideo(url:image,posterUrl:'${p['poster'] ?? ''}',
                          resumeId:id.isEmpty?'':'post:$id')
                      : InkWell(
                          onTap:()=>showMsImageViewer(c,image,title:'Post picture'),
                          // One canonical URL, disk-cache
                          // once, decode capped at 720.
                          child:MsCachedImage(url:image,
                            fit:BoxFit.contain,width:double.infinity,
                            decodeWidth:720,
                            animatedDecodeWidth:kAnimatedAdvertDecodeWidth,
                            shrinkAnimated:true,stillWhenDataSaver:true,
                            // Reserve this picture's own
                            // remembered aspect: a fixed tall
                            // placeholder collapsing to the
                            // real shape on scroll-back looped
                            // the feed at any post.
                            reserveAspect:true)),
                    Positioned.fill(child:IgnorePointer(child:DecoratedBox(
                      decoration:BoxDecoration(
                      borderRadius:BorderRadius.circular(14),
                      border:Border.all(color:dark
                        ?const Color(0xFF2A2A2A):MsColors.line))))),
                  ]))],
              if(!scoped) Row(children:[
                countAction(
                  icon:Icon(liked?ExpoIcons.favorite:ExpoIcons.favorite_border,
                    size:20,color:liked?MsColors.red:ink),
                  count:likes,onTap:busy?null:()=>act(like)),
                const SizedBox(width:12),
                // PWA counts row: a MiddleSchools Premium post
                // shows the gold Get Verified / Verified button
                // where other posts show the comments count.
                if(premiumPost) premiumPostButton(c)
                else if(promotePost) promotePostButton(c)
                else countAction(
                  icon:Icon(ExpoIcons.mode_comment_outlined,size:20,color:ink),
                  count:comments,onTap:openComments),
                const SizedBox(width:12),
                countAction(icon:shareIcon(ink),count:shares,
                  onTap:sharePost),
                const Spacer(),
                // PWA Premium post bar is Like / Share only; Save
                // stays in the three-dot menu, and the gold
                // button needs the width on a 390px card.
                if(!premiumPost && !promotePost) IconButton(
                  icon:Icon(saved?ExpoIcons.bookmark:ExpoIcons.bookmark_outline,
                    size:20,color:ink),
                  visualDensity:VisualDensity.compact,
                  constraints:const BoxConstraints(minWidth:30,minHeight:30),
                  padding:EdgeInsets.zero,
                  onPressed:busy?null:()=>act(save,'Saved')),
              ]),
              if(!scoped && views!=null) viewsLine(views,ink),
              if(scoped) ...[
                const SizedBox(height:9),
                Divider(height:1,thickness:1,
                  color:dark?const Color(0xFF2A2A2A):MsColors.line),
                Row(children:[
                  labelledAction(
                    icon:Icon(liked?ExpoIcons.favorite:ExpoIcons.favorite_border,
                      size:18,color:liked?MsColors.red:ink),
                    label:'Like',count:likes,
                    onTap:busy?null:()=>act(like)),
                  // Same PWA rule in School/Class: Premium post
                  // carries the gold button, no Comment action.
                  if(premiumPost) premiumPostButton(c)
                  else if(promotePost) promotePostButton(c)
                  else labelledAction(
                    icon:Icon(ExpoIcons.mode_comment_outlined,size:18,color:ink),
                    label:'Comment',count:comments,onTap:openComments),
                  labelledAction(icon:shareIcon(ink,18),label:'Share',
                    count:shares,onTap:sharePost),
                ]),
                if(views!=null) viewsLine(views,ink),
              ],
            ])))));
  }
}


/// Facebook-style comment reactions, same six as PWA. Tap Like is
/// Love (existing behaviour); long-press Like opens this picker.
const commentReactions=<({String id,String label,Color color})>[
  (id:'like',label:'Like',color:Color(0xFF1877F2)),
  (id:'love',label:'Love',color:Color(0xFFE41E3F)),
  (id:'haha',label:'Haha',color:Color(0xFFE8A200)),
  (id:'wow',label:'Wow',color:Color(0xFFE8A200)),
  (id:'sad',label:'Sad',color:Color(0xFFE8A200)),
  (id:'angry',label:'Angry',color:Color(0xFFE9710F)),
];
({String id,String label,Color color})? commentReactionMeta(dynamic id){
  for(final r in commentReactions) if(r.id=='$id') return r;
  return null;
}
class ReactionFace extends StatelessWidget{
  final String id; final double size;
  const ReactionFace({super.key,required this.id,this.size=38});
  @override Widget build(BuildContext c){
    final meta=commentReactionMeta(id) ?? commentReactions.first;
    return Container(width:size,height:size,
      decoration:BoxDecoration(shape:BoxShape.circle,
        gradient:LinearGradient(begin:Alignment.topCenter,
          end:Alignment.bottomCenter,
          colors:[meta.color.withValues(alpha:.78),meta.color]),
        boxShadow:[BoxShadow(color:meta.color.withValues(alpha:.35),
          blurRadius:7,offset:const Offset(0,3))]),
      child:id=='like'
        ?Icon(ExpoIcons.thumb_up,color:Colors.white,size:size*.55)
        :id=='love'
          ?Icon(ExpoIcons.favorite,color:Colors.white,size:size*.58)
          :CustomPaint(painter:_ReactionFacePainter(id)));
  }
}
class _ReactionFacePainter extends CustomPainter{
  final String id; const _ReactionFacePainter(this.id);
  @override void paint(Canvas canvas,Size size){
    final w=size.width,h=size.height;
    final dark=Paint()..color=id=='angry'?Colors.white:const Color(0xFF5B3A00)
      ..strokeWidth=w*.07..strokeCap=StrokeCap.round
      ..style=PaintingStyle.stroke;
    final fill=Paint()..color=dark.color;
    Offset o(double x,double y)=>Offset(w*x,h*y);
    if(id=='haha'){
      canvas.drawArc(Rect.fromCircle(center:o(.34,.42),radius:w*.11),
        3.35,2.7,false,dark);
      canvas.drawArc(Rect.fromCircle(center:o(.66,.42),radius:w*.11),
        3.35,2.7,false,dark);
      final mouth=Path()..moveTo(w*.27,h*.55)
        ..quadraticBezierTo(w*.5,h*.9,w*.73,h*.55)..close();
      canvas.drawPath(mouth,fill);
    }else if(id=='wow'){
      canvas.drawCircle(o(.35,.4),w*.055,fill);
      canvas.drawCircle(o(.65,.4),w*.055,fill);
      canvas.drawArc(Rect.fromCircle(center:o(.35,.3),radius:w*.1),
        3.5,2.4,false,dark);
      canvas.drawArc(Rect.fromCircle(center:o(.65,.3),radius:w*.1),
        3.5,2.4,false,dark);
      canvas.drawOval(Rect.fromCenter(center:o(.5,.68),
        width:w*.22,height:h*.3),fill);
    }else if(id=='sad'){
      canvas.drawCircle(o(.35,.43),w*.055,fill);
      canvas.drawCircle(o(.65,.43),w*.055,fill);
      canvas.drawLine(o(.24,.3),o(.45,.36),dark);
      canvas.drawLine(o(.76,.3),o(.55,.36),dark);
      canvas.drawArc(Rect.fromCircle(center:o(.5,.82),radius:w*.2),
        3.65,2.1,false,dark);
      final tear=Paint()..color=const Color(0xFF4DB2FF);
      canvas.drawCircle(o(.78,.62),w*.07,tear);
    }else{ // angry
      canvas.drawLine(o(.24,.3),o(.45,.42),dark);
      canvas.drawLine(o(.76,.3),o(.55,.42),dark);
      canvas.drawCircle(o(.36,.5),w*.05,fill);
      canvas.drawCircle(o(.64,.5),w*.05,fill);
      canvas.drawArc(Rect.fromCircle(center:o(.5,.86),radius:w*.2),
        3.65,2.1,false,dark);
    }
  }
  @override bool shouldRepaint(covariant _ReactionFacePainter old)=>old.id!=id;
}
Future<String?> showCommentReactionPicker(BuildContext context,
    {String? current})=>showModalBottomSheet<String>(
  context:context,showDragHandle:true,
  builder:(sheet)=>SafeArea(child:Padding(
    padding:const EdgeInsets.fromLTRB(12,2,12,18),
    child:Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
      for(final r in commentReactions)
        InkWell(key:ValueKey('comment-reaction-${r.id}'),
          onTap:()=>Navigator.pop(sheet,r.id),
          borderRadius:BorderRadius.circular(18),
          child:Padding(padding:const EdgeInsets.symmetric(horizontal:2,vertical:4),
            child:Column(mainAxisSize:MainAxisSize.min,children:[
              ReactionFace(id:r.id,size:current==r.id?44:38),
              const SizedBox(height:4),
              Text(r.label,style:TextStyle(fontSize:10.5,
                fontWeight:current==r.id?FontWeight.w900:FontWeight.w700,
                color:current==r.id?r.color:MsColors.muted)),
            ]))),
    ]))));

/// Correction 13: comment sort dropdown. Most relevant
/// ranks by likes plus replies, Most recent newest first,
/// Oldest first posted first. Sorting is instant on the
/// phone (no extra request per change, quota-safe); the
/// chosen sort also rides on the comments request.
const commentSortOptions=['Most relevant','Most recent','Oldest'];
String commentSortParam(String label)=>switch(label){
  'Most recent'=>'recent',
  'Oldest'=>'oldest',
  _=>'relevant',
};
int _commentTime(Map m){
  final v=m['createdAt'] ?? m['created_at'] ?? m['at'] ?? 0;
  final n=v is num ? v.toInt() : int.tryParse('$v') ?? 0;
  return n>0 && n<100000000000 ? n*1000 : n;
}
/// Feature 5: own comment/reply deletable only within
/// 24 hours. The worker sends canDelete and enforces the
/// same rule (410 after 24 hours); the local computation
/// only covers older payloads without the flag. Works for
/// post comments (author map, createdAt) and club comments
/// (user_id, created_at) alike.
const commentDeleteWindowMs=24*3600*1000;
bool commentCanDelete(Map m,String myId,{int? nowMs}){
  final flag=m['canDelete'];
  if(flag is bool) return flag;
  if(myId.isEmpty) return false;
  final author=m['author'];
  final authorId=author is Map ? '${author['id'] ?? ''}'
    : '${m['user_id'] ?? m['uid'] ?? ''}';
  if(authorId.isEmpty || authorId!=myId) return false;
  final created=_commentTime(m);
  if(created<=0) return false;
  final at=nowMs ?? DateTime.now().millisecondsSinceEpoch;
  return at-created<=commentDeleteWindowMs;
}
int _commentScore(Map m){
  int numOf(dynamic v)=>v is num ? v.toInt()
    : int.tryParse('$v') ?? 0;
  final likes=numOf(m['likes'] ?? m['like_count'] ??
    m['reactionCount'] ?? m['reactions_count']);
  final repliesRaw=m['replies'] ?? m['reply_count'] ??
    m['replyCount'] ?? m['comments'];
  final replies=repliesRaw is List
    ? repliesRaw.length : numOf(repliesRaw);
  return likes + replies*2;
}
/// Nested comment replies are one level deep, same as PWA:
/// a reply to a reply attaches under the top comment, and a
/// reply whose parent is missing still shows (as a top
/// comment) instead of disappearing.
String? commentParentIdOf(Map m){
  final v=m['parentId'] ?? m['parent_id'];
  final s=v==null ? '' : '$v'.trim();
  return s.isEmpty || s=='null' ? null : s;
}
Map<String,Map> _commentsById(List<dynamic> comments)=>{
  for(final raw in comments)
    if(raw is Map && raw['id']!=null) '${raw['id']}':raw,
};
/// Top comment id for [m], or null when [m] itself is a top
/// comment (including a reply whose parent is not in the list).
String? commentRootIdOf(List<dynamic> comments,Map m){
  final byId=_commentsById(comments);
  Map cur=m;
  final seen=<String>{};
  while(true){
    final parentId=commentParentIdOf(cur);
    if(parentId==null || !byId.containsKey(parentId)) break;
    if(!seen.add('${cur['id']}')) break;
    cur=byId[parentId]!;
  }
  return identical(cur,m) ? null : '${cur['id']}';
}
/// The parentId to send when replying to [m]: the top comment,
/// so reply-to-a-reply nests in the same thread.
String commentReplyParentId(List<dynamic> comments,Map m)=>
  commentRootIdOf(comments,m) ?? '${m['id']}';
/// Display order: top comments in their given (sorted) order,
/// each followed by its replies oldest first.
List<({Map<String,dynamic> comment,bool isReply,String? rootId})>
    threadedComments(List<dynamic> comments){
  final repliesByRoot=<String,List<Map<String,dynamic>>>{};
  final tops=<Map<String,dynamic>>[];
  for(final raw in comments){
    if(raw is! Map) continue;
    final m=raw.cast<String,dynamic>();
    final rootId=commentRootIdOf(comments,m);
    if(rootId==null){ tops.add(m); continue; }
    repliesByRoot.putIfAbsent(rootId,()=>[]).add(m);
  }
  for(final replies in repliesByRoot.values){
    replies.sort((a,b){
      final r=_commentTime(a).compareTo(_commentTime(b));
      return r!=0 ? r : '${a['id']}'.compareTo('${b['id']}');
    });
  }
  return [
    for(final top in tops) ...[
      (comment:top,isReply:false,rootId:null),
      for(final reply in repliesByRoot['${top['id']}'] ?? const [])
        (comment:reply,isReply:true,rootId:'${top['id']}'),
    ],
  ];
}
List<dynamic> sortComments(List<dynamic> comments,String label){
  // Only top comments take part in the chosen sort; replies
  // stay oldest-first inside their thread (threadedComments).
  final replyCounts=<String,int>{};
  for(final raw in comments){
    if(raw is! Map) continue;
    final rootId=commentRootIdOf(comments,raw);
    if(rootId!=null) replyCounts[rootId]=(replyCounts[rootId]??0)+1;
  }
  int score(Map m)=>_commentScore(m)+(replyCounts['${m['id']}']??0)*2;
  final tops=[for(final raw in comments)
    if(raw is Map && commentRootIdOf(comments,raw)==null) raw];
  final indexed=[for(var i=0;i<tops.length;i++) (i,tops[i])];
  int cmp((int,dynamic) a,(int,dynamic) b){
    final ma=a.$2 is Map ? a.$2 as Map : const {};
    final mb=b.$2 is Map ? b.$2 as Map : const {};
    var r=0;
    switch(label){
      case 'Most recent':
        r=_commentTime(mb).compareTo(_commentTime(ma)); break;
      case 'Oldest':
        r=_commentTime(ma).compareTo(_commentTime(mb)); break;
      default:
        r=score(mb).compareTo(score(ma));
        if(r==0) {
          r=_commentTime(mb).compareTo(_commentTime(ma));
        }
    }
    return r!=0 ? r : a.$1.compareTo(b.$1);
  }
  indexed.sort(cmp);
  final sortedTops=[for(final e in indexed) e.$2];
  final replies=[for(final raw in comments)
    if(raw is Map && commentRootIdOf(comments,raw)!=null) raw];
  return [...sortedTops,...replies];
}

class CommentsScreen extends StatefulWidget {
  final String postId; final Map<String,dynamic>? post;
  const CommentsScreen({super.key,required this.postId,this.post});
  @override State<CommentsScreen> createState()=>_CommentsScreenState();
}
class _CommentsScreenState extends State<CommentsScreen> {
  List<dynamic> comments=[]; bool loading=true; String? error;
  String sortLabel='Most relevant';
  final ctl=TextEditingController();
  final commentFocus=FocusNode();
  String? replyParentId;
  String? replyToName;
  // Correction 3: one comment send at a time. Text comment,
  // text reply and sticker comment/reply all post to the same
  // endpoint, so they share this lock: a double-tap on Send
  // (or Send then a sticker, or a sticker twice) can never
  // post the same comment twice. Set synchronously before
  // any await, cleared in finally on success and on failure.
  bool sendingComment=false;
  // Feature 5: comment ids with a delete in flight, so a
  // double-tap can never send the delete twice.
  final Set<String> deletingCommentIds={};
  // The exact post above the comments. Callers that already
  // hold it (feed, chat preview) pass it in; a notification
  // tap only carries the postId, so the post itself is
  // fetched once from /api/posts/:id, same as the PWA
  // openSharedPost and the chat preview card.
  Map<String,dynamic>? _post;
  bool _postFetchTried=false;
  @override void initState(){
    super.initState();
    _post=widget.post;
    load();
  }
  @override void didUpdateWidget(covariant CommentsScreen old){
    super.didUpdateWidget(old);
    if(old.postId!=widget.postId){
      _post=widget.post;
      _postFetchTried=false;
      load();
    }
  }
  @override void dispose(){ctl.dispose();commentFocus.dispose();super.dispose();}
  void startReply(Map<String,dynamic> m,String name){
    setState((){
      replyParentId=commentReplyParentId(comments,m);
      replyToName=name;
    });
    commentFocus.requestFocus();
  }
  void cancelReply()=>setState((){
    replyParentId=null;
    replyToName=null;
  });
  Future<void> load() async {
    setState((){loading=true;error=null;});
    // Fetch the exact post once, beside the comments, only
    // when the caller did not already hand it over. A failed
    // post fetch never hides the comments.
    final needPost=_post==null && !_postFetchTried &&
      widget.postId.isNotEmpty;
    if(needPost) _postFetchTried=true;
    try{
      final results=await Future.wait<dynamic>([
        ApiClient.instance.getJson(
          '/api/posts/${widget.postId}/comments'
          '?sort=${commentSortParam(sortLabel)}'),
        if(needPost)
          ApiClient.instance.getJson('/api/posts/${widget.postId}')
            .then<dynamic>((v)=>v,onError:(_)=>null),
      ]);
      comments=sortComments(
        ((results[0] as Map)['comments'] as List?)??[],sortLabel);
      if(needPost && results.length>1 && results[1] is Map){
        final post=(results[1] as Map)['post'];
        if(post is Map) _post=Map<String,dynamic>.from(post);
      }
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  // Takes the send lock, or returns false when a comment is
  // already in flight and this tap must be ignored. The flag
  // flips before the first await, so a second tap in the same
  // frame already sees it taken.
  bool _beginCommentSend(){
    if(sendingComment) return false;
    sendingComment=true;
    if(mounted) setState((){});
    return true;
  }
  void _endCommentSend(){
    sendingComment=false;
    if(mounted) setState((){});
  }
  Future<void> send() async {
    final text=ctl.text.trim(); if(text.isEmpty) return;
    if(!_beginCommentSend()) return;
    final parentId=replyParentId;
    try{
      await ApiClient.instance.postJson(
        '/api/posts/${widget.postId}/comments',
        {'text':text,'parentId':parentId});
      // Draft clears only once the post lands, so a failed
      // send keeps the student's words for another try. If
      // they kept typing while it sent, their new words stay.
      if(ctl.text.trim()==text) ctl.clear();
      if(mounted && replyParentId==parentId) cancelReply();
      await load();
    }catch(e){if(mounted) snack(context,'$e');}
    finally{_endCommentSend();}
  }
  Future<void> sendSticker(String sticker) async {
    // Correction 5: animated comment stickers are Premium
    // only. The sheet already locks them for free/basic
    // students; this guard keeps every other path to here
    // from posting one, and the worker refuses it too.
    // Premium, admin and official accounts pass isPremium.
    if(!ApiClient.instance.isPremium){
      if(mounted){
        Navigator.push(context,MaterialPageRoute(
          builder:(_)=>const PremiumScreen()));
      }
      return;
    }
    if(!_beginCommentSend()) return;
    final parentId=replyParentId;
    try{
      await ApiClient.instance.postJson(
        '/api/posts/${widget.postId}/comments',
        {'text':commentStickerText(sticker),
         'parentId':parentId});
      if(mounted && replyParentId==parentId) cancelReply();
      await load();
    }catch(e){ if(mounted) snack(context,'$e'); }
    finally{_endCommentSend();}
  }

  /// Feature 5: delete own comment/reply within 24 hours.
  /// Confirm first, one delete in flight per comment, then
  /// remove it (a top comment takes its replies) and fix
  /// the counts in place, no reload. A 410 means the
  /// 24 hours passed while reading: hide Delete and say so.
  Future<void> deleteComment(Map<String,dynamic> m) async {
    final id='${m['id'] ?? ''}';
    if(id.isEmpty || deletingCommentIds.contains(id)) return;
    final isTop=commentRootIdOf(comments,m)==null;
    final replyCount=isTop
      ? comments.where((raw)=>raw is Map &&
          commentRootIdOf(comments,raw)==id).length : 0;
    final ok=await showDialog<bool>(context:context,
      builder:(d)=>AlertDialog(
        title:const Text('Delete comment?',
          style:TextStyle(fontWeight:FontWeight.w900)),
        content:Text(replyCount>0
          ? 'This deletes your comment and its replies. '
            'This cannot be undone.'
          : 'This cannot be undone.'),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(d,false),
            child:const Text('Cancel')),
          FilledButton(
            style:FilledButton.styleFrom(
              backgroundColor:MsColors.red,
              foregroundColor:Colors.white),
            onPressed:()=>Navigator.pop(d,true),
            child:const Text('Delete')),
        ]));
    if(ok!=true || !mounted) return;
    if(deletingCommentIds.contains(id)) return;
    setState(()=>deletingCommentIds.add(id));
    try{
      final r=await ApiClient.instance
        .deleteJson('/api/comments/$id');
      final serverIds=r is Map && r['deletedIds'] is List
        ? (r['deletedIds'] as List).map((e)=>'$e').toSet()
        : <String>{};
      final removeIds=serverIds.isNotEmpty ? serverIds : {
        id,
        if(isTop)
          for(final raw in comments)
            if(raw is Map && commentRootIdOf(comments,raw)==id)
              '${raw['id']}',
      };
      if(!mounted) return;
      setState((){
        final before=comments.length;
        comments.removeWhere((raw)=>raw is Map &&
          removeIds.contains('${raw['id']}'));
        final removed=before-comments.length;
        final post=_post;
        if(post!=null && removed>0){
          for(final key in ['comments','comment_count']){
            final n=int.tryParse('${post[key] ?? ''}');
            if(n!=null) post[key]=n-removed<0 ? 0 : n-removed;
          }
        }
        if(replyParentId!=null &&
            removeIds.contains(replyParentId)){
          replyParentId=null;
          replyToName=null;
        }
      });
      snack(context,'Comment deleted.');
    }catch(e){
      if(!mounted) return;
      if(e is ApiException && e.status==410){
        setState(()=>m['canDelete']=false);
      }
      snack(context,'$e');
    }finally{
      if(mounted) setState(()=>deletingCommentIds.remove(id));
    }
  }
  Future<void> reactComment(Map<String,dynamic> m,String reaction) async {
    final was=m['myReaction']?.toString();
    final old=int.tryParse('${m['like_count'] ?? m['likes'] ?? 0}') ?? 0;
    final next=was==reaction?null:reaction;
    setState((){ m['myReaction']=next; m['liked']=next!=null;
      m['likes']=old+(was==null&&next!=null?1:was!=null&&next==null?-1:0);
      m['like_count']=m['likes']; });
    try{
      final r=await ApiClient.instance.postJson(
        '/api/comments/${m['id']}/react',{'reaction':reaction}) as Map;
      if(mounted) setState((){
        if(r['likes']!=null){m['likes']=r['likes'];m['like_count']=r['likes'];}
        if(r.containsKey('myReaction')){m['myReaction']=r['myReaction'];
          m['liked']=r['myReaction']!=null;}
        if(r['reactions']!=null)m['reactions']=r['reactions'];
      });
    }catch(e){
      if(mounted) setState((){m['myReaction']=was;m['liked']=was!=null;
        m['likes']=old;m['like_count']=old;});
      if(mounted) snack(context,'$e');
    }
  }
  Future<void> pickCommentReaction(Map<String,dynamic> m) async {
    // Long-press comment reactions are Premium only (Zenas
    // 2026-12-28); tap Like/Love stays free. Server enforces
    // the same gate, this is the honest upsell instead of a
    // picker that would fail.
    if(!ApiClient.instance.isPremium){
      await showModalBottomSheet<void>(context:context,
        showDragHandle:true,
        builder:(sheet)=>SafeArea(child:Padding(
          padding:const EdgeInsets.fromLTRB(20,2,20,20),
          child:Column(mainAxisSize:MainAxisSize.min,
            crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Text('Comment reactions are Premium',
              style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
            const SizedBox(height:8),
            const Text('Long-press reactions on comments are for '
              'MiddleSchools Premium students. Tap Like stays free '
              'for everybody.'),
            const SizedBox(height:14),
            FilledButton(
              style:FilledButton.styleFrom(
                backgroundColor:MsColors.black,
                foregroundColor:MsColors.yellow),
              onPressed:(){ Navigator.pop(sheet);
                Navigator.push(context,MaterialPageRoute(
                  builder:(_)=>const PremiumScreen())); },
              child:const Text(
                'Get Premium - \u20a61,000 / 30 days')),
          ]))));
      return;
    }
    final picked=await showCommentReactionPicker(context,
      current:m['myReaction']?.toString());
    if(picked!=null&&mounted) await reactComment(m,picked);
  }
  void emojiSheet(){
    const emojis=['😀','😂','🥰','😍','🤔','👍','👏','🙏','🔥','⭐','❤️','🎉','📚','✏️','🏆','💡'];
    var tab=0;
    showModalBottomSheet(context:context,showDragHandle:true,
      builder:(sheet)=>StatefulBuilder(builder:(sheet,setSheet){
        final premium=ApiClient.instance.isPremium;
        final ids=tab==0?stickerEmojiIds:stickerCharIds;
        Widget tabButton(String label,int value)=>InkWell(
          onTap:()=>setSheet(()=>tab=value),
          borderRadius:BorderRadius.circular(999),
          child:Container(padding:const EdgeInsets.symmetric(horizontal:14,vertical:6),
            decoration:BoxDecoration(
              color:tab==value?MsColors.black:const Color(0xFFF0EBDD),
              borderRadius:BorderRadius.circular(999)),
            child:Text(label,style:TextStyle(fontWeight:FontWeight.w900,fontSize:12.5,
              color:tab==value?Colors.white:MsColors.black))));
        return SafeArea(child:Padding(
          padding:const EdgeInsets.fromLTRB(14,2,14,16),
          child:Column(mainAxisSize:MainAxisSize.min,
            crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Text('Emoji',style:TextStyle(fontSize:15,fontWeight:FontWeight.w900)),
            const SizedBox(height:8),
            Wrap(spacing:6,runSpacing:6,children:[
              for(final e in emojis) InkWell(
                onTap:(){ setState(()=>ctl.text='${ctl.text}$e'); Navigator.pop(sheet); },
                child:Padding(padding:const EdgeInsets.all(6),
                  child:Text(e,style:const TextStyle(fontSize:26)))),
            ]),
            const SizedBox(height:14),
            Row(children:[
              const Text('Premium stickers',
                style:TextStyle(fontSize:15,fontWeight:FontWeight.w900)),
              const SizedBox(width:8),
              Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
                decoration:BoxDecoration(color:MsColors.yellow,borderRadius:BorderRadius.circular(10)),
                child:const Text('PREMIUM',style:TextStyle(fontSize:11,fontWeight:FontWeight.w900))),
              const Spacer(),tabButton('Emoji',0),const SizedBox(width:6),
              tabButton('Characters',1),
            ]),
            const SizedBox(height:10),
            // Real animated WebP stickers, same catalog as chat
            // and the PWA. The old sheet sent plain emoji
            // characters, so nothing animated ever showed.
            SizedBox(height:220,child:GridView.builder(
              gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount:5,mainAxisSpacing:8,crossAxisSpacing:8),
              itemCount:ids.length,
              itemBuilder:(_,i){
                final id=ids[i];
                return InkWell(
                  key:ValueKey('comment-sticker-$id'),
                  onTap:(){
                    Navigator.pop(sheet);
                    if(premium){ sendSticker(id); }
                    else Navigator.push(context,MaterialPageRoute(
                      builder:(_)=>const PremiumScreen()));
                  },
                  borderRadius:BorderRadius.circular(16),
                  child:Stack(alignment:Alignment.center,children:[
                    Container(decoration:BoxDecoration(
                      color:const Color(0xFFFFF6D6),
                      borderRadius:BorderRadius.circular(16),
                      border:Border.all(color:MsColors.line))),
                    Padding(padding:const EdgeInsets.all(6),
                      child:MsAnimatedSticker(id:id,size:64)),
                    if(!premium) const Icon(ExpoIcons.lock,size:18),
                  ]));
              })),
            if(!premium) ...[
              const SizedBox(height:10),
              FilledButton(
                style:FilledButton.styleFrom(backgroundColor:MsColors.black,
                  foregroundColor:MsColors.yellow),
                onPressed:(){Navigator.pop(sheet);
                  Navigator.push(context,MaterialPageRoute(
                    builder:(_)=>const PremiumScreen()));},
                child:const Text('Get Premium for stickers - ₦1,000 / 30 days')),
            ],
          ])));
      }));
  }
  @override Widget build(BuildContext c){
    final p=_post??{};
    final dark=Theme.of(c).brightness==Brightness.dark;
    return Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:0),
    appBar:AppBar(automaticallyImplyLeading:false,titleSpacing:16,
      toolbarHeight:56,title:const MsLogo(),actions:[
        MsBellButton(onTap:()=>snack(c,'Notifications')),
        const SizedBox(width:14)]),
    body:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(6,0,14,4),child:Row(children:[
        IconButton(icon:const Icon(ExpoIcons.arrow_back,size:20),
          visualDensity:VisualDensity.compact,
          onPressed:()=>Navigator.maybePop(c)),
        const Text('Post',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900,
          letterSpacing:-0.4)),
        const Spacer(),
        const Icon(ExpoIcons.more_horiz,color:MsColors.muted,size:20),
      ])),
      Expanded(child:loading||error!=null
        ? LoadState(loading:loading,error:error,onRetry:load)
        : ListView(padding:const EdgeInsets.fromLTRB(12,2,12,14),children:[
            if(p.isNotEmpty) PostCard(post:p),
            const SizedBox(height:14),
            Row(children:[
              const Text('Comments',
                style:TextStyle(fontSize:15.5,fontWeight:FontWeight.w900,
                  letterSpacing:-0.3)),
              const SizedBox(width:7),
              Text('${comments.length}',
                style:const TextStyle(fontSize:13,fontWeight:FontWeight.w700,
                  color:MsColors.muted)),
              const Spacer(),
              PopupMenuButton<String>(
                initialValue:sortLabel,
                onSelected:(v)=>setState((){
                  sortLabel=v;
                  comments=sortComments(comments,v);
                }),
                itemBuilder:(_)=>[for(final label
                    in commentSortOptions)
                  PopupMenuItem(value:label,child:Text(label,
                    style:TextStyle(
                      fontWeight:label==sortLabel
                        ?FontWeight.w900:FontWeight.w600)))],
                child:Row(mainAxisSize:MainAxisSize.min,children:[
                  Text(sortLabel,style:const TextStyle(
                    color:MsColors.muted,fontSize:11.5,
                    fontWeight:FontWeight.w700)),
                  const Icon(ExpoIcons.keyboard_arrow_down,
                    color:MsColors.muted,size:16),
                ])),
            ]),
            const SizedBox(height:10),
            if(comments.isEmpty) const Padding(padding:EdgeInsets.all(14),
              child:Text('No comments yet. Be first.',
                style:TextStyle(color:MsColors.muted,fontWeight:FontWeight.w600))),
            for(final entry in threadedComments(comments))
              Builder(builder:(_){
              final m=entry.comment;
              final isReply=entry.isReply;
              final author=m['author'] is Map
                ? Map<String,dynamic>.from(m['author'] as Map)
                : const <String,dynamic>{};
              final name='${author['name'] ?? m['name'] ?? m['author_name'] ?? 'Student'}';
              final likes=m['likes'] ?? m['like_count'] ?? 0;
              final stickerId=msStickerIdFromValue(
                    m['sticker'] ?? m['stickerId']) ??
                  commentStickerId('${m['text'] ?? ''}');
              // Comment body: sticker, legacy sticker, or
              // text with clickable @tags. Never selectable:
              // long press here is the reaction picker (the
              // same Premium gate as long-press Like), with
              // no text selection and no copy/download
              // toolbar in the way.
              final Widget commentBody=stickerId!=null
                // Correction 16: animated sticker,
                // never raw MS_STICKER text.
                ? MsAnimatedSticker(id:stickerId,size:96)
                : '${m['text'] ?? ''}'.startsWith('MS_STICKER:')
                  // Legacy emoji sticker, or an unknown
                  // marker shown as a sticker, not text.
                  ? ('${m['text']}'.substring(11).trim().length<=2
                    ? Text('${m['text']}'.substring(11),
                        style:const TextStyle(fontSize:44))
                    : const Row(mainAxisSize:MainAxisSize.min,
                        children:[
                          Icon(ExpoIcons.emoji_emotions_outlined,
                            size:28,color:MsColors.muted),
                          SizedBox(width:6),
                          Text('Sticker',style:TextStyle(
                            color:MsColors.muted,
                            fontWeight:FontWeight.w700)),
                        ]))
                  : MsMentionText('${m['text'] ?? ''}',
                      source:m,
                      style:const TextStyle(fontSize:13,height:1.35,
                        fontWeight:FontWeight.w600));
              return Padding(padding:EdgeInsets.only(bottom:12,
                  left:isReply?36:0),child:Row(
                crossAxisAlignment:CrossAxisAlignment.start,children:[
                InkWell(onTap:()=>openUserProfile(c,{
                    ...author,
                    'id':author['id'] ?? m['user_id'] ?? m['uid'],
                    'name':name,
                    'avatar':ApiClient.instance.mediaUrl(author['avatar'] ?? author['avatar_key'] ?? m['avatar'] ?? m['avatar_key'])}),
                  customBorder:const CircleBorder(),
                  child:MsAvatar(name:name,imageUrl:ApiClient.instance.mediaUrl(author['avatar'] ?? author['avatar_key'] ?? m['avatar'] ?? m['avatar_key']),radius:isReply?14:17)),
                const SizedBox(width:8),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),
                    decoration:BoxDecoration(
                      color:dark?const Color(0xFF1E1E1E):MsColors.grey,
                      borderRadius:BorderRadius.circular(14)),
                    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Row(children:[
                        Flexible(child:InkWell(onTap:()=>openUserProfile(c,{
                            ...author,
                            'id':author['id'] ?? m['user_id'] ?? m['uid'],
                            'name':name,
                            'avatar':ApiClient.instance.mediaUrl(author['avatar'] ?? author['avatar_key'] ?? m['avatar'] ?? m['avatar_key'])}),
                          child:VerifiedName(name:name,size:12.5,
                            badge:hasVerifiedBadge({...author,'name':name}),
                            pink:isPinkBadge(name)))),
                        const SizedBox(width:7),
                        Text(timeAgo(m['created_at'] ?? m['createdAt']),
                          style:const TextStyle(color:MsColors.muted,fontSize:10.5,
                            fontWeight:FontWeight.w600)),
                      ]),
                      const SizedBox(height:2),
                      GestureDetector(
                        key:ValueKey('comment-body-${m['id']}'),
                        behavior:HitTestBehavior.opaque,
                        onLongPress:()=>pickCommentReaction(m),
                        child:SelectionContainer.disabled(
                          child:commentBody)),
                    ])),
                  Padding(padding:const EdgeInsets.only(left:6,top:2),
                    child:Row(children:[
                      InkWell(
                        key:ValueKey('comment-like-${m['id']}'),
                        onTap:()=>reactComment(m,'love'),
                        onLongPress:()=>pickCommentReaction(m),
                        child:Padding(
                          padding:const EdgeInsets.symmetric(horizontal:6,vertical:5),
                          child:Row(mainAxisSize:MainAxisSize.min,children:[
                            if(commentReactionMeta(m['myReaction'])!=null) ...[
                              ReactionFace(id:'${m['myReaction']}',size:16),
                              const SizedBox(width:4),
                            ],
                            Text(commentReactionMeta(m['myReaction'])?.label ?? 'Like',
                              style:TextStyle(
                                color:commentReactionMeta(m['myReaction'])?.color ?? MsColors.muted,
                                fontSize:12,fontWeight:FontWeight.w700)),
                          ]))),
                      InkWell(
                        key:ValueKey('comment-reply-${m['id']}'),
                        onTap:()=>startReply(m,name),
                        child:const Padding(
                          padding:EdgeInsets.symmetric(horizontal:6,vertical:5),
                          child:Text('Reply',style:TextStyle(
                            color:MsColors.muted,fontSize:12,
                            fontWeight:FontWeight.w700)))),
                      if(commentCanDelete(m,ApiClient.instance.myId))
                        InkWell(
                          key:ValueKey('comment-delete-${m['id']}'),
                          onTap:deletingCommentIds.contains('${m['id']}')
                            ? null : ()=>deleteComment(m),
                          child:Padding(
                            padding:const EdgeInsets.symmetric(
                              horizontal:6,vertical:5),
                            child:Text(
                              deletingCommentIds.contains('${m['id']}')
                                ? 'Deleting...' : 'Delete',
                              style:TextStyle(
                                color:deletingCommentIds
                                    .contains('${m['id']}')
                                  ? MsColors.muted : MsColors.red,
                                fontSize:12,
                                fontWeight:FontWeight.w700)))),
                      const SizedBox(width:4),
                      if(commentReactionMeta(m['myReaction'])!=null)
                        ReactionFace(id:'${m['myReaction']}',size:14)
                      else
                        const Icon(ExpoIcons.favorite_border,
                          color:MsColors.muted,size:14),
                      const SizedBox(width:4),
                      Text('$likes',style:const TextStyle(
                        color:MsColors.muted,fontSize:12,
                        fontWeight:FontWeight.w700)),
                    ])),
                ])),
              ]));
            }),
          ])),
      Container(
        decoration:BoxDecoration(
          color:dark?const Color(0xFF111111):Colors.white,
          border:Border(top:BorderSide(
            color:dark?const Color(0xFF2A2A2A):MsColors.line))),
        child:SafeArea(top:false,child:Column(
          mainAxisSize:MainAxisSize.min,children:[
          if(replyToName!=null) Padding(
            padding:const EdgeInsets.fromLTRB(16,8,8,0),
            child:Row(children:[
              Expanded(child:Text('Replying to $replyToName',
                style:const TextStyle(fontSize:12.5,
                  fontWeight:FontWeight.w800,color:MsColors.muted),
                overflow:TextOverflow.ellipsis)),
              TextButton(
                key:const ValueKey('comment-reply-cancel'),
                onPressed:cancelReply,
                child:const Text('Cancel')),
            ])),
          Padding(
          padding:const EdgeInsets.fromLTRB(12,8,12,10),child:Row(children:[
          MsAvatar(name:ApiClient.instance.myName,
            imageUrl:ApiClient.instance.userMedia(ApiClient.instance.user,'avatar'),radius:16),
          const SizedBox(width:8),
          Expanded(child:Container(
            decoration:BoxDecoration(
              color:dark?const Color(0xFF1E1E1E):MsColors.grey,
              borderRadius:BorderRadius.circular(23)),
            child:Row(children:[
              Expanded(child:TextField(controller:ctl,
                focusNode:commentFocus,
                style:const TextStyle(fontSize:13.5,fontWeight:FontWeight.w600),
                decoration:InputDecoration(
                  hintText:replyToName==null
                    ? 'Write a comment...'
                    : 'Reply to $replyToName...',
                  filled:false,border:InputBorder.none,
                  enabledBorder:InputBorder.none,
                  focusedBorder:InputBorder.none,
                  contentPadding:const EdgeInsets.fromLTRB(14,9,4,9)),
                onSubmitted:(_)=>send())),
              IconButton(icon:const Icon(ExpoIcons.emoji_emotions_outlined,size:20),
                tooltip:'Emoji and premium stickers',onPressed:emojiSheet),
            ]))),
          const SizedBox(width:7),
          Material(color:MsColors.black,shape:const CircleBorder(),
            child:IconButton(key:const ValueKey('comment-send'),
              icon:const Icon(ExpoIcons.send,color:Colors.white,size:17),
              tooltip:'Send comment',
              onPressed:sendingComment?null:send)),
        ])),
          ]))),
    ]));
  }
}

class PollVote extends StatefulWidget {
  final String postId; final String text;
  const PollVote({super.key,required this.postId,required this.text});
  @override State<PollVote> createState()=>_PollVoteState();
}
class _PollVoteState extends State<PollVote> {
  Map<int,int> counts={}; int? mine; bool loading=true;
  List<String> get options=>widget.text.split('\n').skip(1)
    .map((e)=>e.replaceFirst(RegExp(r'^\d+\.\s*'),'')).where((e)=>e.isNotEmpty).toList();
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    try{ final r=await ApiClient.instance.getJson('/api/posts/${widget.postId}/comments') as Map;
      counts={};
      for(final e in ((r['comments'] as List?)??[])){
        final m=Map<String,dynamic>.from(e as Map);
        final match=RegExp(r'^POLL_VOTE:(\d+)$').firstMatch('${m['text'] ?? ''}'.trim());
        if(match!=null){ final i=int.parse(match.group(1)!);
          counts[i]=(counts[i]??0)+1;
          if('${m['user_id'] ?? (m['author'] is Map ? (m['author'] as Map)['id'] : '')}'==ApiClient.instance.myId) mine=i; }
      }
    }catch(_){}
    if(mounted) setState(()=>loading=false);
  }
  @override Widget build(BuildContext c){
    final total=counts.values.fold<int>(0,(a,b)=>a+b);
    final dark=Theme.of(c).brightness==Brightness.dark;
    return Padding(padding:const EdgeInsets.only(top:9),child:Column(children:[
      for(var i=0;i<options.length;i++) Padding(
        padding:const EdgeInsets.only(bottom:6),
        child:Material(color:Colors.transparent,
          borderRadius:BorderRadius.circular(14),clipBehavior:Clip.antiAlias,
          child:InkWell(
            onTap:mine!=null?null:() async {
              try{ await ApiClient.instance.postJson('/api/posts/${widget.postId}/comments',
                {'text':'POLL_VOTE:$i'}); setState(()=>mine=i); load(); }
              catch(e){ if(c.mounted) snack(c,'$e'); }
            },
            child:Container(
              decoration:BoxDecoration(
                borderRadius:BorderRadius.circular(14),
                border:Border.all(color:mine==i?MsColors.yellow
                  :(dark?const Color(0xFF2A2A2A):MsColors.line),
                  width:mine==i?1.6:1)),
              child:Stack(children:[
                if(!loading && total>0) Positioned.fill(child:
                  FractionallySizedBox(alignment:Alignment.centerLeft,
                    widthFactor:(counts[i]??0)/total,
                    child:Container(color:const Color(0xFFFFF0B8)))),
                Padding(padding:const EdgeInsets.symmetric(
                    horizontal:12,vertical:9),
                  child:Row(children:[
                    Expanded(child:Text(options[i],
                      style:const TextStyle(fontSize:13,
                        fontWeight:FontWeight.w800))),
                    if(!loading) Text(
                      '${counts[i]??0} votes${total>0?' (${((counts[i]??0)*100/total).round()}%)':''}${mine==i?' - your vote':''}',
                      style:const TextStyle(fontSize:11.5,
                        fontWeight:FontWeight.w700,color:MsColors.muted)),
                  ])),
              ]))))),
    ]));
  }
}

/// Post video inline (item 11). Data Saver OFF: autoplays
/// UNMUTED with no tap while at least 60 percent visible
/// (or covering half the viewport), legacy no-poster
/// included, Range-streaming the compressed clip at once
/// and playing from disk when a saved copy exists. Data
/// Saver ON: poster plus tap-to-play, load nothing until
/// the tap; that tap saves the compressed 360p-class
/// clip to the disk cache and plays from file, so a
/// rewatch costs zero data. One audible video at a time
/// app-wide (MsAudibleArbiter), controller disposed when
/// fully offscreen, on a hidden tab, covered, or when the
/// app backgrounds. A manual pause is respected until
/// the video leaves and re-enters; a manual mute is
/// respected across autoplay. No crop: aspect ratio
/// comes from the video itself. An advert video
/// ([advert]) always uses the shrunk 360p-class
/// rendition, Data Saver or not (item 10).
class PostVideo extends StatefulWidget {
  final String url; final String posterUrl; final bool advert;
  /// Stable post identity for per-student resume
  /// (Correction 4); empty falls back to the canonical
  /// URL. Advert videos never resume.
  final String resumeId;
  const PostVideo({super.key, required this.url,
    this.posterUrl='', this.advert=false, this.resumeId=''});
  @override State<PostVideo> createState()=>_PostVideoState();
}
class _PostVideoState extends State<PostVideo>
    with WidgetsBindingObserver, MsVideoVisibility {
  // Remembered video aspect per URL: the 16/9 poster frame
  // expanding to a portrait video on scroll-back moved
  // the feed the same way fixed photo placeholders did.
  static final _knownAspects=<String,double>{};
  double get _frameAspect=>_knownAspects[widget.url] ?? 16/9;
  VideoPlayerController? ctl; bool ready=false; bool failed=false;
  bool muted=false; bool userPaused=false; bool _wasEligible=false;
  bool _loading=false; bool _streamRetried=false; int _loadGen=0;
  bool _playRequested=false; double? scrubbing;
  bool _tapStarted=false;
  MsCacheCancelToken? _downloadToken;
  // Account and identity captured when this controller
  // loads, so a save on dispose can never land under a
  // different student who signed in afterwards.
  String _resumeAccount=''; String _resumeIdentity='';
  String get _identity=>widget.advert ? ''
      : msVideoResumeIdentity(
          resumeId:widget.resumeId,url:widget.url);
  void _remember({bool force=false}){
    final c=ctl; if(c==null) return;
    unawaited(MsVideoResumeStore.remember(
      accountId:_resumeAccount,identity:_resumeIdentity,
      position:c.value.position,duration:c.value.duration,
      force:force));
  }
  bool get _saver=>AppSettings.instance.dataSaver;
  // Data Saver ON, or mobile data with the autoplay
  // switch OFF (problem 12): poster plus tap, load
  // nothing until the tap.
  bool get _awaitingTap=>(_saver ||
      MsNetwork.instance.mobileAutoplayGateActive) && !_tapStarted;

  @override void initState(){ super.initState(); vpInit();
    MsNetwork.instance.addListener(_onGate);
    AppSettings.instance.addListener(_onGate);
    MsNetwork.instance.refresh();
  }
  void _onGate(){ if(mounted){ setState((){}); vpSchedule(); } }
  @override void didChangeDependencies(){
    super.didChangeDependencies(); vpDeps();
  }
  @override void didUpdateWidget(PostVideo old){
    super.didUpdateWidget(old);
    if(old.url!=widget.url){
      _downloadToken?.cancel(); _loading=false;
      _loadGen++; _streamRetried=false; failed=false;
      userPaused=false; _wasEligible=false; _tapStarted=false;
      _disposeController(); vpSchedule();
    }
  }
  @override void dispose(){
    _downloadToken?.cancel();
    MsNetwork.instance.removeListener(_onGate);
    AppSettings.instance.removeListener(_onGate);
    _loadGen++; vpDispose(); _disposeController(); super.dispose();
  }
  void _disposeController(){
    // Scrolling away, covering, backgrounding or a url
    // change: keep this student's place first. A
    // controller disposed mid-load sits at zero and
    // must not clear the place it never reached.
    if(ready) _remember(force:true);
    MsAudibleArbiter.release(this);
    ctl?.removeListener(_tick); ctl?.dispose(); ctl=null;
    ready=false;
  }
  void _tick(){
    final c=ctl;
    if(c!=null && c.value.isPlaying){
      _playRequested=false;
      _remember();
    }
    if(c!=null && c.value.hasError && !failed && mounted){
      // Prepared then errored: one automatic retry the other
      // way (cached file -> evict + Range stream) before any
      // failed state is shown.
      if(!_streamRetried){
        _streamRetried=true; _disposeController();
        MsMediaCache.evict(widget.url);
        setState((){});
        vpSchedule();
      } else {
        setState(()=>failed=true);
      }
      return;
    }
    if(mounted && ready) setState((){});
  }
  bool get _eligible => vpSurfaceVisible &&
      shouldAutoplayVideo(vpFraction,vpViewportFraction);

  /// Scroll / lifecycle / layout entry point. Loads only when
  /// properly in view, plays unmuted, pauses when partly away,
  /// disposes when fully offscreen or the surface is hidden.
  @override void vpEvaluate(){
    if(!mounted) return;
    final fraction=vpFraction;
    if(fraction==0 || !vpSurfaceVisible){
      _wasEligible=false;
      // Scrolled away mid-download: abort the HTTP stream
      // at once (problem 9), never finish it unseen.
      if(_loading){ _downloadToken?.cancel(); _loading=false; }
      if(ctl!=null){ _disposeController(); setState((){}); }
      return;
    }
    final eligible=_eligible;
    if(eligible && !_wasEligible){ userPaused=false; _playRequested=false; }
    _wasEligible=eligible;
    if(!eligible){
      if(ctl!=null && ctl!.value.isPlaying){
        MsAudibleArbiter.release(this);
        ctl!.pause();
        _remember(force:true);
        if(mounted && ready) setState((){});
      }
      return;
    }
    if(failed) return;
    // Data Saver ON: poster plus tap, load nothing yet.
    if(_awaitingTap) return;
    if(ctl==null && !_loading) _load();
    else if(ready && ctl!=null && !ctl!.value.isPlaying &&
        !userPaused && !_playRequested) {
      _playRequested=true;
      _play();
    }
  }
  Future<void> _load() async {
    _loading=true;
    final gen=++_loadGen;
    final url=widget.url;
    _resumeAccount=ApiClient.instance.myId;
    _resumeIdentity=_identity;
    final saver=_saver || _tapStarted;
    final token=MsCacheCancelToken();
    _downloadToken=token;
    // Check the disk before any download. The Data Saver
    // tap saves the compressed clip to disk first, then
    // plays from file (rewatch zero data). Data Saver
    // OFF autoplay Range-streams at once, playing from
    // disk only when a saved copy already exists, so the
    // first frame is never held behind a whole download.
    final file=_streamRetried
        ? null
        : saver
            ? await MsMediaCache.videoFile(url,
                downloadUrl:msVideoVariantUrl(url,dataSaver:true),
                cancelToken:token)
            : await MsMediaCache.videoFile(url,cachedOnly:true);
    if(token.isCancelled){ _loading=false; return; }
    if(!mounted || gen!=_loadGen || url!=widget.url){
      _loading=false; return;
    }
    if(!_eligible){ _loading=false; return; }
    final c=file!=null
        ? VideoPlayerController.file(file)
        : VideoPlayerController.networkUrl(Uri.parse(msVideoVariantUrl(url,dataSaver:saver||widget.advert)),
            httpHeaders:ApiClient.instance.mediaHeadersFor(url) ?? {});
    ctl=c;
    c.addListener(_tick);
    try {
      await c.initialize().timeout(const Duration(seconds:90));
    } catch(_){
      _loading=false;
      if(!mounted || ctl!=c) return;
      _disposeController();
      if(!_streamRetried){
        _streamRetried=true;
        await MsMediaCache.evict(url);
        if(mounted) setState((){});
        vpSchedule();
      } else if(mounted) {
        setState(()=>failed=true);
      }
      return;
    }
    _loading=false;
    if(!mounted || ctl!=c) return;
    // Continue where this student stopped. Under Data
    // Saver this load only runs after their tap, so the
    // poster-plus-tap rule is untouched; with Data Saver
    // OFF autoplay stays unmuted, just from the saved
    // place instead of the beginning.
    final resumeAt=await MsVideoResumeStore.restore(
      accountId:_resumeAccount,identity:_resumeIdentity,
      duration:c.value.duration);
    if(!mounted || ctl!=c) return;
    try {
      await c.setLooping(true);
      await c.setVolume(muted?0:1);
      if(resumeAt!=null) await c.seekTo(resumeAt);
    } catch(_){}
    if(mounted && ctl==c) setState(()=>ready=true);
    vpSchedule();
  }
  Future<void> _play() async {
    final c=ctl; if(c==null) return;
    MsAudibleArbiter.claim(this,_pauseFromArbiter);
    try {
      await c.setVolume(muted?0:1);
      await c.play();
    } catch(_){}
    if(mounted) setState((){});
  }
  void _pauseFromArbiter(){
    // Another audible video took over: stay paused until this
    // one leaves and re-enters view (or the student taps play).
    userPaused=true;
    ctl?.pause();
    _remember(force:true);
    if(mounted && ready) setState((){});
  }
  Future<void> togglePlay() async {
    if(_awaitingTap){
      // The Data Saver tap: save the compressed clip to
      // disk and play it; the rewatch costs zero data.
      _tapStarted=true; userPaused=false; _wasEligible=false;
      if(mounted) setState((){});
      vpSchedule();
      return;
    }
    if(failed){
      // Tap on the failed state retries from scratch, after
      // the automatic retry already ran.
      _streamRetried=false; failed=false; userPaused=false;
      _disposeController();
      if(mounted) setState((){});
      vpSchedule();
      return;
    }
    final c=ctl; if(c==null) return;
    if(c.value.isPlaying){
      userPaused=true;
      MsAudibleArbiter.release(this);
      await c.pause();
      _remember(force:true);
      if(mounted) setState((){});
    } else {
      userPaused=false; _playRequested=true;
      await _play();
    }
  }
  Future<void> toggleMute() async {
    muted=!muted;
    await ctl?.setVolume(muted?0:1);
    if(mounted) setState((){});
  }
  Future<void> openFullscreen() async {
    // Fullscreen claims the arbiter and covers this surface, so
    // this controller is disposed; on return it reloads from
    // cache and autoplays again if still in view.
    _remember(force:true);
    await Navigator.push(context,MaterialPageRoute(
      builder:(_)=>MsFullscreenVideo(url:widget.url,
        posterUrl:widget.posterUrl,resumeId:_identity)));
    _wasEligible=false;
    if(mounted) vpSchedule();
  }
  Widget ctlButton(Widget icon,String tip,VoidCallback onTap)=>IconButton(
    icon:icon,tooltip:tip,onPressed:onTap,
    visualDensity:VisualDensity.compact,
    constraints:const BoxConstraints(minWidth:34,minHeight:34),
    padding:EdgeInsets.zero);
  String clock(Duration d){
    final m=d.inMinutes.toString().padLeft(2,'0');
    final sec=(d.inSeconds%60).toString().padLeft(2,'0');
    return '$m:$sec';
  }
  @override Widget build(BuildContext c){
    vpSchedule();
    if(failed) return AspectRatio(aspectRatio:_frameAspect,
      child:ColoredBox(color:Colors.black,child:GestureDetector(
        onTap:togglePlay,behavior:HitTestBehavior.opaque,
        child:const Center(child:Column(mainAxisSize:MainAxisSize.min,
          children:[Icon(ExpoIcons.videocam_off_rounded,size:34,
              color:Colors.white70),
            SizedBox(height:6),
            Text('Tap to retry',style:TextStyle(color:Colors.white70,
              fontSize:12,fontWeight:FontWeight.w700))])))));
    // Data Saver ON: poster plus tap-to-play. The poster
    // itself is disk-cache-once at the canonical URL.
    if(_awaitingTap) return AspectRatio(aspectRatio:_frameAspect,
      child:Stack(fit:StackFit.expand,children:[
        MsVideoPoster(videoUrl:widget.url,
          posterUrl:widget.posterUrl,fit:BoxFit.cover),
        GestureDetector(onTap:togglePlay,
          behavior:HitTestBehavior.opaque,
          child:const Center(child:Column(
            mainAxisSize:MainAxisSize.min,children:[
              CircleAvatar(radius:26,
                backgroundColor:Color(0x99000000),
                child:Icon(ExpoIcons.play_arrow,
                  color:Colors.white,size:30)),
              SizedBox(height:6),
              Text('Tap to play',style:TextStyle(
                color:Colors.white,fontSize:12,
                fontWeight:FontWeight.w700))]))),
      ]));
    // Loading: poster (or black for legacy) plus spinner.
    if(!ready || ctl==null) return AspectRatio(aspectRatio:_frameAspect,
      child:Stack(fit:StackFit.expand,children:[
        MsVideoPoster(videoUrl:widget.url,
          posterUrl:widget.posterUrl,fit:BoxFit.cover),
        const Center(child:CircularProgressIndicator(
          color:MsColors.yellow)),
      ]));
    final v=ctl!.value;
    if(v.aspectRatio>0) _knownAspects[widget.url]=v.aspectRatio;
    final dur=v.duration.inMilliseconds/1000.0;
    final pos=(scrubbing ?? v.position.inMilliseconds/1000.0)
      .clamp(0.0,dur==0?0.0:dur);
    return AspectRatio(
      aspectRatio:v.aspectRatio==0?16/9:v.aspectRatio,
      child:Stack(fit:StackFit.expand,children:[
        ColoredBox(color:Colors.black,child:VideoPlayer(ctl!)),
        GestureDetector(onTap:togglePlay,behavior:HitTestBehavior.opaque,
          child:Center(child:v.isPlaying ? const SizedBox.shrink()
            : const CircleAvatar(radius:26,backgroundColor:Color(0x99000000),
                child:Icon(ExpoIcons.play_arrow,color:Colors.white,size:30)))),
        Positioned(left:0,right:0,bottom:0,child:Container(
          decoration:const BoxDecoration(gradient:LinearGradient(
            begin:Alignment.topCenter,end:Alignment.bottomCenter,
            colors:[Colors.transparent,Color(0xB3000000)])),
          padding:const EdgeInsets.fromLTRB(4,10,4,2),
          child:Row(children:[
            ctlButton(Icon(v.isPlaying?ExpoIcons.pause:ExpoIcons.play_arrow,
                color:Colors.white,size:22),
              v.isPlaying?'Pause':'Play',togglePlay),
            Text(clock(Duration(milliseconds:(pos*1000).round())),
              style:const TextStyle(color:Colors.white,fontSize:11,
                fontWeight:FontWeight.w700)),
            Expanded(child:SliderTheme(
              data:SliderTheme.of(c).copyWith(
                trackHeight:3,
                thumbShape:const RoundSliderThumbShape(enabledThumbRadius:6),
                overlayShape:const RoundSliderOverlayShape(overlayRadius:12)),
              child:Slider(
                value:pos,min:0,max:dur==0?1:dur,
                activeColor:MsColors.yellow,inactiveColor:Colors.white38,
                onChanged:dur==0?null:(x)=>setState(()=>scrubbing=x),
                onChangeEnd:(x) async {
                  await ctl!.seekTo(Duration(milliseconds:(x*1000).round()));
                  _remember(force:true);
                  if(mounted) setState(()=>scrubbing=null);
                }))),
            Text(clock(v.duration),
              style:const TextStyle(color:Colors.white,fontSize:11,
                fontWeight:FontWeight.w700)),
            ctlButton(Icon(muted?ExpoIcons.volume_off_rounded
                  :ExpoIcons.volume_up_rounded,color:Colors.white,size:21),
              muted?'Unmute':'Mute',toggleMute),
            ctlButton(const MsFullscreenIcon(size:19),
              'Fullscreen',openFullscreen),
          ]))),
      ]));
  }
}

/// One run of post text: plain, #hashtag, or a tappable
/// tag/@mention carrying its student id or @tag.
class MsTextSegment {
  final String text;
  final String? mentionId;
  final String? mentionName;
  final String? mentionTag;
  final bool isHashtag;
  const MsTextSegment(this.text,{this.mentionId,this.mentionName,
    this.mentionTag,this.isHashtag=false});
  bool get isMention=>mentionId!=null || mentionTag!=null;
}

/// The @tag for a student name: "Ogunyinka Mercy" -> ogunyinka.mercy
String msTagForName(String name)=>name.trim().toLowerCase()
  .replaceAll(RegExp(r"[^a-z0-9]+"),'.')
  .replaceAll(RegExp(r'^\.+|\.+$'),'');

/// Split post text into plain/hashtag/mention segments.
/// Handles @[Name](studentId) and plain @first.last tags; the
/// bracket form displays as @Name.
List<MsTextSegment> parseMsMentions(String text){
  final re=RegExp(r'@\[([^\]]+)\]\(([^)]+)\)|@([\w.]+)|#([\w.]+)');
  final out=<MsTextSegment>[];
  var last=0;
  for(final m in re.allMatches(text)){
    if(m.start>last) out.add(MsTextSegment(text.substring(last,m.start)));
    if(m.group(1)!=null){
      out.add(MsTextSegment('@${m.group(1)}',
        mentionId:m.group(2),mentionName:m.group(1)));
    } else if(m.group(3)!=null){
      // A trailing dot is sentence punctuation, not part of the tag.
      var tag=m.group(3)!;
      var suffix='';
      while(tag.endsWith('.')){ tag=tag.substring(0,tag.length-1); suffix='.$suffix'; }
      if(tag.isEmpty){ out.add(MsTextSegment(m.group(0)!)); }
      else {
        out.add(MsTextSegment('@$tag',mentionTag:tag));
        if(suffix.isNotEmpty) out.add(MsTextSegment(suffix));
      }
    } else {
      out.add(MsTextSegment(m.group(0)!,isHashtag:true));
    }
    last=m.end;
  }
  if(last<text.length) out.add(MsTextSegment(text.substring(last)));
  return out;
}

/// Resolve a tapped tag/@mention to a real profile, exactly
/// like the PWA linkifyMentions/openUsername: an id in
/// @[Name](id) opens directly; a plain @first.last first
/// matches any tagged students carried on the source post or
/// comment, then /api/search for that exact tag. A tag that
/// matches nobody says so, it never opens a wrong student.
Future<void> openMsMention(BuildContext c,MsTextSegment seg,
    {Map<String,dynamic>? source}) async {
  if(seg.mentionId!=null && seg.mentionId!.isNotEmpty){
    Navigator.push(c,MaterialPageRoute(builder:(_)=>UserProfileScreen(
      userId:seg.mentionId,name:seg.mentionName)));
    return;
  }
  final tag=(seg.mentionTag ?? '').toLowerCase();
  if(tag.isEmpty) return;
  for(final key in ['tags','tagged','mentions','taggedUsers']){
    final raw=source?[key];
    if(raw is List){
      for(final e in raw){
        if(e is Map){
          final u=Map<String,dynamic>.from(e);
          if(msTagForName('${u['name'] ?? ''}')==tag ||
             '${u['tag'] ?? ''}'.toLowerCase()==tag ||
             '${u['username'] ?? ''}'.toLowerCase()==tag){
            Navigator.push(c,MaterialPageRoute(builder:(_)=>
              UserProfileScreen(user:u,userId:'${u['id'] ?? ''}',
                name:'${u['name'] ?? ''}')));
            return;
          }
        }
      }
    }
  }
  try{
    final q=tag.replaceAll(RegExp(r'[._]+'),' ');
    final r=await ApiClient.instance.getJson(
      '/api/search?q=${Uri.encodeQueryComponent(q)}') as Map;
    final students=(r['students'] as List?) ??
      (r['users'] as List?) ?? (r['results'] as List?) ?? [];
    Map<String,dynamic>? match;
    for(final e in students){
      if(e is Map){
        final u=Map<String,dynamic>.from(e);
        if(msTagForName('${u['name'] ?? ''}')==tag ||
           '${u['username'] ?? ''}'.toLowerCase()==tag){
          match=u; break;
        }
      }
    }
    if(!c.mounted) return;
    final found=match;
    if(found!=null){
      Navigator.push(c,MaterialPageRoute(builder:(_)=>UserProfileScreen(
        user:found,userId:'${found['id'] ?? ''}',
        name:'${found['name'] ?? ''}')));
    } else {
      snack(c,'Could not find @$tag');
    }
  }catch(e){ if(c.mounted) snack(c,'$e'); }
}

/// Comment text with clickable @tags, like the PWA comment
/// body. Plain rich text on purpose, never SelectableText:
/// a long press on a comment opens the reaction picker, it
/// must not start text selection or a copy/download toolbar.
/// Owns its tap recognizers and disposes them with the row.
class MsMentionText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final Map<String,dynamic>? source;
  const MsMentionText(this.text,{super.key,this.style,this.source});
  @override State<MsMentionText> createState()=>_MsMentionTextState();
}
class _MsMentionTextState extends State<MsMentionText> {
  List<MsTextSegment> _segments=[];
  List<TapGestureRecognizer> _recognizers=[];
  @override void initState(){super.initState();_rebuild();}
  @override void didUpdateWidget(covariant MsMentionText old){
    super.didUpdateWidget(old);
    if(old.text!=widget.text) _rebuild();
  }
  @override void dispose(){
    for(final r in _recognizers) r.dispose();
    super.dispose();
  }
  void _rebuild(){
    for(final r in _recognizers) r.dispose();
    _segments=parseMsMentions(widget.text);
    _recognizers=[
      for(final seg in _segments)
        if(seg.isMention)
          TapGestureRecognizer()
            ..onTap=()=>openMsMention(context,seg,
              source:widget.source),
    ];
  }
  @override Widget build(BuildContext c){
    var next=0;
    return Text.rich(TextSpan(style:widget.style,children:[
      for(final seg in _segments)
        if(seg.isMention)
          TextSpan(text:seg.text,
            style:const TextStyle(fontWeight:FontWeight.w900),
            recognizer:_recognizers[next++])
        else if(seg.isHashtag)
          TextSpan(text:seg.text,
            style:const TextStyle(fontWeight:FontWeight.w900))
        else
          TextSpan(text:seg.text),
    ]));
  }
}
