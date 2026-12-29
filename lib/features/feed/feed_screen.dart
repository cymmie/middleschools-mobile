import 'dart:async';
import 'package:flutter/material.dart';
import '../../host/expo_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../post/post_card.dart';
import '../stories/stories_screen.dart';
import '../create_post/create_post_screen.dart';
import '../profile/profile_screen.dart';
import '../stories/create_story_screen.dart';
import '../../host/push_calls.dart';
import '../../host/realtime.dart';
import '../../host/cache_sync.dart';

/// Real feed for home, school and class scopes from /api/posts.
/// Stories on home from /api/stories. Advertisement Sponsored card
/// inside feed, never popup. Adsterra Smart Link opens only when
/// the student taps Learn More inside this same card; placement
/// is unchanged and it never auto-opens or pops up.
///
/// Premium approved layout (ui-approved/home, school, class):
/// warm white background, 12px gutters, tight 12px card spacing,
/// white 20px-radius cards with layered soft shadow (MsCard /
/// msCardDecoration), Nunito hierarchy - 900 headings, 800 names,
/// 600 body, muted 12.5 meta lines.

/// Silent-sync merge that never reshuffles what is on screen:
/// posts already visible keep their exact relative order (their
/// data is refreshed in place), deleted posts drop out, and each
/// genuinely new post is inserted just before the first visible
/// post that follows it in the server order (or at the end).
/// The server order itself is never re-sorted on the client:
/// Home ranking is the per-user algorithm in GET /api/posts,
/// School/Class are server chronological with pinned first, and
/// Promote/Advertisement cards are inserted slots, not a sort.
List<dynamic> mergeFeedOrder(List<dynamic> visible,
    List<dynamic> incoming) {
  String idOf(dynamic e) => '${(e as Map)['id'] ?? ''}';
  final fresh = {for (final e in incoming) idOf(e): e};
  final merged = [for (final e in visible)
    if (fresh.containsKey(idOf(e))) fresh[idOf(e)]];
  final visibleIds = visible.map(idOf).toSet();
  for (var i = 0; i < incoming.length; i++) {
    final e = incoming[i];
    if (visibleIds.contains(idOf(e))) continue;
    // First later server post that is already visible anchors it.
    var anchor = -1;
    for (var j = i + 1; j < incoming.length; j++) {
      final idx = merged.indexWhere((m) => idOf(m) == idOf(incoming[j]));
      if (idx >= 0) { anchor = idx; break; }
    }
    if (anchor >= 0) { merged.insert(anchor, e); }
    else { merged.add(e); }
  }
  return msDedupePosts(merged);
}

/// Delta merge: new posts front (after pinned), compact updates
/// applied in place, deleted removed. Silent sync never refetches
/// the whole feed and never reshuffles visible order.
List<dynamic> mergeDeltaFeed(List<dynamic> visible, Map delta) {
  final deleted = {for (final id in (delta['deletedIds'] as List? ?? [])) '$id'};
  final out = [for (final e in visible)
    if (!deleted.contains('${(e as Map)['id']}')) Map<String,dynamic>.from(e)];
  final byId = {for (final e in out) '${e['id']}': e};
  for (final raw in (delta['updates'] as List? ?? [])) {
    final u = Map<String,dynamic>.from(raw as Map);
    final old = byId['${u['id']}'];
    if (old == null) continue;
    old['text'] = u['text']; old['image'] = u['image'];
    old['poster'] = u['poster']; old['pinned'] = u['pinned'];
    old['likes'] = u['likes']; old['comments'] = u['comments'];
    old['liked'] = u['liked']; old['myReaction'] = u['myReaction'];
    if (u['authorAvatar'] != null && old['author'] is Map) {
      (old['author'] as Map)['avatar'] = u['authorAvatar'];
    }
  }
  final fresh = [for (final e in (delta['posts'] as List? ?? []))
    if (!byId.containsKey('${(e as Map)['id']}')) e];
  final pinned = out.where((e) => e['pinned'] == true).toList();
  final rest = out.where((e) => e['pinned'] != true).toList();
  return msDedupePosts([...pinned, ...fresh, ...rest]);
}

/// Correction 6: one card per post id, first server
/// occurrence wins. Duplicate rows (algorithm draw, cache
/// plus delta) shared one ValueKey and made the list jump
/// and loop around post 3 instead of scrolling to the top.
List<dynamic> msDedupePosts(List<dynamic> posts){
  final seen=<String>{}; final out=<dynamic>[];
  for(final e in posts){
    if(e is! Map){ out.add(e); continue; }
    final id='${e['id'] ?? ''}';
    if(id.isNotEmpty && !seen.add(id)) continue;
    out.add(e);
  }
  return out;
}
/// Correction 6/7: a silent sync must never reshuffle or
/// prepend while the student is scrolled down reading.
/// The new server order is held and applied when they
/// return to the top (or pull-refresh, which is explicit).
bool msShouldDeferFeedUpdate({required bool silent,
    required double scrollOffset})=>
  silent && scrollOffset>120;
/// While deferred, visible cards still get fresh counts
/// in place: same ids, same order, same scroll position.
List<dynamic> msRefreshVisibleFeedData(List<dynamic> visible,
    List<dynamic> incoming){
  final fresh={for(final e in incoming)
    if(e is Map) '${e['id'] ?? ''}':e};
  return [for(final e in visible)
    if(e is Map && fresh.containsKey('${e['id'] ?? ''}'))
      fresh['${e['id'] ?? ''}'] else e];
}

/// Promote + Advertisement slot after the 2nd post and then every
/// 4th post, exactly the PWA Home pattern, now in every scope.
/// Whether an incoming server sequence replaces the visible order
/// wholesale instead of merging into it. Silent syncs merge (no
/// reshuffle while reading) ONLY within the same feed epoch: the
/// server sequence is a per-user rotating sequential-probability
/// draw per epoch, so when the epoch rolls over the new sequence
/// must be adopted or the rotation never reaches the phone (the
/// old merge froze the first-load order for the whole session,
/// pull-to-refresh included). Explicit loads always adopt.
/// School/Class send no epoch and keep merging as before.
bool shouldAdoptFeedOrder({required bool silent,
    required bool hasPosts, required int? visibleEpoch,
    required int? incomingEpoch}) =>
  !silent || !hasPosts ||
  (incomingEpoch != null && visibleEpoch != null &&
   incomingEpoch != visibleEpoch);

bool feedSlotAfter(int postIndex) =>
    postIndex == 1 || (postIndex + 1) % 4 == 0;
/// Rotating Promote sequence: slot n shows promoted[n % length],
/// so the sequence is preserved across silent syncs (the list is
/// fetched once, never reshuffled or refetched in background).
Map<String,dynamic>? promotedForSlot(List<dynamic> promoted, int slot) =>
  promoted.isEmpty ? null
    : Map<String,dynamic>.from(promoted[slot % promoted.length] as Map);

const timetableDays=['Monday','Tuesday','Wednesday','Thursday','Friday'];
/// Timetable rows for one day, in server (period) order.
List<Map<String,dynamic>> timetableForDay(List<dynamic> timetable,
    String day) => [for (final e in timetable)
  if ('${(e as Map)['day'] ?? ''}' == day)
    Map<String,dynamic>.from(e)];

