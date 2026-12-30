import 'dart:async';
import 'package:flutter/material.dart';
import '../../host/push_calls.dart';
import '../../host/expo_icons.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../chats/chats_screen.dart';
import '../giveaway/giveaway_screen.dart';
import '../menu/menu_screens.dart';
import '../post/post_card.dart';
import '../profile/profile_screen.dart';

/// Correction 9: where a tapped notification goes. Friend
/// requests open the student's profile, calls open that chat
/// conversation, likes/comments/mentions open the post, badge
/// opens Premium, giveaway/event/club open their sections.
/// Mark-read is only sent when something is actually unread:
/// opening Notifications with an empty or all-read list must
/// not write to the server.
bool hasUnreadNotifications(List<dynamic> items) =>
    items.any((e) => e is Map && e['read'] != true);

int unreadNotificationCount(List<dynamic> items) =>
    items.where((e) => e is Map && e['read'] != true).length;

/// Correction 1: Premium profile views arrive as a normal
/// notification of type profile_view. The kind may ride in
/// kind or type, and the viewer in actor/from/user/viewer.
String notificationKind(Map n) =>
    '${n['kind'] ?? n['type'] ?? ''}'.toLowerCase();
bool isProfileViewNotification(Map n) {
  final k = notificationKind(n);
  return k.contains('profile_view') ||
      k.contains('profileview') ||
      k.contains('viewed_profile') ||
      k.contains('profile-view');
}

Map<String, dynamic> notificationActor(Map n) {
  for (final key in const ['actor', 'from', 'user', 'viewer', 'sender']) {
    if (n[key] is Map) {
      return Map<String, dynamic>.from(n[key] as Map);
    }
  }
  return {
    'id': n['actorId'] ??
        n['actor_id'] ??
        n['fromId'] ??
        n['viewerId'] ??
        n['userId'] ??
        '',
    'name': n['actorName'] ?? n['viewerName'] ?? n['name'] ?? '',
    'avatar': n['actorAvatar'] ?? n['viewerAvatar'] ?? '',
  };
}

/// Row text: a profile view always reads "X viewed your
/// profile" with the viewer's real name, even when the
/// server text is empty or generic.
String notificationBodyText(Map n, String actorName) {
  final text = '${n['text'] ?? n['message'] ?? ''}'.trim();
  if (isProfileViewNotification(n)) {
    if (text.toLowerCase().contains('viewed your profile')) {
      return text;
    }
    return actorName.isEmpty
        ? 'Someone viewed your profile'
        : '$actorName viewed your profile';
  }
  return text.isEmpty ? notificationKind(n) : text;
}

/// The exact post a notification points at, in every shape
/// the server sends it: postId (PWA), post_id, or a nested
/// post row. Empty when the notification has no post.
String notificationPostId(Map n) {
  for (final key in const [
    'postId',
    'post_id',
    'targetPostId',
    'target_post_id'
  ]) {
    final v = '${n[key] ?? ''}'.trim();
    if (v.isNotEmpty && v != 'null') return v;
  }
  if (n['post'] is Map) {
    final v = '${(n['post'] as Map)['id'] ?? ''}'.trim();
    if (v.isNotEmpty && v != 'null') return v;
  }
  return '';
}

String notificationClubId(Map n) {
  for (final key in const ['clubId', 'club_id', 'targetClubId']) {
    final v = '${n[key] ?? ''}'.trim();
    if (v.isNotEmpty && v != 'null') return v;
  }
  return '';
}

bool isClubInviteNotification(Map n) =>
    notificationClubId(n).isNotEmpty &&
    (n['clubInviteActionable'] == true ||
        n['club_invite_actionable'] == true ||
        (notificationKind(n) == 'club_invite' &&
            '${n['clubInviteStatus'] ?? ''}' != 'approved' &&
            '${n['clubInviteStatus'] ?? ''}' != 'declined'));

String notificationDestination(String kind, {String? postId, String? actorId}) {
  final k = kind.toLowerCase();
  final hasPost = (postId ?? '').isNotEmpty;
  // Correction 1: tapping a profile view opens the viewer.
  if (k.contains('profile_view') ||
      k.contains('profileview') ||
      k.contains('viewed_profile') ||
      k.contains('profile-view')) {
    return 'profile';
  }
  if (k.contains('call')) return 'chat';
  // A like, comment, reaction or @tag on a post opens that
  // exact post, even when the kind also names a club or a
  // friend. The post screen fetches the post itself.
  if (hasPost &&
      (k.contains('like') ||
          k.contains('reaction') ||
          k.contains('comment') ||
          k.contains('mention') ||
          k.contains('tag'))) return 'post';
  if (k.contains('friend')) return 'profile';
  if (k.contains('badge') || k.contains('premium')) return 'premium';
  if (k.contains('giveaway')) return 'giveaway';
  if (k.contains('event')) return 'events';
  if (k.contains('club')) return 'clubs';
  if (hasPost) return 'post';
  if ((actorId ?? '').isNotEmpty) return 'profile';
  return 'none';
}

/// Real notification settings, opened from the gear on the
/// Notifications screen. Every switch persists on the phone and
/// gates push display through AppSettings.allowsNotification.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  final settings = AppSettings.instance;
  Widget toggle(
          String title, String sub, bool value, void Function(bool) set) =>
      ListTile(
          title: Text(title,
              style:
                  const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5)),
          subtitle: Text(sub,
              style: const TextStyle(color: MsColors.muted, fontSize: 12)),
          trailing: Switch(
              value: value,
              activeThumbColor: Colors.white,
              activeTrackColor: MsColors.green,
              inactiveTrackColor: const Color(0xFFE3E3E0),
              inactiveThumbColor: Colors.white,
              onChanged: (v) async {
                set(v);
                await settings.save();
                PushCalls.syncTokenPrefs();
                if (mounted) setState(() {});
              }));
  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(
          leading: IconButton(
              icon: const Icon(ExpoIcons.arrow_back_ios_new, size: 18),
              onPressed: () => Navigator.maybePop(c)),
          title: const Text('Notification settings',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20))),
      body: ListView(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
          children: [
            MsCard(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  toggle(
                      'Notifications',
                      'Allow MiddleSchools notifications',
                      settings.notifications,
                      (v) => settings.notifications = v),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  toggle(
                      'Messages',
                      'New chat messages',
                      settings.notifyMessages,
                      (v) => settings.notifyMessages = v),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  toggle('Calls', 'Incoming voice and video calls',
                      settings.notifyCalls, (v) => settings.notifyCalls = v),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  toggle(
                      'Friend requests',
                      'Requests and accepted friends',
                      settings.notifyFriendRequests,
                      (v) => settings.notifyFriendRequests = v),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  toggle(
                      'Likes and comments',
                      'Likes, comments and mentions',
                      settings.notifyLikesComments,
                      (v) => settings.notifyLikesComments = v),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  toggle('School', 'Events, announcements and giveaway',
                      settings.notifySchool, (v) => settings.notifySchool = v),
                ])),
          ]));
}