class FeedScreen extends StatefulWidget {
  final String scope; final String title;
  const FeedScreen({super.key, required this.scope, required this.title});
  @override State<FeedScreen> createState()=>_FeedScreenState();
}
class _FeedScreenState extends State<FeedScreen> {
  List<dynamic> posts=[]; List<dynamic> stories=[];
  int? _feedEpoch; static int _refreshCount=0;
  List<dynamic> promoted=[]; bool _promotedTried=false;
  bool loading=true; String? error;
  Map<String,dynamic>? community; List<dynamic> timetable=[];
  String ttDay=timetableDays[
    (DateTime.now().weekday-1).clamp(0,4)];
  StreamSubscription<Map<String,dynamic>>? _pushSub;
  bool _stale=false;
  final _scroll=ScrollController();
  // Server order held while reading below the top
  // (corrections 6/7); applied on return to the top.
  List<dynamic>? _pendingPosts;
  int get _tabIndex=>widget.scope=='school'?1:widget.scope=='class'?2:0;
  @override void initState(){super.initState();load();
    // Correction 7 realtime: Firebase push syncs the visible
    // feed silently. No refresh, no blink, no scroll jump.
    // A hidden visited tab never refetches on push (three feeds
    // reloading per event burned quota); it marks itself stale
    // and delta-syncs once when the student returns to it.
    // Chat/call pushes never reload a feed.
    _pushSub=PushCalls.events.stream.listen((d){
      final kind='${d['kind'] ?? ''}';
      if(kind=='message'||kind=='group_message'||kind=='call') return;
      // Realtime domain signals: only feed domains delta-sync
      // a feed. A chats/notifications/friends flip must not
      // refetch posts.
      final domain=d['domain'];
      if(domain is String && !realtimeDomainRefreshesFeed(domain)) return;
      if(shellTab.value!=_tabIndex){ _stale=true; return; }
      load(silent:true);
    });
    shellTab.addListener(_onShellTab);
    _scroll.addListener(_onFeedScroll);}
  void _onFeedScroll(){
    if(!_scroll.hasClients) return;
    final pending=_pendingPosts;
    if(pending!=null && _scroll.offset<=60){
      _pendingPosts=null;
      if(mounted) setState(()=>posts=pending);
    }
  }
  void _onShellTab(){
    if(shellTab.value==_tabIndex && _stale){
      _stale=false; load(silent:true);
    }
  }
  @override void dispose(){
    shellTab.removeListener(_onShellTab);
    _scroll.removeListener(_onFeedScroll);
    _scroll.dispose();
    _pushSub?.cancel();super.dispose();}
  Future<void> load({bool silent=false,
      bool pullRefresh=false}) async {
    if(!silent && posts.isEmpty) setState((){loading=true;error=null;});
    try {
      if(posts.isEmpty){
        final cached=await LocalCache.get('feed_${widget.scope}');
        if(cached is List && cached.isNotEmpty){
          posts=msDedupePosts(cached); if(mounted) setState(()=>loading=false);
        }
      }
      // Strict refresh rule: every explicit pull-to-refresh sends
      // a fresh nonce, server returns a new sequence immediately
      // with latest front. Initial load and every other
      // non-silent load send no nonce, so HTTP/CDN caching
      // and the etag cache can work (problem 15). Silent
      // sync is delta only: since + known ids, new/updates/
      // deleted, no full feed, no reshuffle.
      final since=posts.fold<int>(0,(m,e){
        final t=((e as Map)['createdAt'] as num?)?.toInt() ?? 0;
        return t>m?t:m;});
      final useDelta=silent && posts.isNotEmpty && since>0;
      final path=useDelta
        ? '/api/posts?scope=${widget.scope}&since=$since&known=${Uri.encodeQueryComponent(posts.map((e)=>'${(e as Map)['id']}').join(','))}'
        : '/api/posts?scope=${widget.scope}${pullRefresh && widget.scope=='home' ? '&refresh=${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}x${++_refreshCount}' : ''}';
      final r=await ApiClient.instance.getJson(path) as Map;
      List<dynamic> nextPosts;
      if(useDelta && r['delta']==true){
        nextPosts=mergeDeltaFeed(posts,Map<String,dynamic>.from(r));
      } else {
        final incoming=msDedupePosts((r['posts'] as List?) ?? []);
        final incomingEpoch=(r['feedEpoch'] as num?)?.toInt();
        // Server order is adopted as sent: Home is the
        // algorithm/FYP/latest mix, School/Class latest at
        // the top. The phone never re-sorts either scope.
        nextPosts=shouldAdoptFeedOrder(silent:silent,
              hasPosts:posts.isNotEmpty,visibleEpoch:_feedEpoch,
              incomingEpoch:incomingEpoch)
          ? incoming : mergeFeedOrder(posts,incoming);
        if(incomingEpoch!=null) _feedEpoch=incomingEpoch;
      }
      nextPosts=msDedupePosts(nextPosts);
      final offset=_scroll.hasClients ? _scroll.offset : 0.0;
      if(msShouldDeferFeedUpdate(silent:silent,
          scrollOffset:offset) && posts.isNotEmpty){
        // Reading below the top: hold the new order, refresh
        // visible counts in place, scroll stays exactly put
        // and post 1 stays reachable (corrections 6/7).
        _pendingPosts=nextPosts;
        posts=msRefreshVisibleFeedData(posts,nextPosts);
      } else {
        _pendingPosts=null;
        posts=nextPosts;
      }
      await LocalCache.put('feed_${widget.scope}',nextPosts);
      // Promote rotation: fetch once (again only on an explicit
      // non-silent reload), never on silent sync.
      if(!_promotedTried || !silent){
        _promotedTried=true;
        try { final pr=await ApiClient.instance.getJson('/api/promoted');
          promoted=((pr as Map)['promoted'] as List?) ?? [];
        } catch(_){}
      }
      if (widget.scope=='home' && !silent) {
        try { final s=await ApiClient.instance.getJson('/api/stories');
          stories=((s as Map)['stories'] as List?) ?? []; } catch(_){}
      }
      if (widget.scope!='home' && !silent) {
        // Shared five-minute cache: School, Class, My Classes
        // and pull-refresh never refetch communities in a loop.
        try { community=await ApiClient.instance.communities(); }
        catch(_){}
      }
      if (widget.scope=='class' && !silent) {
        try { final t=await ApiClient.instance.getJson('/api/class/timetable');
          timetable=((t as Map)['timetable'] as List?) ?? []; } catch(_){}
      }
    } catch(e){ if(posts.isEmpty) error='$e'; }
    if(mounted) setState(()=>loading=false);
    // Explicit pull-refresh adopts the rotated/latest
    // sequence at the top, so the student sees it from
    // post 1. Silent sync never moves the scroll.
    if(!silent && _scroll.hasClients && _scroll.offset>0){
      _scroll.animateTo(0,
        duration:const Duration(milliseconds:300),
        curve:Curves.easeOut);
    }
  }

  Future<void> openCreate({String? type,String text=''}) async {
    final done=await Navigator.push(context,MaterialPageRoute(builder:(_)=>
      CreatePostScreen(initialScope:widget.scope,initialType:type,initialText:text)));
    if(done==true) load(silent:true);
  }

  /// Approved create-post type chip: tinted rounded pill,
  /// coloured icon, bold label. Tints stay yellow/red/green.
  Widget typeChip(String label,IconData icon,Color bg,Color iconColor,
      String type,String prefix)=>Material(color:bg,
    borderRadius:BorderRadius.circular(12),clipBehavior:Clip.antiAlias,
    child:InkWell(onTap:()=>openCreate(type:type,text:prefix),
      child:Padding(padding:const EdgeInsets.symmetric(
          horizontal:11,vertical:7),
        child:Row(mainAxisSize:MainAxisSize.min,children:[
          Icon(icon,size:16,color:iconColor),const SizedBox(width:6),
          Text(label,style:const TextStyle(fontSize:12,
            fontWeight:FontWeight.w800,color:MsColors.black)),
        ]))));

  /// Distinct real post authors, for the school members avatar stack.
  List<Map<String,dynamic>> memberAvatars(){
    final seen=<String>{}; final out=<Map<String,dynamic>>[];
    for(final raw in posts){
      final e=Map<String,dynamic>.from(raw as Map);
      final a=e['author'] is Map
        ? Map<String,dynamic>.from(e['author'] as Map)
        : {'id':e['uid'],'name':e['name'],'avatar':ApiClient.instance.userMedia(e,'avatar')};
      final key='${a['id'] ?? a['name'] ?? ''}';
      if(key.isEmpty || !seen.add(key)) continue;
      out.add(a);
      if(out.length==4) break;
    }
    return out;
  }