/// Approved Notifications UI, unchanged: logo header, filter chips
/// All Likes Comments Friends School, pale yellow unread cards with
/// avatar plus kind badge, red unread dot, Accept/Decline on friend
/// requests, caught-up footer, bottom Home School Class Chats
/// Profile. Data is the real /api/notifications feed.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<dynamic> items = [];
  bool loading = true;
  String? error;
  String filter = 'All';
  String query = '';
  bool searching = false;
  StreamSubscription<Map<String, dynamic>>? _pushSub;
  bool _syncing = false;
  static const filters = ['All', 'Likes', 'Comments', 'Friends', 'School'];
  @override
  void initState() {
    super.initState();
    load();
    // Realtime/FCM: a notifications or friends flip refreshes
    // the open list silently. No polling, no spinner blink.
    _pushSub = PushCalls.events.stream.listen((d) {
      final domain = d['domain'];
      if (domain is String) {
        if (domain == 'notifications' || domain == 'friends')
          load(silent: true);
        return;
      }
      final kind = '${d['kind'] ?? ''}';
      if (kind != 'message' && kind != 'group_message' && kind != 'call') {
        load(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _pushSub?.cancel();
    super.dispose();
  }

  Future<void> load({bool silent = false}) async {
    if (_syncing) return;
    _syncing = true;
    if (!silent)
      setState(() {
        loading = true;
        error = null;
      });
    try {
      final r = await ApiClient.instance.getJson('/api/notifications');
      items =
          ((r as Map)['notifications'] as List?) ?? (r['items'] as List?) ?? [];
      // Correction 2: opening Notifications marks read
      // server-wide, only when something is unread, and the
      // bell badge clears. The rows keep their unread
      // highlight for this viewing so the student can still
      // tell what was new; the next load shows them read.
      notificationsUnread.value = unreadNotificationCount(items);
      if (hasUnreadNotifications(items)) {
        try {
          await ApiClient.instance.postJson('/api/notifications/read');
          notificationsUnread.value = 0;
        } catch (_) {}
      }
    } catch (e) {
      if (!silent) error = '$e';
    }
    _syncing = false;
    if (mounted) setState(() => loading = false);
  }

  bool matches(Map<String, dynamic> n) {
    final kind = notificationKind(n);
    // Correction 1: profile views are Premium only. The
    // backend only creates them for Premium students; a
    // free student never sees one even if a row arrives.
    if (isProfileViewNotification(n) && !ApiClient.instance.isPremium)
      return false;
    final actor = notificationActor(n);
    final text =
        notificationBodyText(n, '${actor['name'] ?? ''}').toLowerCase();
    if (query.isNotEmpty && !text.contains(query.toLowerCase())) return false;
    switch (filter) {
      case 'Likes':
        return kind.contains('like') || kind.contains('reaction');
      case 'Comments':
        return kind.contains('comment') ||
            kind.contains('mention') ||
            kind.contains('tag');
      case 'Friends':
        return kind.contains('friend');
      case 'School':
        return kind.contains('school') ||
            kind.contains('announce') ||
            kind.contains('event') ||
            kind.contains('assignment') ||
            kind.contains('badge');
      default:
        return true;
    }
  }

  (IconData, Color) badgeFor(String kind) {
    final k = kind.toLowerCase();
    if (k.contains('like') || k.contains('reaction'))
      return (ExpoIcons.favorite, MsColors.red);
    if (k.contains('comment') || k.contains('mention') || k.contains('tag')) {
      return (ExpoIcons.mode_comment, MsColors.green);
    }
    if (k.contains('friend')) return (ExpoIcons.person_add, MsColors.green);
    if (k.contains('profile_view') ||
        k.contains('profileview') ||
        k.contains('viewed_profile')) {
      return (ExpoIcons.visibility_outlined, MsColors.yellow);
    }
    if (k.contains('call')) return (ExpoIcons.call_rounded, MsColors.green);
    if (k.contains('badge') || k.contains('premium'))
      return (ExpoIcons.workspace_premium, MsColors.yellow);
    if (k.contains('assignment')) return (ExpoIcons.description, MsColors.red);
    return (ExpoIcons.campaign, MsColors.yellow);
  }

  void open(Map<String, dynamic> n, Map<String, dynamic> actor) {
    final postId = notificationPostId(n);
    final dest = notificationDestination(notificationKind(n),
        postId: postId, actorId: '${actor['id'] ?? ''}');
    switch (dest) {
      case 'profile':
        openUserProfile(context, actor);
        break;
      case 'chat':
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => DmScreen(
                    userId: '${actor['id']}',
                    name: '${actor['name'] ?? 'Student'}',
                    avatar: ApiClient.instance.userMedia(actor, 'avatar'),
                    verified: hasVerifiedBadge(actor),
                    pinkBadge: isPinkBadge('${actor['name'] ?? ''}'))));
        break;
      case 'post':
        // Exact post: CommentsScreen fetches /api/posts/:id
        // itself when only the id is known, so the student
        // lands on that post with its comments, not a bare
        // comment list.
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => CommentsScreen(postId: postId)));
        break;
      case 'premium':
        Navigator.push(
            context, MaterialPageRoute(builder: (_) => const PremiumScreen()));
        break;
      case 'giveaway':
        Navigator.push(
            context, MaterialPageRoute(builder: (_) => const GiveawayScreen()));
        break;
      case 'events':
        Navigator.push(
            context, MaterialPageRoute(builder: (_) => const EventsScreen()));
        break;
      case 'clubs':
        final clubId = notificationClubId(n);
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => clubId.isEmpty
                    ? const ClubsScreen()
                    : ClubDetailScreen(clubId: clubId)));
        break;
      default:
        break;
    }
  }

  Future<void> respondClubInvite(Map<String, dynamic> n, bool accept) async {
    final clubId = notificationClubId(n);
    if (clubId.isEmpty) return;
    try {
      await ApiClient.instance
          .postJson('/api/clubs/$clubId/invite/respond', {'accept': accept});
      if (!mounted) return;
      snack(context, accept ? 'Welcome to the club!' : 'Invitation declined');
      if (accept) {
        await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => ClubDetailScreen(clubId: clubId)));
      }
      if (mounted) load(silent: true);
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  Future<void> respond(Map<String, dynamic> n, bool accept) async {
    final actor = notificationActor(n);
    try {
      await ApiClient.instance.postJson(
          '/api/friends/respond', {'userId': actor['id'], 'accept': accept});
      if (mounted) {
        snack(context, accept ? 'Friend confirmed' : 'Request removed');
        load();
      }
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext c) {
    final dark = Theme.of(c).brightness == Brightness.dark;
    final shown = [
      for (final raw in items)
        if (raw is Map && matches(Map<String, dynamic>.from(raw)))
          Map<String, dynamic>.from(raw)
    ];
    return Scaffold(
        bottomNavigationBar: const MsBottomNav(selected: 0),
        body: SafeArea(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Row(children: [
                Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: const [
                          BoxShadow(
                              color: Color(0x26000000),
                              blurRadius: 14,
                              offset: Offset(0, 6))
                        ]),
                    child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: Image.asset('assets/icon/icon-512.png',
                            fit: BoxFit.cover))),
                const SizedBox(width: 10),
                const Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('Notifications',
                          style: TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.6)),
                      Text('MiddleSchools',
                          style: TextStyle(
                              color: MsColors.muted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600)),
                    ])),
                MsIconButton(
                    icon: ExpoIcons.search_rounded,
                    onTap: () => setState(() => searching = !searching)),
                const SizedBox(width: 8),
                Stack(children: [
                  MsIconButton(
                      icon: ExpoIcons.settings_outlined,
                      onTap: () => Navigator.push(
                          c,
                          MaterialPageRoute(
                              builder: (_) =>
                                  const NotificationSettingsScreen()))),
                  Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                              color: MsColors.red,
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: Colors.white, width: 1.5)))),
                ]),
              ])),
          if (searching)
            Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                child: Container(
                    decoration: msCardDecoration(c,
                        radius: 26, color: const Color(0xFFF6F3EC)),
                    child: TextField(
                        autofocus: true,
                        style: const TextStyle(
                            color: MsColors.black, fontWeight: FontWeight.w600),
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                            hintText: 'Search notifications',
                            prefixIcon: const Icon(ExpoIcons.search_rounded,
                                color: MsColors.muted),
                            suffixIcon: query.isEmpty
                                ? null
                                : IconButton(
                                    icon: const Icon(ExpoIcons.close_rounded,
                                        size: 19, color: MsColors.muted),
                                    onPressed: () =>
                                        setState(() => query = '')),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 10)),
                        onChanged: (v) => setState(() => query = v)))),
          SizedBox(
              height: 44,
              child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 9, 14, 5),
                  children: [
                    for (final f in filters)
                      Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: InkWell(
                              onTap: () => setState(() => filter = f),
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 11, vertical: 7),
                                  decoration: filter == f
                                      ? BoxDecoration(
                                          color: MsColors.black,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          boxShadow: const [
                                              BoxShadow(
                                                  color: Color(0x33000000),
                                                  blurRadius: 14,
                                                  offset: Offset(0, 6))
                                            ])
                                      : msCardDecoration(c, radius: 999),
                                  child: Text(f,
                                      style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w900,
                                          color: filter == f
                                              ? MsColors.yellow
                                              : (dark
                                                  ? Colors.white
                                                  : MsColors.black)))))),
                  ])),
          Expanded(
              child: loading || error != null
                  ? LoadState(loading: loading, error: error, onRetry: load)
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView(
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                          children: [
                            if (shown.isEmpty)
                              const Padding(
                                  padding: EdgeInsets.all(22),
                                  child: Text('No notifications yet.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: MsColors.muted))),
                            for (final n in shown) ...[
                              Builder(builder: (_) {
                                final actor = notificationActor(n);
                                final name = '${actor['name'] ?? ''}'.isEmpty
                                    ? 'MiddleSchools'
                                    : '${actor['name']}';
                                final kind = notificationKind(n);
                                final unread = n['read'] != true;
                                final badge = badgeFor(kind);
                                final clubInvite = isClubInviteNotification(n);
                                final actionable =
                                    n['actionable'] == true || clubInvite;
                                final thumb =
                                    '${n['image'] ?? n['postImage'] ?? n['thumbnail'] ?? ''}';
                                final bodyText = notificationBodyText(
                                    n, name == 'MiddleSchools' ? '' : name);
                                return InkWell(
                                    onTap: () => open(n, actor),
                                    borderRadius: BorderRadius.circular(16),
                                    child: Container(
                                        padding: const EdgeInsets.all(11),
                                        decoration: msCardDecoration(c,
                                            radius: 16,
                                            color: unread
                                                ? const Color(0xFFFFF3D6)
                                                : null),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Stack(children: [
                                                      InkWell(
                                                          onTap: () =>
                                                              openUserProfile(
                                                                  c, actor),
                                                          customBorder:
                                                              const CircleBorder(),
                                                          child: MsAvatar(
                                                              name: name,
                                                              imageUrl: ApiClient
                                                                  .instance
                                                                  .userMedia(
                                                                      actor,
                                                                      'avatar'),
                                                              radius: 24)),
                                                      Positioned(
                                                          right: 0,
                                                          bottom: 0,
                                                          child: Container(
                                                              width: 21,
                                                              height: 21,
                                                              decoration: BoxDecoration(
                                                                  color:
                                                                      badge.$2,
                                                                  shape: BoxShape
                                                                      .circle,
                                                                  border: Border.all(color: Colors.white, width: 2),
                                                                  boxShadow: const [
                                                                    BoxShadow(
                                                                        color: Color(
                                                                            0x26000000),
                                                                        blurRadius:
                                                                            6,
                                                                        offset: Offset(
                                                                            0,
                                                                            2))
                                                                  ]),
                                                              child: Icon(
                                                                  badge.$1,
                                                                  size: 11,
                                                                  color: Colors
                                                                      .white))),
                                                    ]),
                                                    const SizedBox(width: 10),
                                                    Expanded(
                                                        child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            children: [
                                                          Text.rich(TextSpan(
                                                              children: [
                                                                if (bodyText
                                                                    .startsWith(
                                                                        name)) ...[
                                                                  TextSpan(
                                                                      text:
                                                                          name,
                                                                      style: const TextStyle(
                                                                          fontSize:
                                                                              14.5,
                                                                          height:
                                                                              1.25,
                                                                          fontWeight:
                                                                              FontWeight.w900)),
                                                                  if (hasVerifiedBadge({
                                                                    ...actor,
                                                                    'name': name
                                                                  }))
                                                                    WidgetSpan(
                                                                        alignment:
                                                                            PlaceholderAlignment
                                                                                .middle,
                                                                        child: Padding(
                                                                            padding:
                                                                                const EdgeInsets.only(left: 4),
                                                                            child: MsVerifiedBadge(pink: isPinkBadge(name), size: 14))),
                                                                  TextSpan(
                                                                      text: bodyText
                                                                          .substring(name
                                                                              .length),
                                                                      style: const TextStyle(
                                                                          fontSize:
                                                                              14.5,
                                                                          height:
                                                                              1.25,
                                                                          fontWeight:
                                                                              FontWeight.w600)),
                                                                ] else
                                                                  TextSpan(
                                                                      text:
                                                                          bodyText,
                                                                      style: const TextStyle(
                                                                          fontSize:
                                                                              14.5,
                                                                          height:
                                                                              1.25,
                                                                          fontWeight:
                                                                              FontWeight.w600)),
                                                              ])),
                                                          if ('${actor['school'] ?? ''}'
                                                              .isNotEmpty)
                                                            Text(
                                                                '${actor['school']}${actor['class_level'] != null ? ' - ${actor['class_level']}' : ''}',
                                                                style: const TextStyle(
                                                                    color: MsColors
                                                                        .muted,
                                                                    fontSize:
                                                                        11.5),
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                maxLines: 1,
                                                                softWrap:
                                                                    false),
                                                        ])),
                                                    if (thumb.isNotEmpty) ...[
                                                      const SizedBox(width: 8),
                                                      ClipRRect(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(10),
                                                          child: isVideoMediaUrl(ApiClient.instance.mediaUrl(thumb))
                                                              ? SizedBox(
                                                                  width: 46,
                                                                  height: 46,
                                                                  child: MsLoopingVideo(
                                                                      url: ApiClient
                                                                          .instance
                                                                          .mediaUrl(
                                                                              thumb),
                                                                      fallback: const ColoredBox(
                                                                          color: MsColors
                                                                              .black)))
                                                              : MsCachedImage(
                                                                  url: ApiClient
                                                                      .instance
                                                                      .mediaUrl(
                                                                          thumb),
                                                                  width: 46,
                                                                  height: 46,
                                                                  fit: BoxFit.cover,
                                                                  decodeWidth: 138,
                                                                  animatedDecodeWidth: 138,
                                                                  shrinkAnimated: true,
                                                                  stillWhenDataSaver: true,
                                                                  errorBuilder: () => const SizedBox(width: 46, height: 46))),
                                                    ],
                                                    const SizedBox(width: 6),
                                                    Column(children: [
                                                      Text(
                                                          timeAgo(n[
                                                                  'createdAt'] ??
                                                              n['created_at']),
                                                          style: const TextStyle(
                                                              color: MsColors
                                                                  .muted,
                                                              fontSize: 11.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700)),
                                                      if (unread)
                                                        Container(
                                                            width: 9,
                                                            height: 9,
                                                            margin: const EdgeInsets
                                                                .only(top: 7),
                                                            decoration:
                                                                const BoxDecoration(
                                                                    color:
                                                                        MsColors
                                                                            .red,
                                                                    shape:
                                                                        BoxShape
                                                                            .circle))
                                                      else if (!actionable)
                                                        const Padding(
                                                            padding:
                                                                EdgeInsets.only(
                                                                    top: 5),
                                                            child: Icon(
                                                                ExpoIcons
                                                                    .chevron_right_rounded,
                                                                color: MsColors
                                                                    .muted,
                                                                size: 18)),
                                                    ]),
                                                  ]),
                                              if (actionable)
                                                Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            top: 9, left: 58),
                                                    child: Row(children: [
                                                      Expanded(
                                                          child: Container(
                                                              decoration: BoxDecoration(
                                                                  borderRadius:
                                                                      BorderRadius.circular(999),
                                                                  boxShadow: const [
                                                                    BoxShadow(
                                                                        color: Color(
                                                                            0x33000000),
                                                                        blurRadius:
                                                                            14,
                                                                        offset: Offset(
                                                                            0,
                                                                            6))
                                                                  ]),
                                                              child: FilledButton(
                                                                  style: FilledButton.styleFrom(
                                                                      backgroundColor:
                                                                          MsColors
                                                                              .black,
                                                                      foregroundColor:
                                                                          MsColors
                                                                              .yellow,
                                                                      padding: const EdgeInsets.symmetric(
                                                                          vertical:
                                                                              9),
                                                                      shape: RoundedRectangleBorder(
                                                                          borderRadius:
                                                                              BorderRadius.circular(999))),
                                                                  onPressed: () => clubInvite ? respondClubInvite(n, true) : respond(n, true),
                                                                  child: Text(clubInvite ? 'Accept' : 'Confirm', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5))))),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                          child: OutlinedButton(
                                                              style: OutlinedButton.styleFrom(
                                                                  foregroundColor:
                                                                      MsColors
                                                                          .black,
                                                                  backgroundColor:
                                                                      Colors
                                                                          .white,
                                                                  padding: const EdgeInsets.symmetric(
                                                                      vertical:
                                                                          9),
                                                                  side: const BorderSide(
                                                                      color: MsColors
                                                                          .line),
                                                                  shape: RoundedRectangleBorder(
                                                                      borderRadius: BorderRadius.circular(
                                                                          999))),
                                                              onPressed: () => clubInvite
                                                                  ? respondClubInvite(
                                                                      n, false)
                                                                  : respond(
                                                                      n, false),
                                                              child: Text(clubInvite ? 'Decline' : 'Remove', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)))),
                                                    ])),
                                            ])));
                              }),
                              const SizedBox(height: 9)
                            ],
                            const SizedBox(height: 6),
                            const Center(
                                child: Text("You're all caught up",
                                    style: TextStyle(
                                        color: MsColors.muted, fontSize: 13))),
                            Center(
                                child: Container(
                                    width: 38,
                                    height: 3.5,
                                    margin: const EdgeInsets.only(top: 6),
                                    decoration: BoxDecoration(
                                        color: MsColors.yellow,
                                        borderRadius:
                                            BorderRadius.circular(2)))),
                          ]))),
        ])));
  }
}