  Widget statBlock(String value,String label)=>Column(
    crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(value,style:const TextStyle(fontSize:18,fontWeight:FontWeight.w900,
        letterSpacing:-0.4,height:1.1)),
      const SizedBox(height:1),
      Text(label,style:const TextStyle(color:MsColors.muted,fontSize:11.5,
        fontWeight:FontWeight.w600)),
    ]);


  Map<String,dynamic>? get classRep {
    final klass=community?['class'];
    if(klass is Map && klass['rep'] is Map) {
      return Map<String,dynamic>.from(klass['rep'] as Map);
    }
    return null;
  }
  bool get isClassRep =>
    classRep!=null && '${classRep!['id'] ?? ''}'==ApiClient.instance.myId;

  Future<void> claimClassRep() async {
    try {
      await ApiClient.instance.postJson('/api/class/rep');
      if(mounted) snack(context,'You are now the class representative.');
      await load(silent:true);
    } catch(e){ if(mounted) snack(context,'$e'); }
  }

  /// Schoolmates (School) / Classmates (Class) list from the real
  /// /api/schoolmates roster; Class filters sameClass. Tapping a
  /// student opens their profile.
  Future<void> openMembers() async {
    final isClass=widget.scope=='class';
    List<dynamic> mates=[];
    try {
      final r=await ApiClient.instance.getJson('/api/schoolmates') as Map;
      mates=((r['schoolmates'] as List?) ?? [])
        .where((e)=>!isClass || (e as Map)['sameClass']==true).toList();
    } catch(e){ if(mounted) snack(context,'$e'); return; }
    if(!mounted) return;
    await showModalBottomSheet<void>(context:context,showDragHandle:true,
      isScrollControlled:true,
      builder:(sheet)=>SafeArea(child:Padding(
        padding:const EdgeInsets.fromLTRB(16,2,16,16),
        child:Column(mainAxisSize:MainAxisSize.min,
          crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(isClass?'Classmates':'Schoolmates',
            style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
          const SizedBox(height:3),
          Text(isClass?'Students in your class'
              :'Students in your school',
            style:const TextStyle(color:MsColors.muted,fontSize:12.5)),
          const SizedBox(height:10),
          if(mates.isEmpty)
            const Padding(padding:EdgeInsets.symmetric(vertical:18),
              child:Text('No students here yet.',
                style:TextStyle(color:MsColors.muted,
                  fontWeight:FontWeight.w700)))
          else ConstrainedBox(
            constraints:const BoxConstraints(maxHeight:420),
            child:ListView.builder(shrinkWrap:true,
              itemCount:mates.length,
              itemBuilder:(_,i){
                final u=Map<String,dynamic>.from(mates[i] as Map);
                return ListTile(
                  leading:MsAvatar(name:'${u['name'] ?? 'Student'}',
                    imageUrl:ApiClient.instance.userMedia(u,'avatar'),radius:21),
                  title:VerifiedName(name:'${u['name'] ?? 'Student'}',
                    size:14.5,badge:hasVerifiedBadge(u),
                    pink:isPinkBadge('${u['name'] ?? ''}')),
                  subtitle:Text(
                    [u['class_level'] ?? u['classLevel'],u['school']]
                      .where((e)=>e!=null && '$e'.isNotEmpty).join(' - '),
                    maxLines:1,overflow:TextOverflow.ellipsis),
                  onTap:(){
                    Navigator.pop(sheet);
                    openUserProfile(context,u);
                  });
              })),
        ]))));
  }

  Widget schoolHeader(Map<String,dynamic> me){
    final school=Map<String,dynamic>.from((community?['school'] as Map?)??{});
    final name='${school['name'] ?? me['school'] ?? 'School'}';
    final members=school['memberCount'] ?? '';
    final online=school['onlineCount'] ?? school['online'];
    final photos=posts.where((e)=>'${(e as Map)['image'] ?? e['imageKey'] ?? ''}'.isNotEmpty).toList();
    final cover=photos.isEmpty?'':ApiClient.instance.mediaUrl('${(photos.first as Map)['image'] ?? ''}');
    final avatars=memberAvatars();
    final dark=Theme.of(context).brightness==Brightness.dark;
    return Container(decoration:msCardDecoration(context),
      child:ClipRRect(borderRadius:BorderRadius.circular(20),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Stack(children:[
            Container(height:148,width:double.infinity,color:MsColors.black,
              child:cover.isEmpty
                ? const Center(child:Icon(ExpoIcons.school_outlined,
                    color:MsColors.yellow,size:56))
                : MsCachedImage(url:cover,fit:BoxFit.cover,
                    decodeWidth:720,
                    errorBuilder:()=>const Center(child:Icon(
                      ExpoIcons.school_outlined,color:MsColors.yellow,size:56)))),
            const Positioned.fill(child:DecoratedBox(
              decoration:BoxDecoration(gradient:LinearGradient(
                begin:Alignment.topCenter,end:Alignment.bottomCenter,
                colors:[Colors.transparent,Color(0x33000000)],
                stops:[0.55,1])))),
            Positioned(left:14,bottom:12,child:Container(
              decoration:BoxDecoration(
                borderRadius:BorderRadius.circular(15),
                border:Border.all(color:Colors.white,width:3),
                boxShadow:const[BoxShadow(color:Color(0x33000000),
                  blurRadius:14,offset:Offset(0,5))]),
              child:ClipRRect(borderRadius:BorderRadius.circular(12),
                child:Image.asset('assets/icon/icon-512.png',
                  width:58,height:58,fit:BoxFit.cover)))),
            if(photos.isNotEmpty) Positioned(right:12,bottom:12,child:Container(
              padding:const EdgeInsets.symmetric(horizontal:8,vertical:5),
              decoration:BoxDecoration(color:const Color(0xB3000000),
                borderRadius:BorderRadius.circular(20)),
              child:Row(mainAxisSize:MainAxisSize.min,children:[
                const Icon(ExpoIcons.photo_camera_outlined,
                  color:Colors.white,size:13),
                const SizedBox(width:5),
                Text('${photos.length} photos',
                  style:const TextStyle(color:Colors.white,fontSize:11,
                    fontWeight:FontWeight.w800)),
              ]))),
          ]),
          Padding(padding:const EdgeInsets.fromLTRB(14,12,14,13),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[
                Flexible(child:Text(name,maxLines:2,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900,
                    letterSpacing:-0.5,height:1.12))),
                const SizedBox(width:6),
                Icon(ExpoIcons.verified,size:18,
                  color:dark?Colors.white:MsColors.black),
              ]),
              const SizedBox(height:5),
              const Row(children:[
                Icon(ExpoIcons.location_on_outlined,size:14,color:MsColors.muted),
                SizedBox(width:4),
                Text('Saki, Oyo State',style:TextStyle(color:MsColors.muted,
                  fontSize:12.5,fontWeight:FontWeight.w600)),
              ]),
              const SizedBox(height:12),
              Row(children:[
                InkWell(onTap:openMembers,
                  borderRadius:BorderRadius.circular(8),
                  child:statBlock('$members','Schoolmates')),
                if(avatars.isNotEmpty) ...[
                  const SizedBox(width:12),
                  SizedBox(width:26.0+(avatars.length-1)*15,height:26,
                    child:Stack(children:[
                      for(var i=0;i<avatars.length;i++)
                        Positioned(left:i*15.0,child:Container(
                          decoration:BoxDecoration(shape:BoxShape.circle,
                            border:Border.all(
                              color:dark?const Color(0xFF171717):Colors.white,
                              width:2)),
                          child:MsAvatar(name:'${avatars[i]['name'] ?? 'S'}',
                            imageUrl:ApiClient.instance.userMedia(avatars[i],'avatar'),
                            radius:11.5))),
                    ])),
                ],
                if(online!=null) ...[
                  const SizedBox(width:14),
                  Container(width:1,height:28,
                    color:dark?const Color(0xFF2A2A2A):MsColors.line),
                  const SizedBox(width:14),
                  Container(width:8,height:8,decoration:const BoxDecoration(
                    color:MsColors.green,shape:BoxShape.circle)),
                  const SizedBox(width:8),
                  statBlock('$online','Online now'),
                ],
                const Spacer(),
                const Icon(ExpoIcons.people_outline,color:MsColors.muted,size:19),
              ]),
              const SizedBox(height:12),
              // Auto joined and followed from school/class on signup:
              // no Join or Follow button here, Share only.
              Material(color:Colors.transparent,
                borderRadius:BorderRadius.circular(14),
                clipBehavior:Clip.antiAlias,
                child:InkWell(onTap:() async {
                    await Clipboard.setData(ClipboardData(
                      text:'$name on MiddleSchools - https://middleschools.pages.dev'));
                    if(mounted) snack(context,'School link copied');
                  },
                  child:Container(height:42,alignment:Alignment.center,
                    decoration:BoxDecoration(
                      borderRadius:BorderRadius.circular(14),
                      border:Border.all(
                        color:dark?const Color(0xFF2A2A2A):MsColors.line)),
                    child:const Row(mainAxisAlignment:MainAxisAlignment.center,
                      children:[
                        Icon(ExpoIcons.share_outlined,size:16),
                        SizedBox(width:8),
                        Text('Share',style:TextStyle(fontSize:13.5,
                          fontWeight:FontWeight.w900)),
                      ])))),
            ])),
        ])));
  }

  Widget classHeader(Map<String,dynamic> me){
    final klass=Map<String,dynamic>.from((community?['class'] as Map?)??{});
    final name='${klass['name'] ?? me['class_level'] ?? 'Class'}';
    final members=klass['memberCount'] ?? '';
    final online=klass['onlineCount'] ?? klass['online'];
    final rep=klass['rep'] as Map?;
    final dark=Theme.of(context).brightness==Brightness.dark;
    return MsCard(padding:const EdgeInsets.all(13),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          ClipRRect(borderRadius:BorderRadius.circular(13),
            child:Image.asset('assets/icon/icon-512.png',
              width:58,height:58,fit:BoxFit.cover)),
          const SizedBox(width:11),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
            children:[
              Row(children:[
                Flexible(child:Text(name,maxLines:1,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(fontSize:21,fontWeight:FontWeight.w900,
                    letterSpacing:-0.6,height:1.1))),
                const SizedBox(width:8),
                Container(padding:const EdgeInsets.symmetric(
                    horizontal:8,vertical:3),
                  decoration:BoxDecoration(color:MsColors.black,
                    borderRadius:BorderRadius.circular(20)),
                  child:const Row(mainAxisSize:MainAxisSize.min,children:[
                    Icon(ExpoIcons.circle,color:MsColors.yellow,size:8),
                    SizedBox(width:5),
                    Text('Class',style:TextStyle(color:Colors.white,
                      fontSize:11,fontWeight:FontWeight.w800))])),
              ]),
              const SizedBox(height:6),
              Row(children:[
                const Icon(ExpoIcons.location_on_outlined,size:14,
                  color:MsColors.muted),
                const SizedBox(width:4),
                Expanded(child:Text('${me['school'] ?? ''}',maxLines:1,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(fontSize:12.5,
                    fontWeight:FontWeight.w800))),
              ]),
              if(rep!=null) Padding(padding:const EdgeInsets.only(top:4),
                child:Row(children:[
                  const Icon(ExpoIcons.person_outline,size:14,
                    color:MsColors.muted),
                  const SizedBox(width:4),
                  Expanded(child:Text('Class rep: ${rep['name'] ?? ''}',
                    maxLines:1,overflow:TextOverflow.ellipsis,
                    style:const TextStyle(color:MsColors.muted,fontSize:12,
                      fontWeight:FontWeight.w600))),
                ])),
            ])),
          const SizedBox(width:10),
          Material(color:MsColors.black,
            borderRadius:BorderRadius.circular(12),
            clipBehavior:Clip.antiAlias,
            child:InkWell(onTap:load,
              child:const Padding(padding:EdgeInsets.symmetric(
                  horizontal:11,vertical:8),
                child:Row(mainAxisSize:MainAxisSize.min,children:[
                  Text('View Class',style:TextStyle(color:Colors.white,
                    fontSize:12,fontWeight:FontWeight.w900)),
                  SizedBox(width:4),
                  Icon(ExpoIcons.chevron_right,color:Colors.white,size:14),
                ])))),
        ]),
        const SizedBox(height:12),
        Row(children:[
          const Icon(ExpoIcons.people_outline,size:17),
          const SizedBox(width:7),
          InkWell(onTap:openMembers,
            borderRadius:BorderRadius.circular(8),
            child:Padding(padding:const EdgeInsets.symmetric(vertical:2),
              child:Text('$members Classmates',
                style:const TextStyle(fontSize:12.5,
                  fontWeight:FontWeight.w800)))),
          if(online!=null) ...[
            const SizedBox(width:18),
            Container(width:8,height:8,decoration:const BoxDecoration(
              color:MsColors.green,shape:BoxShape.circle)),
            const SizedBox(width:6),
            Text('$online Online',style:const TextStyle(fontSize:12.5,
              fontWeight:FontWeight.w800))],
          const Spacer(),
          Container(width:30,height:24,alignment:Alignment.center,
            decoration:BoxDecoration(borderRadius:BorderRadius.circular(9),
              border:Border.all(
                color:dark?const Color(0xFF2A2A2A):MsColors.line)),
            child:const Icon(ExpoIcons.more_horiz,size:16,color:MsColors.muted)),
        ]),
        // No class rep yet: any classmate may become rep
        // (POST /api/class/rep; server 409s if one now exists).
        if(community!=null && classRep==null) ...[
          const SizedBox(height:12),
          Material(color:MsColors.black,
            borderRadius:BorderRadius.circular(13),
            clipBehavior:Clip.antiAlias,
            child:InkWell(onTap:claimClassRep,
              child:const SizedBox(height:42,
                child:Row(mainAxisAlignment:MainAxisAlignment.center,
                  children:[
                    Icon(ExpoIcons.person_outline,color:Colors.white,
                      size:16),
                    SizedBox(width:8),
                    Text('Become Class Rep',style:TextStyle(
                      color:Colors.white,fontSize:13.5,
                      fontWeight:FontWeight.w900)),
                  ])))),
        ],
      ]));
  }

  Widget scopedComposer(Map<String,dynamic> me){
    final school=widget.scope=='school';
    final dark=Theme.of(context).brightness==Brightness.dark;
    final fieldBg=dark?const Color(0xFF1E1E1E):MsColors.grey;
    return MsCard(padding:const EdgeInsets.all(12),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          MsAvatar(name:ApiClient.instance.myName,
            imageUrl:ApiClient.instance.userMedia(me,'avatar'),radius:19),
          const SizedBox(width:8),
          Expanded(child:InkWell(onTap:()=>openCreate(),
            borderRadius:BorderRadius.circular(12),
            child:Container(
              padding:const EdgeInsets.symmetric(horizontal:12,vertical:10),
              decoration:BoxDecoration(color:fieldBg,
                borderRadius:BorderRadius.circular(12)),
              child:Row(children:[
                Expanded(child:Text(
                  school?'Share with your school':'Share with your class...',
                  maxLines:1,overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:MsColors.muted,fontSize:13,
                    fontWeight:FontWeight.w600))),
                if(!school) ...[
                  const Icon(ExpoIcons.image_outlined,size:18,
                    color:MsColors.muted),
                  const SizedBox(width:10),
                  const Icon(ExpoIcons.add_circle_outline,size:18,
                    color:MsColors.muted),
                ],
              ])))),
          if(school) IconButton(onPressed:()=>openCreate(),
            icon:const Icon(ExpoIcons.image_outlined,size:20))
          else ...[
            const SizedBox(width:10),
            Material(color:MsColors.black,shape:const CircleBorder(),
              child:IconButton(onPressed:()=>openCreate(),
                icon:const Icon(ExpoIcons.send,size:16,color:Colors.white))),
          ],
        ]),
        const SizedBox(height:10),
        // Exact composer types, shared constants with Create Post.
        // School: Announcement, News updates, Event, Activity.
        // Class: Announcement, Assignment, Lesson update,
        // Study material. Exact prefixes ride in the text.
        if(school) Wrap(spacing:7,runSpacing:7,children:[
          for(var i=0;i<schoolComposerTypes.length;i++)
            typeChip(schoolComposerTypes[i].$2,
              const [ExpoIcons.campaign_outlined,
                ExpoIcons.newspaper_outlined,ExpoIcons.event_outlined,
                ExpoIcons.groups_outlined][i],
              const [Color(0xFFFFF0B8),Color(0xFFFFF6D6),
                Color(0xFFFFE0DE),Color(0xFFDDF3E4)][i],
              const [MsColors.black,Color(0xFFB8860B),MsColors.red,
                Color(0xFF15803D)][i],
              schoolComposerTypes[i].$1,schoolComposerTypes[i].$3),
        ]) else Row(children:[
          for(var i=0;i<classComposerTypes.length;i++)
            Expanded(child:Padding(
            padding:const EdgeInsets.symmetric(horizontal:3),
            child:Material(
              color:const [Color(0xFFFFF0B8),Color(0xFFFFE0DE),
                Color(0xFFFFF6D6),Color(0xFFDDF3E4)][i],
              borderRadius:BorderRadius.circular(14),
              clipBehavior:Clip.antiAlias,
              child:InkWell(
                onTap:()=>openCreate(type:classComposerTypes[i].$1,
                  text:classComposerTypes[i].$3),
                child:Padding(padding:const EdgeInsets.symmetric(
                    vertical:9,horizontal:2),
                  child:Column(children:[
                    Icon(const [ExpoIcons.campaign_outlined,
                      ExpoIcons.assignment_outlined,
                      ExpoIcons.menu_book_outlined,
                      ExpoIcons.layers_outlined][i],
                      size:20,color:MsColors.black),
                    const SizedBox(height:6),
                    FittedBox(fit:BoxFit.scaleDown,
                      child:Text(classComposerTypes[i].$2,
                        textAlign:TextAlign.center,maxLines:1,
                        softWrap:false,
                        style:const TextStyle(fontSize:10,height:1.15,
                          fontWeight:FontWeight.w800,
                          color:MsColors.black))),
                  ])))))),
        ]),
      ]));
  }

  /// Compact story face: photo when present, otherwise initials at
  /// approved scale (smaller than the general avatar initials).
  Widget storyAvatar(String name,String? imageUrl,double size,{Color? ring}){
    final url=ApiClient.instance.mediaUrl(imageUrl);
    final parts=name.trim().split(RegExp(r'\s+'))
      .where((e)=>e.isNotEmpty).toList();
    final initials=parts.isEmpty?'M'
      :parts.take(2).map((e)=>e[0].toUpperCase()).join();
    const tints=[Color(0xFFFFF0C2),Color(0xFFFFE3E3),
      Color(0xFFDFF5E6),Color(0xFFFFEAD1)];
    // Disk-cache-once face at the one canonical URL: an
    // animated profile picture shrinks way down with Data
    // Saver OFF and is a still picture with it ON, and a
    // video picture loops muted or holds its still frame.
    final face=Container(width:size,height:size,alignment:Alignment.center,
      decoration:BoxDecoration(shape:BoxShape.circle,
        color:tints[name.length%tints.length]),
      child:url.isEmpty?Text(initials,style:TextStyle(
        color:MsColors.black,fontSize:size*0.30,
        fontWeight:FontWeight.w800,letterSpacing:-0.3))
        : ClipOval(child:isVideoMediaUrl(url)
          ? SizedBox(width:size,height:size,
              child:MsLoopingVideo(key:ValueKey(url),url:url))
          : MsCachedImage(url:url,width:size,height:size,
              fit:BoxFit.cover,decodeWidth:(size*3).round(),
              animatedDecodeWidth:(size*2).round()
                  .clamp(96,kAnimatedAvatarDecodeWidth),
              shrinkAnimated:true,stillWhenDataSaver:true,
              errorBuilder:()=>Center(child:Text(initials,
                style:TextStyle(color:MsColors.black,
                  fontSize:size*0.30,fontWeight:FontWeight.w800,
                  letterSpacing:-0.3))))));
    if(ring==null) return face;
    return Container(padding:const EdgeInsets.all(2),
      decoration:BoxDecoration(shape:BoxShape.circle,
        border:Border.all(color:ring,width:2.4)),
      child:face);
  }

  /// Approved Home stories row: Your Story with the grey plus badge,
  /// then photo rings in yellow / red / green with first names.
  Widget storiesRow(Map<String,dynamic> me){
    const rings=[MsColors.yellow,MsColors.red,MsColors.green];
    return SizedBox(height:78,child:ListView.separated(
      scrollDirection:Axis.horizontal,
      itemCount:stories.length+1,
      separatorBuilder:(_,__)=>const SizedBox(width:8),
      itemBuilder:(_,rawIndex){
        if(rawIndex==0){
          return GestureDetector(
            // Correction 8: Your Story opens Create Story (media
            // only), never the Create Post screen.
            onTap:() async {
              final done=await Navigator.push(context,MaterialPageRoute(
                builder:(_)=>const CreateStoryScreen()));
              if(done==true) load(silent:true);
            },
            child:Column(children:[
              Stack(children:[
                storyAvatar(ApiClient.instance.myName,ApiClient.instance.userMedia(me,'avatar'),52),
                // Approved grey plus badge, bottom-right of Your Story.
                Positioned(right:0,bottom:1,child:Container(
                  width:18,height:18,alignment:Alignment.center,
                  decoration:BoxDecoration(color:const Color(0xFFB9B9B9),
                    shape:BoxShape.circle,
                    border:Border.all(color:Colors.white,width:2)),
                  child:const Icon(ExpoIcons.add,size:12,color:Colors.white))),
              ]),
              const SizedBox(height:5),
              const SizedBox(width:60,child:FittedBox(fit:BoxFit.scaleDown,
                child:Text('Your Story',textAlign:TextAlign.center,maxLines:1,
                style:TextStyle(fontSize:11,fontWeight:FontWeight.w700)))),
            ]));
        }
        final i=rawIndex-1;
        final s=Map<String,dynamic>.from(stories[i] as Map);
        final a=Map<String,dynamic>.from((s['author'] as Map?) ?? {});
        return GestureDetector(onTap:(){
          Navigator.push(context,MaterialPageRoute(builder:(_)=>StoryViewerScreen(
            stories:stories.map((e)=>Map<String,dynamic>.from(e as Map)).toList(),
            initialIndex:i)));
        },child:Column(children:[
          storyAvatar('${a['name'] ?? 'S'}',ApiClient.instance.userMedia(a,'avatar'),48,ring:rings[i%3]),
          const SizedBox(height:5),
          SizedBox(width:56,child:Text(
            '${a['name'] ?? ''}'.trim().split(' ').first,
            maxLines:1,overflow:TextOverflow.ellipsis,
            textAlign:TextAlign.center,
            style:const TextStyle(fontSize:11,fontWeight:FontWeight.w700))),
        ]));
      }));
  }

  /// Mon-Fri timetable. Everyone views; only the class rep sees
  /// Add/Edit, saving a whole day through the bulk endpoint
  /// POST /api/class/timetable/bulk {day, items:[{period,
  /// subject, teacher}]} (server also enforces rep-only).
  Widget timetableCard(){
    const bars=[MsColors.yellow,MsColors.red,MsColors.green];
    const tints=[Color(0xFFFFF0B8),Color(0xFFFFE0DE),Color(0xFFDDF3E4)];
    const icons=[ExpoIcons.calculate_outlined,ExpoIcons.menu_book_outlined,
      ExpoIcons.eco_outlined];
    final dark=Theme.of(context).brightness==Brightness.dark;
    final dayItems=timetableForDay(timetable,ttDay);
    return MsCard(padding:const EdgeInsets.all(13),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Expanded(child:Column(
            crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('Timetable',style:TextStyle(fontSize:17,
                fontWeight:FontWeight.w900,letterSpacing:-0.4)),
              SizedBox(height:2),
              Text('Monday to Friday',
                style:TextStyle(color:MsColors.muted,fontSize:11.5,
                  fontWeight:FontWeight.w600)),
            ])),
          if(isClassRep) Material(color:MsColors.black,
            borderRadius:BorderRadius.circular(10),
            clipBehavior:Clip.antiAlias,
            child:InkWell(onTap:()=>editTimetableDay(ttDay),
              child:Padding(padding:const EdgeInsets.symmetric(
                  horizontal:10,vertical:7),
                child:Row(mainAxisSize:MainAxisSize.min,children:[
                  const Icon(ExpoIcons.edit_outlined,size:13,
                    color:Colors.white),
                  const SizedBox(width:6),
                  Text(dayItems.isEmpty?'Add':'Edit',
                    style:const TextStyle(fontSize:11.5,
                      fontWeight:FontWeight.w800,color:Colors.white)),
                ])))),
        ]),
        const SizedBox(height:10),
        Row(children:[
          for(final day in timetableDays) Expanded(child:Padding(
            padding:const EdgeInsets.symmetric(horizontal:2),
            child:Material(
              color:day==ttDay?MsColors.black
                :(dark?const Color(0xFF1E1E1E):MsColors.grey),
              borderRadius:BorderRadius.circular(10),
              clipBehavior:Clip.antiAlias,
              child:InkWell(onTap:()=>setState(()=>ttDay=day),
                child:Padding(padding:const EdgeInsets.symmetric(
                    vertical:7),
                  child:Text(day.substring(0,3),
                    textAlign:TextAlign.center,
                    style:TextStyle(fontSize:11.5,
                      fontWeight:FontWeight.w900,
                      color:day==ttDay?Colors.white:MsColors.muted))))))),
        ]),
        const SizedBox(height:6),
        if(dayItems.isEmpty) Padding(
          padding:const EdgeInsets.symmetric(vertical:10),
          child:Text(isClassRep
              ? 'No lessons for $ttDay yet. Tap Add to set them.'
              : classRep==null
                ? 'No lessons for $ttDay yet.'
                : 'No lessons for $ttDay yet. Your class rep '
                  '(${classRep!['name'] ?? ''}) adds them.',
            style:const TextStyle(color:MsColors.muted,fontSize:12.5,
              fontWeight:FontWeight.w600))),
        for(var i=0;i<dayItems.length;i++) Builder(builder:(_){
          final t=dayItems[i];
          final period='${t['period'] ?? ''}'.trim();
          return Column(children:[
            if(i>0) Divider(height:1,thickness:1,indent:14,
              color:dark?const Color(0xFF2A2A2A):MsColors.line),
            Padding(padding:const EdgeInsets.symmetric(vertical:8),
              child:Row(children:[
                Container(width:4,height:42,decoration:BoxDecoration(
                  color:bars[i%3],borderRadius:BorderRadius.circular(3))),
                const SizedBox(width:11),
                Container(width:50,padding:const EdgeInsets.symmetric(
                    vertical:6,horizontal:2),
                  decoration:BoxDecoration(
                    color:dark?const Color(0xFF1E1E1E):MsColors.grey,
                    borderRadius:BorderRadius.circular(10)),
                  child:Text(period.isNotEmpty?period:'Period ${i+1}',
                    textAlign:TextAlign.center,maxLines:2,
                    style:const TextStyle(fontWeight:FontWeight.w900,
                      fontSize:11.5,height:1.2))),
                const SizedBox(width:12),
                Expanded(child:Column(
                  crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text('${t['subject'] ?? ''}',maxLines:1,
                      overflow:TextOverflow.ellipsis,
                      style:const TextStyle(fontSize:14,
                        fontWeight:FontWeight.w900,letterSpacing:-0.2)),
                    if('${t['teacher'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height:1),
                      Text('${t['teacher']}',maxLines:1,
                        overflow:TextOverflow.ellipsis,
                        style:const TextStyle(color:MsColors.muted,
                          fontSize:11.5,fontWeight:FontWeight.w600)),
                    ],
                  ])),
                Container(width:36,height:36,alignment:Alignment.center,
                  decoration:BoxDecoration(color:tints[i%3],
                    shape:BoxShape.circle),
                  child:Icon(icons[i%3],size:18,color:MsColors.black)),
              ])),
          ]);
        }),
      ]));
  }

  /// Rep-only day editor: period / subject / teacher rows saved
  /// in one bulk call. Removing a row here removes it on save
  /// (bulk replaces the whole day server-side).
  Future<void> editTimetableDay(String day) async {
    final existing=timetableForDay(timetable,day);
    final rows=<({TextEditingController period,
        TextEditingController subject,
        TextEditingController teacher})>[
      for(final t in existing)
        (period:TextEditingController(text:'${t['period'] ?? ''}'),
         subject:TextEditingController(text:'${t['subject'] ?? ''}'),
         teacher:TextEditingController(text:'${t['teacher'] ?? ''}')),
      if(existing.isEmpty)
        (period:TextEditingController(),
         subject:TextEditingController(),
         teacher:TextEditingController()),
    ];
    final saved=await showModalBottomSheet<bool>(context:context,
      showDragHandle:true,isScrollControlled:true,
      builder:(sheet)=>StatefulBuilder(builder:(sheet,setSheet)=>
        SafeArea(child:Padding(
          padding:EdgeInsets.fromLTRB(16,2,16,
            16+MediaQuery.of(sheet).viewInsets.bottom),
          child:Column(mainAxisSize:MainAxisSize.min,
            crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('$day timetable',style:const TextStyle(fontSize:17,
              fontWeight:FontWeight.w900)),
            const SizedBox(height:3),
            const Text('Only you, the class rep, can edit this.',
              style:TextStyle(color:MsColors.muted,fontSize:12.5)),
            const SizedBox(height:12),
            ConstrainedBox(constraints:const BoxConstraints(maxHeight:380),
              child:ListView.builder(shrinkWrap:true,
                itemCount:rows.length,
                itemBuilder:(_,i)=>Padding(
                  padding:const EdgeInsets.only(bottom:8),
                  child:Row(children:[
                    SizedBox(width:76,child:TextField(
                      controller:rows[i].period,
                      decoration:const InputDecoration(
                        hintText:'Period',isDense:true))),
                    const SizedBox(width:8),
                    Expanded(child:TextField(
                      controller:rows[i].subject,
                      decoration:const InputDecoration(
                        hintText:'Subject',isDense:true))),
                    const SizedBox(width:8),
                    Expanded(child:TextField(
                      controller:rows[i].teacher,
                      decoration:const InputDecoration(
                        hintText:'Teacher',isDense:true))),
                    IconButton(
                      icon:const Icon(ExpoIcons.close,size:18,
                        color:MsColors.muted),
                      onPressed:rows.length<=1?null:()=>
                        setSheet(()=>rows.removeAt(i))),
                  ])))),
            if(rows.length<15) TextButton.icon(
              onPressed:()=>setSheet(()=>rows.add(
                (period:TextEditingController(),
                 subject:TextEditingController(),
                 teacher:TextEditingController()))),
              icon:const Icon(ExpoIcons.add,size:16),
              label:const Text('Add subject')),
            const SizedBox(height:8),
            SizedBox(width:double.infinity,height:46,
              child:FilledButton(
                style:FilledButton.styleFrom(
                  backgroundColor:MsColors.black,
                  foregroundColor:Colors.white,
                  shape:RoundedRectangleBorder(
                    borderRadius:BorderRadius.circular(14))),
                onPressed:() async {
                  final items=[for(final r in rows)
                    if(r.subject.text.trim().isNotEmpty)
                      {'period':r.period.text.trim(),
                       'subject':r.subject.text.trim(),
                       'teacher':r.teacher.text.trim()}];
                  if(items.isEmpty){
                    snack(sheet,'Add at least one subject.'); return;
                  }
                  try {
                    await ApiClient.instance.postJson(
                      '/api/class/timetable/bulk',
                      {'day':day,'items':items});
                    if(sheet.mounted) Navigator.pop(sheet,true);
                  } catch(e){ if(sheet.mounted) snack(sheet,'$e'); }
                },
                child:Text('Save $day timetable',
                  style:const TextStyle(fontWeight:FontWeight.w900)))),
          ])))));
    for(final r in rows){
      r.period.dispose(); r.subject.dispose(); r.teacher.dispose();
    }
    if(saved==true && mounted){
      snack(context,'$day timetable saved.');
      await load(silent:true);
    }
  }

  Widget assignmentCard(){
    final assignments=posts.where(
      (e)=>'${(e as Map)['type'] ?? ''}'=='Assignment').toList();
    if(assignments.isEmpty) return const SizedBox.shrink();
    final a=Map<String,dynamic>.from(assignments.first as Map);
    return Padding(padding:const EdgeInsets.only(bottom:12),
      child:MsCard(padding:const EdgeInsets.all(13),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Container(width:40,height:40,alignment:Alignment.center,
              decoration:BoxDecoration(color:const Color(0xFFFFE0DE),
                borderRadius:BorderRadius.circular(13)),
              child:const Icon(ExpoIcons.description_outlined,
                color:MsColors.red,size:20)),
            const SizedBox(width:12),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
              children:[
                const Text('Assignment',style:TextStyle(fontSize:15,
                  fontWeight:FontWeight.w900,letterSpacing:-0.3)),
                const SizedBox(height:2),
                Text('${a['text'] ?? ''}',maxLines:2,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:MsColors.muted,fontSize:12,
                    height:1.35,fontWeight:FontWeight.w600)),
              ])),
            const Icon(ExpoIcons.more_vert,color:MsColors.red,size:18),
          ]),
          const SizedBox(height:11),
          Material(color:MsColors.black,borderRadius:BorderRadius.circular(13),
            clipBehavior:Clip.antiAlias,
            child:InkWell(onTap:load,
              child:const SizedBox(height:44,
                child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                  Text('View Assignment',style:TextStyle(color:Colors.white,
                    fontSize:13.5,fontWeight:FontWeight.w900)),
                  SizedBox(width:8),
                  Icon(ExpoIcons.arrow_forward,color:Colors.white,size:15),
                ])))),
        ])));
  }

  @override Widget build(BuildContext c){
    if (loading||error!=null) return Scaffold(body:SafeArea(
      child:Center(child:LoadState(loading:loading,error:error,onRetry:load))));
    final me=ApiClient.instance.user ?? {};
    return Stack(children:[
      // Pull-to-refresh is explicit: adopt the server sequence
      // (current epoch draw), never merge over the old order.
      RefreshIndicator(onRefresh:()=>load(pullRefresh:true),color:MsColors.black,
      child:ListView(controller:_scroll,
        padding:const EdgeInsets.fromLTRB(12,6,12,96),children:[
        if(widget.scope=='school') ...[
          schoolHeader(me),const SizedBox(height:12),scopedComposer(me),
          const SizedBox(height:12)],
        if(widget.scope=='class') ...[
          classHeader(me),const SizedBox(height:12)],
        if (widget.scope=='home') ...[
          storiesRow(me),const SizedBox(height:12)],
        if (widget.scope=='class') ...[
          timetableCard(),const SizedBox(height:12)],
        if(widget.scope=='class') ...[
          assignmentCard(),
          scopedComposer(me),
          const SizedBox(height:14),
          Row(children:[
            const Expanded(child:Text('Class Posts',
              style:TextStyle(fontSize:17,fontWeight:FontWeight.w900,
                letterSpacing:-0.4))),
            InkWell(onTap:load,borderRadius:BorderRadius.circular(8),
              child:const Padding(padding:EdgeInsets.symmetric(
                  horizontal:4,vertical:4),
                child:Row(mainAxisSize:MainAxisSize.min,children:[
                  Text('See All',style:TextStyle(fontSize:12,
                    fontWeight:FontWeight.w800)),
                  SizedBox(width:2),
                  Icon(ExpoIcons.chevron_right,size:14),
                ]))),
          ]),
          const SizedBox(height:12),
        ],
        if (posts.isEmpty) ...[
          MsCard(padding:const EdgeInsets.symmetric(
              horizontal:14,vertical:16),
            child:Column(children:[
              const Icon(ExpoIcons.auto_stories_outlined,size:26,
                color:MsColors.muted),
              const SizedBox(height:8),
              const Text('No posts here yet. Create the first post.',
                textAlign:TextAlign.center,
                style:TextStyle(color:MsColors.muted,fontSize:13,
                  fontWeight:FontWeight.w600)),
              const SizedBox(height:6),
              TextButton(onPressed:load,child:const Text('Try again')),
            ])),
          const SizedBox(height:12),
        ],
        // Promote + Advertisement cards in Home, School and Class
        // alike (PWA Home pattern): after the 2nd post, then every
        // 4th, Promote rotating in sequence then Advertisement.
        // Short feeds still get one slot at the end.
        for (var i=0;i<posts.length;i++) ...[
          PostCard(key:ValueKey('post-${(posts[i] as Map)['id']}'),
            post:Map<String,dynamic>.from(posts[i] as Map),
            onChanged:()=>load(silent:true),scope:widget.scope),
          const SizedBox(height:12),
          if (feedSlotAfter(i)) ...[
            if (promotedForSlot(promoted,
                [for(var j=0;j<i;j++) if(feedSlotAfter(j)) j].length)
                !=null) ...[
              PromotedCard(
                key:ValueKey('promo-${promotedForSlot(promoted,
                  [for(var j=0;j<i;j++) if(feedSlotAfter(j)) j].length)!['promo_id']}'),
                promo:promotedForSlot(promoted,
                  [for(var j=0;j<i;j++) if(feedSlotAfter(j)) j].length)!,
                scope:widget.scope),
              const SizedBox(height:12)],
            const SponsoredCard(),const SizedBox(height:12)],
        ],
        if (posts.length<2) ...[
          if (promotedForSlot(promoted,0)!=null) ...[
            PromotedCard(
              key:ValueKey('promo-${promotedForSlot(promoted,0)!['promo_id']}'),
              promo:promotedForSlot(promoted,0)!,
              scope:widget.scope),
            const SizedBox(height:12)],
          const SponsoredCard()],
      ])),
      // Correction 8 Home bubble: round Create Post button floating
      // bottom-right, above the bottom navigation (circled by
      // Zenas), opens Create Post. Home only; School/Class keep
      // their scoped composer, Story stays media-only above.
      if(widget.scope=='home') Positioned(right:16,bottom:18,
        child:Semantics(button:true,label:'Create post',
          child:Material(color:MsColors.black,shape:const CircleBorder(),
            elevation:6,shadowColor:const Color(0x55000000),
            child:InkWell(customBorder:const CircleBorder(),
              onTap:()=>openCreate(),
              child:const SizedBox(width:58,height:58,
                child:Icon(ExpoIcons.add,size:30,color:MsColors.yellow)))))),
    ]);
  }
}


/// Promote card from GET /api/promoted, rotating through active
/// promotions in Home, School and Class feeds. Internal promos
/// show the promoted post with Like/Comment/Share; external
/// promos show the business creative. Actions follow the promo
/// purpose exactly like the PWA promotedCardHTML, and every
/// view/action reports /api/promote/event.
class PromotedCard extends StatefulWidget {
  final Map<String,dynamic> promo;
  final String scope;
  const PromotedCard({super.key,required this.promo,
    this.scope='home'});
  @override State<PromotedCard> createState()=>_PromotedCardState();
}
class _PromotedCardState extends State<PromotedCard> {
  static final _viewed=<String>{};
  bool liked=false;
  Map<String,dynamic> get pr=>widget.promo;
  bool get internal=>'${pr['kind'] ?? ''}'=='internal';
  String get purpose=>'${pr['purpose'] ?? 'visibility'}';
  @override void initState(){super.initState();event('view');}
  void event(String kind){
    final id='${pr['promo_id'] ?? ''}';
    if(id.isEmpty) return;
    if(kind=='view' && !_viewed.add(id)) return;
    ApiClient.instance.postJson('/api/promote/event',
      {'promo_id':id,'event':kind}).catchError((_)=>null);
  }
  Map<String,dynamic> get postMap=>{'id':pr['post_id'],
    'text':pr['text'],'image':pr['image'],'type':'Promoted',
    'author':{'id':pr['author_id'],'name':pr['name'],
      'avatar':ApiClient.instance.userMedia(pr,'avatar'),'school':pr['school'],
      'class_level':pr['class_level']}};
  Future<void> openLink(String url) async {
    final uri=Uri.tryParse(url);
    if(uri!=null && (uri.scheme=='https' || uri.scheme=='http')){
      await launchUrl(uri,mode:LaunchMode.externalApplication);
    } else if(mounted) snack(context,'Link is opening soon.');
  }
  Widget actionBtn(IconData icon,String label,VoidCallback onTap)=>
    Expanded(child:InkWell(onTap:onTap,
      child:Padding(padding:const EdgeInsets.symmetric(vertical:8),
        child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
          Icon(icon,size:18),const SizedBox(width:6),
          Text(label,style:const TextStyle(fontSize:12.5,
            fontWeight:FontWeight.w800)),
        ]))));
  Widget? actionRow(BuildContext c){
    final dark=Theme.of(c).brightness==Brightness.dark;
    Widget row(List<Widget> children)=>Column(children:[
      const SizedBox(height:9),
      Divider(height:1,thickness:1,
        color:dark?const Color(0xFF2A2A2A):MsColors.line),
      Row(children:children)]);
    if(internal && purpose=='like'){
      return row([
        actionBtn(liked?ExpoIcons.favorite:ExpoIcons.favorite_border,
          'Like',() async {
            event('like');
            setState(()=>liked=!liked);
            try{ await ApiClient.instance.postJson(
              '/api/posts/${pr['post_id']}/react',{'reaction':'love'});
            }catch(e){ if(mounted){ setState(()=>liked=!liked);
              snack(context,'$e'); } }
          }),
        actionBtn(ExpoIcons.mode_comment_outlined,'Comment',(){
          event('comment');
          Navigator.push(c,MaterialPageRoute(builder:(_)=>
            CommentsScreen(postId:'${pr['post_id']}',post:postMap)));
        }),
        actionBtn(ExpoIcons.share_outlined,'Share',(){
          event('share'); showPostShareSheet(c,postMap);
        }),
      ]);
    }
    if(purpose=='visit' || purpose=='click'){
      final label=purpose=='click'?'Click':'Visit';
      return row([actionBtn(ExpoIcons.campaign_outlined,label,(){
        event(purpose);
        final link='${pr['link_url'] ?? ''}';
        if(link.isNotEmpty) openLink(link);
        else if(internal) openUserProfile(c,
          {'id':pr['author_id'],'name':pr['name'],
           'avatar':ApiClient.instance.userMedia(pr,'avatar')});
      })]);
    }
    if(internal && purpose=='add_friend' &&
        '${pr['author_id'] ?? ''}'!=ApiClient.instance.myId){
      return row([actionBtn(ExpoIcons.person_add_outlined,
        'Add friend',() async {
          event('add_friend');
          try{ await ApiClient.instance.postJson('/api/friends/request',
              {'userId':pr['author_id']});
            if(mounted) snack(context,'Friend request sent.');
          }catch(e){ if(mounted) snack(context,'$e'); }
        })]);
    }
    if(purpose=='message'){
      return row([actionBtn(ExpoIcons.chat_bubble_outline,'Message',(){
        event('message');
        if(internal){
          openUserProfile(c,{'id':pr['author_id'],'name':pr['name'],
            'avatar':ApiClient.instance.userMedia(pr,'avatar')});
        } else {
          final wa='${pr['whatsapp'] ?? ''}'
            .replaceAll(RegExp(r'[^0-9]'),'');
          if(wa.isNotEmpty) openLink('https://wa.me/$wa');
        }
      })]);
    }
    if(!internal && purpose=='like'){
      return row([
        actionBtn(liked?ExpoIcons.favorite:ExpoIcons.favorite_border,
          'Like',(){ event('like'); setState(()=>liked=!liked); }),
        actionBtn(ExpoIcons.share_outlined,'Share',() async {
          event('share');
          final link='${pr['link_url'] ?? ''}';
          copyText(c,'${pr['business'] ?? 'Promote'} - '
            '${pr['promo_text'] ?? 'See this advert on MiddleSchools.'}'
            '${link.isEmpty?'':' $link'}');
        }),
      ]);
    }
    return null;
  }
  @override Widget build(BuildContext c){
    final media=ApiClient.instance
      .mediaUrl(pr['creative'] ?? pr['image']);
    final actions=actionRow(c);
    return MsCard(padding:const EdgeInsets.fromLTRB(14,11,14,4),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          // Advert profile picture: bundled logo, always
          // displays, zero student data (the network avatar
          // was blank on Lite, same fix as SponsoredCard).
          ClipOval(child:Image.asset('assets/icon/icon-512.png',
            width:36,height:36,fit:BoxFit.cover,cacheWidth:108)),
          const SizedBox(width:9),
          Expanded(child:Column(
            crossAxisAlignment:CrossAxisAlignment.start,children:[
            const VerifiedName(name:'Promote',size:14.5,
              badge:true,pink:true),
            const Text('Admin - Sponsored',style:TextStyle(
              color:MsColors.muted,fontSize:11.5,
              fontWeight:FontWeight.w600)),
          ])),
          Container(padding:const EdgeInsets.symmetric(
              horizontal:8,vertical:3),
            decoration:BoxDecoration(color:MsColors.grey,
              borderRadius:BorderRadius.circular(7)),
            child:const Text('Promoted',style:TextStyle(fontSize:10.5,
              fontWeight:FontWeight.w800,color:MsColors.black))),
        ]),
        const SizedBox(height:9),
        if(internal) ...[
          InkWell(
            onTap:()=>openUserProfile(c,{'id':pr['author_id'],
              'name':pr['name'],'avatar':ApiClient.instance.userMedia(pr,'avatar'),
              'school':pr['school'],
              'class_level':pr['class_level']}),
            child:Row(children:[
              MsAvatar(name:'${pr['name'] ?? 'Student'}',
                imageUrl:ApiClient.instance.userMedia(pr,'avatar'),radius:15),
              const SizedBox(width:8),
              Expanded(child:Column(
                crossAxisAlignment:CrossAxisAlignment.start,children:[
                VerifiedName(name:'${pr['name'] ?? 'Student'}',
                  size:13.5,badge:hasVerifiedBadge(
                    {'name':pr['name']}),
                  pink:isPinkBadge('${pr['name'] ?? ''}')),
                Text('${pr['class_level'] ?? ''} - ${pr['school'] ?? ''}',
                  maxLines:1,overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:MsColors.muted,
                    fontSize:11,fontWeight:FontWeight.w600)),
              ])),
            ])),
          if('${pr['text'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height:8),
            Text('${pr['text']}',style:const TextStyle(fontSize:13.5,
              height:1.38,fontWeight:FontWeight.w600))],
        ] else ...[
          if('${pr['business'] ?? ''}'.isNotEmpty)
            Text('${pr['business']}',style:const TextStyle(
              fontSize:14.5,fontWeight:FontWeight.w900)),
          if('${pr['promo_text'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height:3),
            Text('${pr['promo_text']}',style:const TextStyle(
              fontSize:13.5,height:1.38,fontWeight:FontWeight.w600))],
        ],
        if(media.isNotEmpty) ...[const SizedBox(height:9),
          ClipRRect(borderRadius:BorderRadius.circular(14),
            // Advert media shrinks way down (item 10): an
            // animated advert decodes at 360 wide with Data
            // Saver OFF and is a still picture with it ON;
            // an advert video uses the 360p-class rendition
            // and poster plus tap under Data Saver.
            child:isVideoMediaUrl(media)
              ? PostVideo(url:media,advert:true)
              : MsCachedImage(url:media,
                  fit:BoxFit.contain,width:double.infinity,
                  decodeWidth:720,
                  animatedDecodeWidth:kAnimatedAdvertDecodeWidth,
                  shrinkAnimated:true,stillWhenDataSaver:true,
                  // Advert banner must display: bundled artwork
                  // fallback, never a blank gap, zero extra data.
                  errorBuilder:()=>Image.asset(
                    'assets/art/promote-visibility.png',
                    fit:BoxFit.contain,width:double.infinity,
                    cacheWidth:720)))],
        if(actions!=null) actions else const SizedBox(height:8),
      ]));
  }
}

/// Approved Advertisement Sponsored card (ui-approved/home):
/// Advertisement pill + Sponsored, Back-to-School Essentials,
/// black Learn More pill, yellow school-supplies artwork.
/// The Smart Link opens only from that Learn More tap - never a
/// popup, never auto-opened.
class SponsoredCard extends StatefulWidget {
  const SponsoredCard({super.key});
  @override State<SponsoredCard> createState()=>_SponsoredCardState();
}
class _SponsoredCardState extends State<SponsoredCard> {
  // Adsterra Smart Link, opened only from Learn More inside this card.
  String smartLink='https://full-measure.org/4/4162804160d7424f0df76e48c546cc29';
  // Lite: every Sponsored card used to fetch /api/ad/like itself,
  // so one feed scroll fired the same request again and again.
  // One shared fetch per app session for all cards, scopes alike.
  static Future<String?>? _sharedLink;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    _sharedLink ??= () async {
      try{ final r=await ApiClient.instance.getJson('/api/ad/like');
        final backendLink='${(r as Map)['smartLink'] ?? r['smart_link'] ?? ''}';
        return backendLink.startsWith('https://') ? backendLink : null;
      }catch(_){ _sharedLink=null; return null; }
    }();
    final link=await _sharedLink;
    if(link!=null && mounted) setState(()=>smartLink=link);
  }
  Future<void> openSmartLink() async {
    // Smart Link only from this card tap, never popup/auto.
    final uri=Uri.tryParse(smartLink);
    if(uri!=null && uri.scheme=='https'){
      await launchUrl(uri,mode:LaunchMode.externalApplication);
    } else if(mounted) {
      snack(context,'Advertisement link is opening soon.');
    }
  }
  @override Widget build(BuildContext c){
    final dark=Theme.of(c).brightness==Brightness.dark;
    return MsCard(padding:const EdgeInsets.fromLTRB(14,11,14,12),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          // Advert profile picture: bundled logo, always displays,
          // zero student data (network avatar was blank on Lite).
          ClipOval(child:Image.asset('assets/icon/icon-512.png',
            width:36,height:36,fit:BoxFit.cover,cacheWidth:108)),
          const SizedBox(width:9),
          Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
            decoration:BoxDecoration(
              color:dark?const Color(0xFF1E1E1E):MsColors.grey,
              borderRadius:BorderRadius.circular(7)),
            child:const Text('Advertisement',style:TextStyle(fontSize:10.5,
              fontWeight:FontWeight.w800))),
          const SizedBox(width:8),
          const Text('Sponsored',style:TextStyle(color:MsColors.muted,
            fontSize:11.5,fontWeight:FontWeight.w600)),
          const Spacer(),
          const Icon(ExpoIcons.more_horiz,color:MsColors.muted,size:18),
        ]),
        const SizedBox(height:10),
        Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
            children:[
              const Text('Back-to-School\nEssentials',
                style:TextStyle(fontSize:18.5,height:1.08,
                  fontWeight:FontWeight.w900,letterSpacing:-0.5)),
              const SizedBox(height:5),
              const Text('Notebooks, pens, bags\n& more from \u20A6500.',
                style:TextStyle(color:MsColors.muted,fontSize:12,height:1.35,
                  fontWeight:FontWeight.w600)),
              const SizedBox(height:11),
              Material(color:MsColors.black,
                borderRadius:BorderRadius.circular(999),
                clipBehavior:Clip.antiAlias,
                child:InkWell(onTap:openSmartLink,
                  child:const Padding(padding:EdgeInsets.symmetric(
                      horizontal:14,vertical:8),
                    child:Row(mainAxisSize:MainAxisSize.min,children:[
                      Text('Learn More',style:TextStyle(color:Colors.white,
                        fontSize:12.5,fontWeight:FontWeight.w900)),
                      SizedBox(width:6),
                      Icon(ExpoIcons.arrow_forward,size:14,color:Colors.white),
                    ])))),
            ])),
          const SizedBox(width:12),
          // Yellow blob artwork with school supplies, as approved.
          SizedBox(width:118,height:100,child:Stack(children:[
            Positioned.fill(child:Container(decoration:const BoxDecoration(
              color:MsColors.yellow,
              borderRadius:BorderRadius.only(
                topLeft:Radius.circular(64),topRight:Radius.circular(28),
                bottomLeft:Radius.circular(28),
                bottomRight:Radius.circular(64))))),
            Positioned(right:10,top:8,child:Container(width:28,height:28,
              decoration:const BoxDecoration(color:Color(0xFFFFD968),
                shape:BoxShape.circle))),
            const Positioned(right:10,top:12,child:Text('SCHOOL\nSUPPLIES',
              textAlign:TextAlign.right,
              style:TextStyle(fontSize:7.5,height:1.15,
                fontWeight:FontWeight.w900,color:MsColors.black))),
            const Positioned(left:16,bottom:20,
              child:Icon(ExpoIcons.edit_outlined,size:28,color:MsColors.black)),
            const Positioned(right:22,bottom:26,
              child:Icon(ExpoIcons.backpack_outlined,size:52,
                color:MsColors.black)),
            const Positioned(left:30,bottom:10,
              child:Icon(ExpoIcons.menu_book_outlined,size:26,
                color:MsColors.black)),
          ])),
        ]),
      ]));
  }
}
