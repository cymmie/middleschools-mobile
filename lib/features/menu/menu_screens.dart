import 'dart:convert';
import '../../host/expo_icons.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../post/post_card.dart';
import '../notifications/notifications_screen.dart';
import 'package:image_picker/image_picker.dart';
import '../../host/lite_media.dart';
import '../class/timetable.dart';
import '../profile/profile_screen.dart';
import 'payment_browser.dart';

/// Premium helpers shared by the approved menu sections: soft-shadow
/// cards, illustrated-feel coloured icon tiles, confetti dots and
/// pill filters, exactly the approved design system.
Widget _bell(BuildContext c) => MsBellButton(
    onTap: () => Navigator.push(
        c, MaterialPageRoute(builder: (_) => const NotificationsScreen())));

/// Approved header at compact density: same logo/bell artwork, scaled
/// down uniformly so the approved number of rows fits 390x844 above
/// the 72px bottom nav (approved nav itself is shorter).
Widget _compactHeader(
        {bool spiral = false,
        String? subtitle,
        Widget? action,
        double actionWidth = 38}) =>
    Row(children: [
      // OverflowBox: the logo/action lay out at natural size (no Row
      // overflow), Transform then scales the painting into the box.
      SizedBox(
          width: spiral ? 205 : 190,
          height: spiral ? 44 : 36,
          child: OverflowBox(
              alignment: Alignment.centerLeft,
              maxWidth: 420,
              maxHeight: 90,
              child: Transform.scale(
                  scale: spiral ? 0.79 : 0.92,
                  alignment: Alignment.centerLeft,
                  child: MsLogo(spiral: spiral, subtitle: subtitle)))),
      const Spacer(),
      if (action != null)
        SizedBox(
            width: actionWidth,
            height: 38,
            child: OverflowBox(
                alignment: Alignment.centerRight,
                maxWidth: 180,
                maxHeight: 60,
                child: Transform.scale(
                    scale: 0.86,
                    alignment: Alignment.centerRight,
                    child: action))),
    ]);

/// One approved line shown in full: scales down slightly instead of
/// truncating with an ellipsis when real wording is longer.
Widget _fitText(String text, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(text, maxLines: 1, softWrap: false, style: style));
Widget _confetti() => Row(mainAxisSize: MainAxisSize.min, children: [
      Transform.rotate(
          angle: -0.7,
          child: Container(
              width: 20,
              height: 9,
              decoration: BoxDecoration(
                  color: MsColors.yellow,
                  borderRadius: BorderRadius.circular(6)))),
      const SizedBox(width: 5),
      Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
                color: MsColors.red, shape: BoxShape.circle)),
        const SizedBox(height: 4),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                  color: MsColors.green, shape: BoxShape.circle)),
          const SizedBox(width: 3),
          const Icon(ExpoIcons.add, color: MsColors.yellow, size: 13),
        ]),
      ]),
    ]);
Widget _artTile(IconData icon, Color color,
        {double w = 64, double h = 56, double iconSize = 32}) =>
    Container(
        width: w,
        height: h,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color.withValues(alpha: 0.20),
                  color.withValues(alpha: 0.10)
                ]),
            borderRadius: BorderRadius.circular(16)),
        child: Stack(children: [
          // orbit ring around the artwork, as approved Science Club
          Positioned.fill(child: CustomPaint(painter: _OrbitPainter(color))),
          Positioned(
              left: 9,
              top: 8,
              child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                      color: MsColors.green, shape: BoxShape.circle))),
          Positioned(
              right: 10,
              top: 10,
              child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                      color: MsColors.green, shape: BoxShape.circle))),
          Positioned(
              right: 8,
              bottom: 8,
              child: Icon(ExpoIcons.eco_outlined,
                  size: 16, color: MsColors.green)),
          Positioned(
              left: 10,
              bottom: 8,
              child: Container(
                  width: 30,
                  height: 5,
                  decoration: BoxDecoration(
                      color: color, borderRadius: BorderRadius.circular(3)))),
          Center(child: Icon(icon, size: iconSize, color: MsColors.black)),
        ]));

class _OrbitPainter extends CustomPainter {
  final Color color;
  const _OrbitPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = MsColors.black.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.42);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset.zero,
            width: size.width * 0.92,
            height: size.height * 0.52),
        paint);
    canvas.restore();
    canvas.drawCircle(Offset(size.width * 0.84, size.height * 0.24), 3.4,
        Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Compact book tile for the approved ~72px Notes rows.
Widget _bookTile(Color color, IconData icon) => Container(
    width: 52,
    height: 56,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(16)),
    child: Stack(alignment: Alignment.center, children: [
      Positioned(
          right: -10,
          top: -12,
          child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.28),
                  shape: BoxShape.circle))),
      Container(
          width: 34,
          height: 46,
          decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(5),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x22000000),
                    blurRadius: 6,
                    offset: Offset(0, 3))
              ]),
          child: Stack(children: [
            Positioned(
                left: 3,
                top: 0,
                bottom: 0,
                child: Container(
                    width: 2, color: Colors.white.withValues(alpha: 0.55))),
            Positioned(
                right: 5,
                top: 0,
                child: Container(
                    width: 6,
                    height: 12,
                    color: color == MsColors.black
                        ? MsColors.yellow
                        : MsColors.black)),
            Center(
                child: Icon(icon,
                    size: 15,
                    color: color == MsColors.yellow
                        ? MsColors.black
                        : Colors.white)),
          ])),
    ]));
Widget _filterChip(
    BuildContext c, String label, bool selected, Color dot, VoidCallback onTap,
    {bool expand = false}) {
  final dark = Theme.of(c).brightness == Brightness.dark;
  return Padding(
      padding: EdgeInsets.only(right: expand ? 6 : 8),
      child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
              alignment: expand ? Alignment.center : null,
              padding:
                  EdgeInsets.symmetric(horizontal: expand ? 3 : 9, vertical: 6),
              decoration: selected
                  ? BoxDecoration(
                      color: MsColors.black,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [
                          BoxShadow(
                              color: Color(0x26000000),
                              blurRadius: 12,
                              offset: Offset(0, 5))
                        ])
                  : msCardDecoration(c, radius: 14),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                        color: selected ? MsColors.yellow : dot,
                        shape: BoxShape.circle)),
                const SizedBox(width: 4),
                Flexible(
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(label,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: expand ? 11.5 : 12,
                                color: selected
                                    ? Colors.white
                                    : (dark
                                        ? Colors.white
                                        : MsColors.black))))),
              ]))));
}

Widget _searchBox(BuildContext c, String hint, Widget suffix,
        ValueChanged<String> onChanged) =>
    Container(
        decoration: msCardDecoration(c, radius: 16),
        child: TextField(
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 14.5),
            decoration: InputDecoration(
                hintText: hint,
                isDense: true,
                hintStyle:
                    const TextStyle(fontSize: 14.5, color: MsColors.muted),
                prefixIcon: const Icon(ExpoIcons.search, size: 20),
                prefixIconConstraints:
                    const BoxConstraints(minWidth: 40, minHeight: 36),
                suffixIcon: suffix,
                filled: false,
                suffixIconConstraints:
                    const BoxConstraints(minWidth: 36, minHeight: 36),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none)));
Widget _sectionTitle(String text) => Builder(
    builder: (c) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(text,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.1,
                      height: 1.05,
                      color: Theme.of(c).brightness == Brightness.dark
                          ? Colors.white
                          : MsColors.black))),
          Container(
              width: 44,
              height: 4,
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                  color: MsColors.yellow,
                  borderRadius: BorderRadius.circular(3))),
        ]));

class GenericListScreen extends StatefulWidget {
  final String title;
  final String path;
  final String listKey;
  final String emptyText;
  const GenericListScreen(
      {super.key,
      required this.title,
      required this.path,
      required this.listKey,
      this.emptyText = 'Nothing here yet.'});
  @override
  State<GenericListScreen> createState() => _GenericListScreenState();
}

class _GenericListScreenState extends State<GenericListScreen> {
  List<dynamic> items = [];
  bool loading = true;
  String? error;
  Map<String, dynamic> raw = {};
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await ApiClient.instance.getJson(widget.path);
      raw = Map<String, dynamic>.from(r as Map);
      items = (raw[widget.listKey] as List?) ?? [];
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      bottomNavigationBar: const MsBottomNav(selected: 4),
      body: SafeArea(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
            child: _compactHeader(action: _bell(c))),
        Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
            child: Row(children: [
              InkWell(
                  onTap: () => Navigator.maybePop(c),
                  customBorder: const CircleBorder(),
                  child: Container(
                      width: 38,
                      height: 38,
                      decoration: msCardDecoration(c, radius: 19),
                      child:
                          const Icon(ExpoIcons.arrow_back_ios_new, size: 17))),
              const SizedBox(width: 10),
              Expanded(child: _sectionTitle(widget.title)),
              _confetti(),
            ])),
        Expanded(
            child: loading || error != null || items.isEmpty
                ? LoadState(
                    loading: loading,
                    error: error,
                    onRetry: load,
                    empty: items.isEmpty,
                    emptyText: widget.emptyText)
                : RefreshIndicator(
                    onRefresh: load,
                    child: ListView(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                        children: [
                          for (final e in items) ...[
                            if (e is Map &&
                                e['text'] != null &&
                                (e['author'] != null || e['name'] != null))
                              PostCard(
                                  post: Map<String, dynamic>.from(e),
                                  onChanged: load)
                            else if (e is Map)
                              MsCard(
                                  padding: const EdgeInsets.all(11),
                                  radius: 16,
                                  child: Row(children: [
                                    MsAvatar(
                                        name:
                                            '${e['name'] ?? e['title'] ?? widget.title}',
                                        imageUrl: ApiClient.instance.mediaUrl(
                                            e['avatar'] ??
                                                e['avatar_key'] ??
                                                e['image'] ??
                                                e['image_key']),
                                        radius: 22),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                          Text(
                                              '${e['name'] ?? e['title'] ?? ''}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 15)),
                                          Text(
                                              [
                                                e['description'],
                                                e['school'],
                                                e['note'],
                                                e['points'] != null
                                                    ? '${e['points']} points'
                                                    : null,
                                                e['members'] != null
                                                    ? '${e['members']} members'
                                                    : null
                                              ]
                                                  .where((x) =>
                                                      x != null &&
                                                      '$x'.isNotEmpty &&
                                                      '$x' != 'null')
                                                  .join(' - '),
                                              style: const TextStyle(
                                                  color: MsColors.muted,
                                                  fontSize: 12.5,
                                                  height: 1.3)),
                                        ])),
                                    if (e['rank'] != null)
                                      Text('#${e['rank']}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 15)),
                                  ]))
                            else
                              MsCard(child: Text('$e')),
                            const SizedBox(height: 9),
                          ]
                        ]))),
      ])));
}

/// Correction 3 (Zenas, 2026-12-30): Clubs and Societies
/// must actually work. Tapping a club opens that club (posts,
/// members, post inside), with a back button, a create-club
/// entry, correct artwork per club, a truthful join message,
/// honest count wording and a leave option. The backend
/// already supports all of it: GET /api/clubs, POST /api/clubs,
/// GET /api/clubs/:id (club, posts, members, memberCount,
/// myStatus, myRole), join, leave, posts, review, and
/// /api/club-posts/:id like, comments, save, report, edit.

/// Filter category for a club name. Coding and the exam club
/// are Academic, Art is Arts, Music and Choir are Music.
String msClubCategory(String name) {
  final n = name.toLowerCase();
  if (RegExp(r'football|sport|athletic|basketball|volleyball').hasMatch(n)) {
    return 'Sports';
  }
  if (RegExp(r'choir|music|band').hasMatch(n)) return 'Music';
  if (RegExp(r'drama|cultural|dance|press').hasMatch(n) ||
      n.split(RegExp(r'[^a-z]+')).contains('art')) {
    return 'Arts';
  }
  return 'Academic';
}

/// Bundled artwork that truly belongs to this club, or null.
/// Coding, Art, Music and the JAMB, WAEC, NECO club have no
/// bundled picture, so they must never borrow the JETS or
/// Choir artwork; they use their server picture or an icon.
String? msClubLocalArt(String name) {
  final n = name.toLowerCase();
  if (n.contains('science')) return 'assets/art/club-science.png';
  if (n.contains('press')) return 'assets/art/club-press.png';
  if (n.contains('drama')) return 'assets/art/club-drama.png';
  if (n.contains('football') || n.contains('sport')) {
    return 'assets/art/club-football.png';
  }
  if (n.contains('debate')) return 'assets/art/club-debate.png';
  if (n.contains('cultural')) return 'assets/art/club-cultural.png';
  if (n.contains('choir')) return 'assets/art/club-choir.png';
  if (n.contains('jets')) return 'assets/art/club-jets.png';
  return null;
}

/// Server picture for a club: official clubs carry
/// cover_url/avatar_url (/clubs/<slug>.jpg, the exact PWA
/// artwork), student clubs may carry their own. Empty when
/// the server sent none.
String msClubArtworkUrl(Map club) {
  for (final key in const ['cover_url', 'avatar_url', 'cover', 'avatar']) {
    final url = ApiClient.instance.mediaUrl(club[key]);
    if (url.isNotEmpty) return url;
  }
  return '';
}

/// Icon fallback per club, never another club's artwork.
(IconData, Color) msClubIcon(String name) {
  final n = name.toLowerCase();
  if (n.contains('coding') || n.contains('computer')) {
    return (ExpoIcons.computer_outlined, MsColors.green);
  }
  if (n.contains('jamb') || n.contains('waec') || n.contains('neco')) {
    return (ExpoIcons.menu_book_outlined, MsColors.red);
  }
  if (n.contains('music') || n.contains('choir')) {
    return (ExpoIcons.music_note, MsColors.red);
  }
  if (n.split(RegExp(r'[^a-z]+')).contains('art')) {
    return (ExpoIcons.palette_outlined, MsColors.yellow);
  }
  if (n.contains('science'))
    return (ExpoIcons.science_outlined, MsColors.green);
  if (n.contains('football') || n.contains('sport')) {
    return (ExpoIcons.sports_soccer, MsColors.red);
  }
  if (n.contains('press')) return (ExpoIcons.newspaper_outlined, MsColors.red);
  if (n.contains('drama')) {
    return (ExpoIcons.theater_comedy_outlined, MsColors.green);
  }
  if (n.contains('debate')) return (ExpoIcons.forum_outlined, MsColors.yellow);
  if (n.contains('cultural'))
    return (ExpoIcons.public_outlined, MsColors.green);
  if (n.contains('jets')) return (ExpoIcons.bolt_outlined, MsColors.yellow);
  return (ExpoIcons.groups_outlined, MsColors.yellow);
}

/// Club artwork at any size: server picture cached once on
/// disk, else the club's own bundled art, else its icon tile.
Widget msClubArtwork(Map club, {double width = 42, double height = 24}) {
  final url = msClubArtworkUrl(club);
  final name = '${club['name'] ?? ''}';
  final local = msClubLocalArt(name);
  Widget fallback() => local != null
      ? Image.asset(local, width: width, height: height, fit: BoxFit.cover)
      : _artTile(msClubIcon(name).$1, msClubIcon(name).$2,
          w: width, h: height, iconSize: height * 0.62);
  if (url.isEmpty) return fallback();
  return MsCachedImage(
    url: url,
    width: width,
    height: height,
    fit: BoxFit.cover,
    decodeWidth: 480,
    loadingBuilder: fallback,
    errorBuilder: fallback,
  );
}

/// Truthful join wording from the server answer: official
/// clubs approve instantly, student clubs wait for review.
String msClubJoinMessage(dynamic status) => '$status' == 'approved'
    ? 'Welcome to the club!'
    : 'Request sent for admin review.';

/// Invite friend, matching the PWA club page: only an
/// approved member sees it (the PWA checks
/// myStatus === "approved"), picks from their real friends
/// and posts to the existing /api/clubs/:id/invite.
bool msCanInviteToClub(String? myStatus) => myStatus == 'approved';

/// Why a friend cannot be invited again, from the members
/// the club page already loaded: already a member, or a
/// join request is already pending. Null means invitable.
/// The members list is privacy filtered, so a friend who is
/// not shown here can still be invited and the server has
/// the final word.
String? msClubInviteState(String userId, List<dynamic> members) {
  for (final raw in members) {
    if (raw is! Map) continue;
    if ('${raw['user_id'] ?? raw['id'] ?? ''}' != userId) continue;
    if (raw['status'] == 'approved') return 'member';
    if (raw['status'] == 'pending') return 'pending';
    if (raw['status'] == 'invited') return 'invited';
    return null;
  }
  return null;
}

class ClubsScreen extends StatefulWidget {
  const ClubsScreen({super.key});
  @override
  State<ClubsScreen> createState() => _ClubsScreenState();
}

class _ClubsScreenState extends State<ClubsScreen> {
  List<dynamic> clubs = [];
  bool loading = true;
  String? error;
  String query = '';
  String filter = 'All';
  final Set<String> _busy = {};
  static const filters = ['All', 'Academic', 'Sports', 'Arts', 'Music'];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        loading = clubs.isEmpty;
        error = null;
      });
    }
    try {
      final r = await ApiClient.instance.getJson('/api/clubs');
      clubs = ((r as Map)['clubs'] as List?) ?? [];
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _join(Map<String, dynamic> club) async {
    final id = '${club['id']}';
    if (!_busy.add(id)) return;
    setState(() {});
    try {
      final r = await ApiClient.instance.postJson('/api/clubs/$id/join') as Map;
      if (mounted) snack(context, msClubJoinMessage(r['status']));
      await load();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    _busy.remove(id);
    if (mounted) setState(() {});
  }

  Future<void> _respondInvite(Map<String, dynamic> club, bool accept) async {
    final id = '${club['id']}';
    if (!_busy.add(id)) return;
    setState(() {});
    try {
      await ApiClient.instance
          .postJson('/api/clubs/$id/invite/respond', {'accept': accept});
      if (mounted) {
        snack(context, accept ? 'Welcome to the club!' : 'Invitation declined');
      }
      await load();
      if (accept && mounted) await _open(club);
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    _busy.remove(id);
    if (mounted) setState(() {});
  }

  Future<void> _leave(Map<String, dynamic> club,
      {bool withdraw = false}) async {
    final name = '${club['name'] ?? 'this club'}';
    final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
              title: Text(withdraw ? 'Withdraw request?' : 'Leave $name?',
                  style: const TextStyle(fontWeight: FontWeight.w900)),
              content: Text(withdraw
                  ? 'Your join request to $name will be removed.'
                  : 'You will stop seeing $name posts as a member. '
                      'You can join again later.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(d, false),
                    child: const Text('Cancel')),
                FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: MsColors.red,
                        foregroundColor: Colors.white),
                    onPressed: () => Navigator.pop(d, true),
                    child: Text(withdraw ? 'Withdraw' : 'Leave')),
              ],
            ));
    if (ok != true || !mounted) return;
    final id = '${club['id']}';
    if (!_busy.add(id)) return;
    setState(() {});
    try {
      await ApiClient.instance.postJson('/api/clubs/$id/leave');
      if (mounted) {
        snack(context, withdraw ? 'Join request withdrawn' : 'You left $name');
      }
      await load();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    _busy.remove(id);
    if (mounted) setState(() {});
  }

  Future<void> _createClub() async {
    final nameCtl = TextEditingController();
    final descCtl = TextEditingController();
    var visibility = 'public';
    var busy = false;
    final createdId = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheet) => StatefulBuilder(
            builder: (sheet, setSheet) => SafeArea(
                child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        16, 2, 16, 16 + MediaQuery.of(sheet).viewInsets.bottom),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Create club / society',
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 3),
                          const Text(
                              'You become the club admin. Students ask to join and you approve them.',
                              style: TextStyle(
                                  color: MsColors.muted, fontSize: 12.5)),
                          const SizedBox(height: 12),
                          TextField(
                              controller: nameCtl,
                              maxLength: 60,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                  hintText: 'Club / society name',
                                  isDense: true)),
                          const SizedBox(height: 8),
                          TextField(
                              controller: descCtl,
                              maxLength: 200,
                              maxLines: 2,
                              decoration: const InputDecoration(
                                  hintText: 'Short description',
                                  isDense: true)),
                          const SizedBox(height: 4),
                          Row(children: [
                            for (final v in const ['public', 'private'])
                              Expanded(
                                  child: Padding(
                                      padding: EdgeInsets.only(
                                          right: v == 'public' ? 8 : 0),
                                      child: InkWell(
                                          onTap: () =>
                                              setSheet(() => visibility = v),
                                          borderRadius:
                                              BorderRadius.circular(13),
                                          child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 10),
                                              decoration: BoxDecoration(
                                                  color: visibility == v
                                                      ? MsColors.black
                                                      : MsColors.grey,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          13)),
                                              child: Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Icon(
                                                        v == 'public'
                                                            ? ExpoIcons
                                                                .public_outlined
                                                            : ExpoIcons
                                                                .lock_outline,
                                                        size: 16,
                                                        color: visibility == v
                                                            ? MsColors.yellow
                                                            : MsColors.black),
                                                    const SizedBox(width: 6),
                                                    Text(
                                                        v == 'public'
                                                            ? 'Public'
                                                            : 'Private',
                                                        style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            color: visibility ==
                                                                    v
                                                                ? Colors.white
                                                                : MsColors
                                                                    .black)),
                                                  ]))))),
                          ]),
                          const SizedBox(height: 6),
                          Text(
                              visibility == 'public'
                                  ? 'Any student can find it and ask to join.'
                                  : 'Only invited students can join.',
                              style: const TextStyle(
                                  color: MsColors.muted, fontSize: 12)),
                          const SizedBox(height: 12),
                          SizedBox(
                              width: double.infinity,
                              height: 46,
                              child: FilledButton(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: MsColors.yellow,
                                      foregroundColor: MsColors.black,
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14))),
                                  onPressed: busy
                                      ? null
                                      : () async {
                                          final name = nameCtl.text.trim();
                                          if (name.isEmpty) {
                                            snack(sheet,
                                                'Give your club a name.');
                                            return;
                                          }
                                          setSheet(() => busy = true);
                                          try {
                                            final r = await ApiClient.instance
                                                .postJson('/api/clubs', {
                                              'name': name,
                                              'description':
                                                  descCtl.text.trim(),
                                              'visibility': visibility,
                                            }) as Map;
                                            if (sheet.mounted) {
                                              Navigator.pop(
                                                  sheet, '${r['id'] ?? ''}');
                                            }
                                          } catch (e) {
                                            if (sheet.mounted) {
                                              snack(sheet, '$e');
                                              setSheet(() => busy = false);
                                            }
                                          }
                                        },
                                  child: Text(
                                      busy ? 'Creating...' : 'Create club',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w900)))),
                        ])))));
    // Dispose after the sheet exit animation finishes;
    // disposing now crashes the still-building TextFields.
    Future.delayed(const Duration(milliseconds: 400), () {
      nameCtl.dispose();
      descCtl.dispose();
    });
    if (createdId == null || !mounted) return;
    snack(context, 'Club created. You are admin.');
    await load();
    if (createdId.isNotEmpty && mounted) {
      await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ClubDetailScreen(clubId: createdId)));
      if (mounted) load();
    }
  }

  Future<void> _open(Map<String, dynamic> club) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                ClubDetailScreen(clubId: '${club['id']}', initialClub: club)));
    if (mounted) load();
  }

  Widget _actionRow(Map<String, dynamic> club) {
    final status = '${club['my_status'] ?? ''}';
    final id = '${club['id']}';
    final busy = _busy.contains(id);
    final isCreator =
        '${club['creator_id'] ?? ''}' == ApiClient.instance.myId &&
            ApiClient.instance.myId.isNotEmpty;
    ButtonStyle style(Color bg, Color fg) => FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        padding: EdgeInsets.zero,
        minimumSize: const Size(0, 24),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)));
    if (status == 'approved') {
      return Row(children: [
        Expanded(
            child: SizedBox(
                height: 24,
                child: FilledButton(
                    style: style(MsColors.black, Colors.white),
                    onPressed: () => _open(club),
                    child: const Text('Open',
                        style: TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 13))))),
        if (!isCreator) ...[
          const SizedBox(width: 6),
          SizedBox(
              height: 24,
              child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: MsColors.red,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 24),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      side: const BorderSide(color: MsColors.red),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11))),
                  onPressed: busy ? null : () => _leave(club),
                  child: const Text('Leave',
                      style: TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 12.5)))),
        ],
      ]);
    }
    if (status == 'invited') {
      return Row(children: [
        Expanded(
            child: SizedBox(
                height: 24,
                child: FilledButton(
                    key: ValueKey('club-accept-$id'),
                    style: style(MsColors.yellow, MsColors.black),
                    onPressed: busy ? null : () => _respondInvite(club, true),
                    child: const Text('Accept invitation',
                        style: TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 12.5))))),
        const SizedBox(width: 6),
        SizedBox(
            height: 24,
            child: OutlinedButton(
                key: ValueKey('club-decline-$id'),
                style: OutlinedButton.styleFrom(
                    foregroundColor: MsColors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 24),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11))),
                onPressed: busy ? null : () => _respondInvite(club, false),
                child: const Text('Decline',
                    style: TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 12.5)))),
      ]);
    }
    if (status == 'pending') {
      return Row(children: [
        Expanded(
            child: Container(
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: MsColors.grey,
                    borderRadius: BorderRadius.circular(11)),
                child: const Text('Pending',
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: MsColors.muted,
                        fontSize: 12.5)))),
        const SizedBox(width: 6),
        SizedBox(
            height: 24,
            child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                    foregroundColor: MsColors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 24),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11))),
                onPressed: busy ? null : () => _leave(club, withdraw: true),
                child: const Text('Withdraw',
                    style: TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 12.5)))),
      ]);
    }
    return SizedBox(
        width: double.infinity,
        height: 24,
        child: FilledButton(
            style: style(MsColors.yellow, MsColors.black),
            onPressed: busy ? null : () => _join(club),
            child: Text(busy ? 'Joining...' : 'Join',
                style: const TextStyle(
                    fontWeight: FontWeight.w900, fontSize: 14))));
  }

  @override
  Widget build(BuildContext c) {
    final q = query.trim().toLowerCase();
    final shown = [
      for (final raw in clubs)
        if (raw is Map) Map<String, dynamic>.from(raw)
    ].where((club) {
      final name = '${club['name'] ?? ''}';
      final desc = '${club['description'] ?? ''}';
      return (filter == 'All' || msClubCategory(name) == filter) &&
          (q.isEmpty ||
              name.toLowerCase().contains(q) ||
              desc.toLowerCase().contains(q));
    }).toList();
    return Scaffold(
        // Clubs is reached from the Profile side menu, Search
        // and Notifications; Profile stays the highlighted tab,
        // never School.
        bottomNavigationBar: const MsBottomNav(selected: 4),
        body: SafeArea(
            child: RefreshIndicator(
                onRefresh: load,
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                    children: [
                      _compactHeader(spiral: true, action: _bell(c)),
                      const SizedBox(height: 6),
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InkWell(
                                onTap: () => Navigator.maybePop(c),
                                customBorder: const CircleBorder(),
                                child: Container(
                                    width: 38,
                                    height: 38,
                                    decoration: msCardDecoration(c, radius: 19),
                                    child: const Icon(
                                        ExpoIcons.arrow_back_ios_new,
                                        size: 17))),
                            const SizedBox(width: 10),
                            Expanded(
                                child: _sectionTitle('Clubs and Societies')),
                            Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: _confetti()),
                          ]),
                      const SizedBox(height: 4),
                      const Text('Find your people. Join a club today.',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Row(children: [
                        const Icon(ExpoIcons.circle,
                            size: 10, color: MsColors.green),
                        const SizedBox(width: 7),
                        Text('${clubs.length} clubs',
                            style: const TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 13.5)),
                        const Flexible(
                            child: Text(' across MiddleSchools',
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                    color: MsColors.muted, fontSize: 13.5))),
                      ]),
                      const SizedBox(height: 9),
                      SizedBox(
                          width: double.infinity,
                          height: 42,
                          child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                  backgroundColor: MsColors.black,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14))),
                              onPressed: _createClub,
                              icon: const Icon(ExpoIcons.add,
                                  size: 18, color: MsColors.yellow),
                              label: const Text('Create club / society',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w900)))),
                      const SizedBox(height: 9),
                      _searchBox(
                          c,
                          'Search clubs',
                          Container(
                              margin: const EdgeInsets.all(5),
                              width: 46,
                              decoration: BoxDecoration(
                                  color: MsColors.black,
                                  borderRadius: BorderRadius.circular(10)),
                              child: const Icon(ExpoIcons.tune,
                                  color: Colors.white, size: 19)),
                          (v) => setState(() => query = v)),
                      const SizedBox(height: 8),
                      Row(children: [
                        for (final f in filters)
                          Expanded(
                              flex: f == 'Academic'
                                  ? 4
                                  : f == 'All'
                                      ? 2
                                      : 3,
                              child: _filterChip(
                                  c,
                                  f,
                                  filter == f,
                                  f == 'Sports'
                                      ? MsColors.red
                                      : f == 'Arts'
                                          ? MsColors.yellow
                                          : f == 'Music'
                                              ? MsColors.black
                                              : MsColors.green,
                                  () => setState(() => filter = f),
                                  expand: true)),
                      ]),
                      const SizedBox(height: 9),
                      if (loading || error != null)
                        LoadState(loading: loading, error: error, onRetry: load)
                      else if (shown.isEmpty)
                        const Padding(
                            padding: EdgeInsets.all(32),
                            child: Text('No clubs match yet.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: MsColors.muted)))
                      else
                        GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    crossAxisSpacing: 10,
                                    mainAxisSpacing: 8,
                                    childAspectRatio: 1.30),
                            itemCount: shown.length,
                            itemBuilder: (_, i) {
                              final club = shown[i];
                              final official = club['official'] == 1 ||
                                  club['official'] == true;
                              return InkWell(
                                  onTap: () => _open(club),
                                  borderRadius: BorderRadius.circular(16),
                                  child: MsCard(
                                      padding: const EdgeInsets.all(6),
                                      radius: 16,
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(children: [
                                              ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(11),
                                                  child: msClubArtwork(club)),
                                              if (official) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 6,
                                                        vertical: 2),
                                                    decoration:
                                                        BoxDecoration(
                                                            color:
                                                                MsColors.black,
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        10)),
                                                    child: const Text(
                                                        'Official',
                                                        style: TextStyle(
                                                            color:
                                                                MsColors.yellow,
                                                            fontSize: 10,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w900))),
                                              ],
                                            ]),
                                            const SizedBox(height: 3),
                                            _fitText(
                                                '${club['name']}',
                                                const TextStyle(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: -0.3,
                                                    height: 1.1)),
                                            const SizedBox(height: 1),
                                            _fitText(
                                                '${club['description'] ?? ''}',
                                                const TextStyle(
                                                    color: MsColors.muted,
                                                    fontSize: 11,
                                                    height: 1.15)),
                                            const SizedBox(height: 2),
                                            Row(children: [
                                              const Icon(
                                                  ExpoIcons.people_alt_outlined,
                                                  size: 14),
                                              const SizedBox(width: 4),
                                              Text(
                                                  '${club['members'] ?? club['memberCount'] ?? 0} members',
                                                  style: const TextStyle(
                                                      color: MsColors.muted,
                                                      fontSize: 12,
                                                      height: 1.1,
                                                      fontWeight:
                                                          FontWeight.w600)),
                                            ]),
                                            const Spacer(),
                                            _actionRow(club),
                                          ])));
                            }),
                    ]))));
  }
}

/// One club opened: cover, name, description, members,
/// join requests for admins, composer for members and the
/// club posts, all from GET /api/clubs/:id.
class ClubDetailScreen extends StatefulWidget {
  final String clubId;
  final Map<String, dynamic>? initialClub;
  const ClubDetailScreen({super.key, required this.clubId, this.initialClub});
  @override
  State<ClubDetailScreen> createState() => _ClubDetailScreenState();
}

class _ClubDetailScreenState extends State<ClubDetailScreen> {
  Map<String, dynamic>? club;
  List<dynamic> posts = [];
  List<dynamic> members = [];
  int memberCount = 0;
  String? myStatus;
  String? myRole;
  bool loading = true;
  String? error;
  bool busy = false;
  final _composer = TextEditingController();
  XFile? _media;
  String? _mediaMime;

  @override
  void initState() {
    super.initState();
    club = widget.initialClub;
    load();
  }

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  bool get isMember => myStatus == 'approved';
  bool get isAdmin => isMember && (myRole == 'admin' || myRole == 'mod');
  bool get isCreator =>
      club != null &&
      '${club!['creator_id'] ?? ''}' == ApiClient.instance.myId &&
      ApiClient.instance.myId.isNotEmpty;

  Future<void> load() async {
    if (mounted) {
      setState(() {
        loading = club == null;
        error = null;
      });
    }
    try {
      final r = await ApiClient.instance.getJson('/api/clubs/${widget.clubId}')
          as Map;
      final map = Map<String, dynamic>.from(r);
      club = Map<String, dynamic>.from((map['club'] as Map?) ?? {});
      posts = (map['posts'] as List?) ?? [];
      members = (map['members'] as List?) ?? [];
      memberCount = (map['memberCount'] as num?)?.toInt() ??
          members.where((m) => (m as Map)['status'] == 'approved').length;
      myStatus = map['myStatus'] as String?;
      myRole = map['myRole'] as String?;
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _join() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final r = await ApiClient.instance
          .postJson('/api/clubs/${widget.clubId}/join') as Map;
      if (mounted) snack(context, msClubJoinMessage(r['status']));
      await load();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _respondInvite(bool accept) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await ApiClient.instance.postJson(
          '/api/clubs/${widget.clubId}/invite/respond', {'accept': accept});
      if (mounted) {
        snack(context, accept ? 'Welcome to the club!' : 'Invitation declined');
      }
      if (accept) {
        await load();
      } else if (mounted) {
        Navigator.maybePop(context);
      }
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _leave({bool withdraw = false}) async {
    final name = '${club?['name'] ?? 'this club'}';
    final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
              title: Text(withdraw ? 'Withdraw request?' : 'Leave $name?',
                  style: const TextStyle(fontWeight: FontWeight.w900)),
              content: Text(withdraw
                  ? 'Your join request to $name will be removed.'
                  : 'You will stop seeing $name posts as a member. '
                      'You can join again later.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(d, false),
                    child: const Text('Cancel')),
                FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: MsColors.red,
                        foregroundColor: Colors.white),
                    onPressed: () => Navigator.pop(d, true),
                    child: Text(withdraw ? 'Withdraw' : 'Leave')),
              ],
            ));
    if (ok != true || !mounted || busy) return;
    setState(() => busy = true);
    try {
      await ApiClient.instance.postJson('/api/clubs/${widget.clubId}/leave');
      if (mounted) {
        snack(context, withdraw ? 'Join request withdrawn' : 'You left $name');
        Navigator.maybePop(context);
      }
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _review(Map<String, dynamic> member, bool approve) async {
    try {
      await ApiClient.instance.postJson('/api/clubs/${widget.clubId}/review',
          {'userId': '${member['user_id']}', 'approve': approve});
      if (mounted) {
        snack(context, approve ? 'Member approved' : 'Join request declined');
      }
      await load();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  /// Invite friend (member only, like the PWA): friend
  /// picker over the real friends list, posting to the
  /// existing /api/clubs/:id/invite endpoint.
  Future<void> _inviteFriend() async {
    if (!msCanInviteToClub(myStatus)) return;
    await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => _ClubInviteSheet(
            clubId: widget.clubId,
            clubName: '${club?['name'] ?? 'this club'}',
            members: members));
  }

  Future<void> _pickMedia(bool video) async {
    final picker = ImagePicker();
    final f = video
        ? await picker.pickVideo(source: ImageSource.gallery)
        : await picker.pickImage(
            source: ImageSource.gallery,
            imageQuality: AppSettings.instance.dataSaver ? 55 : 72,
            maxWidth: AppSettings.instance.dataSaver ? 960 : 1280,
            maxHeight: AppSettings.instance.dataSaver ? 960 : 1280);
    if (f != null && mounted) {
      setState(() {
        _media = f;
        _mediaMime = f.mimeType ?? (video ? 'video/mp4' : 'image/jpeg');
      });
    }
  }

  Future<void> _pickMediaSheet() async {
    final choice = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Add photo or video',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 10),
                      ListTile(
                          leading: const Icon(ExpoIcons.photo_outlined),
                          title: const Text('Photo'),
                          onTap: () => Navigator.pop(sheet, 'photo')),
                      ListTile(
                          leading: const Icon(ExpoIcons.videocam_outlined),
                          title: const Text('Video'),
                          onTap: () => Navigator.pop(sheet, 'video')),
                    ]))));
    if (choice != null) await _pickMedia(choice == 'video');
  }

  Future<void> _post() async {
    if (busy) return;
    final text = _composer.text.trim();
    if (text.isEmpty && _media == null) {
      snack(context, 'Write something or add a picture/video.');
      return;
    }
    setState(() => busy = true);
    try {
      String? imageKey;
      String? posterKey;
      if (_media != null) {
        final up = await uploadLiteMedia(
            _media!.path, 'post', _mediaMime ?? 'image/jpeg');
        imageKey = up.key;
        posterKey = up.posterKey;
      }
      await ApiClient.instance.postJson('/api/clubs/${widget.clubId}/posts', {
        'text': text,
        if (imageKey != null) 'imageKey': imageKey,
        if (posterKey != null) 'posterKey': posterKey,
      });
      _composer.clear();
      if (mounted) {
        setState(() {
          _media = null;
          _mediaMime = null;
        });
        snack(context, 'Posted to ${club?['name'] ?? 'club'}');
      }
      await load();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _memberRow(Map<String, dynamic> m, {bool request = false}) {
    final name = '${m['name'] ?? 'Student'}';
    final sub = [
      if ('${m['class_level'] ?? ''}'.isNotEmpty) '${m['class_level']}',
      if ('${m['school'] ?? ''}'.isNotEmpty) '${m['school']}',
      if ('${m['relation'] ?? ''}'.isNotEmpty) '${m['relation']}',
      if (!request && '${m['role'] ?? ''}' == 'admin') 'Admin',
      if (!request && '${m['role'] ?? ''}' == 'mod') 'Moderator',
    ].join(' - ');
    return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Row(children: [
          InkWell(
              onTap: () => openUserProfile(context, m),
              customBorder: const CircleBorder(),
              child: MsAvatar(
                  name: name,
                  imageUrl: ApiClient.instance.userMedia(m, 'avatar'),
                  radius: 19)),
          const SizedBox(width: 10),
          Expanded(
              child: InkWell(
                  onTap: () => openUserProfile(context, m),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        VerifiedName(
                            name: name,
                            size: 14,
                            badge: hasVerifiedBadge(m),
                            pink: isPinkBadge(name)),
                        if (sub.isNotEmpty)
                          Text(sub,
                              style: const TextStyle(
                                  color: MsColors.muted, fontSize: 11.5),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              softWrap: false),
                      ]))),
          if (request) ...[
            FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: MsColors.yellow,
                    foregroundColor: MsColors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11))),
                onPressed: () => _review(m, true),
                child: const Text('Approve',
                    style: TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 12.5))),
            const SizedBox(width: 6),
            OutlinedButton(
                style: OutlinedButton.styleFrom(
                    foregroundColor: MsColors.red,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: const BorderSide(color: MsColors.red),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11))),
                onPressed: () => _review(m, false),
                child: const Text('Decline',
                    style: TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 12.5))),
          ],
        ]));
  }

  @override
  Widget build(BuildContext c) {
    final clubMap = club ?? {};
    final name = '${clubMap['name'] ?? 'Club'}';
    final official = clubMap['official'] == 1 || clubMap['official'] == true;
    final visibility = '${clubMap['visibility'] ?? 'public'}';
    final approvedMembers = [
      for (final m in members)
        if (m is Map && m['status'] == 'approved') Map<String, dynamic>.from(m)
    ];
    final pendingMembers = [
      for (final m in members)
        if (m is Map && m['status'] == 'pending') Map<String, dynamic>.from(m)
    ];
    return Scaffold(
        bottomNavigationBar: const MsBottomNav(selected: 4),
        body: SafeArea(
            child: RefreshIndicator(
                onRefresh: load,
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
                    children: [
                      _compactHeader(spiral: true, action: _bell(c)),
                      const SizedBox(height: 8),
                      Row(children: [
                        InkWell(
                            onTap: () => Navigator.maybePop(c),
                            customBorder: const CircleBorder(),
                            child: Container(
                                width: 38,
                                height: 38,
                                decoration: msCardDecoration(c, radius: 19),
                                child: const Icon(ExpoIcons.arrow_back_ios_new,
                                    size: 17))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: _fitText(
                                name,
                                const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.6))),
                        _confetti(),
                      ]),
                      const SizedBox(height: 10),
                      if (loading || error != null)
                        LoadState(loading: loading, error: error, onRetry: load)
                      else ...[
                        MsCard(
                            padding: EdgeInsets.zero,
                            radius: 18,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                      borderRadius: const BorderRadius.vertical(
                                          top: Radius.circular(18)),
                                      child: msClubArtwork(clubMap,
                                          width: double.infinity, height: 150)),
                                  Padding(
                                      padding: const EdgeInsets.all(13),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(children: [
                                              Expanded(
                                                  child: Text(name,
                                                      style: const TextStyle(
                                                          fontSize: 20,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          letterSpacing:
                                                              -0.5))),
                                              if (official)
                                                Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 8,
                                                        vertical: 3),
                                                    decoration:
                                                        BoxDecoration(
                                                            color:
                                                                MsColors.black,
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        12)),
                                                    child: const Text(
                                                        'Official',
                                                        style: TextStyle(
                                                            color:
                                                                MsColors.yellow,
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w900))),
                                            ]),
                                            if ('${clubMap['description'] ?? ''}'
                                                .isNotEmpty) ...[
                                              const SizedBox(height: 4),
                                              Text('${clubMap['description']}',
                                                  style: const TextStyle(
                                                      color: MsColors.muted,
                                                      height: 1.35)),
                                            ],
                                            const SizedBox(height: 9),
                                            Wrap(
                                                spacing: 7,
                                                runSpacing: 7,
                                                children: [
                                                  _clubChip(
                                                      ExpoIcons
                                                          .people_alt_outlined,
                                                      '$memberCount members'),
                                                  _clubChip(
                                                      visibility == 'private'
                                                          ? ExpoIcons
                                                              .lock_outline
                                                          : ExpoIcons
                                                              .public_outlined,
                                                      visibility == 'private'
                                                          ? 'Private'
                                                          : 'Public'),
                                                  if (myRole != null &&
                                                      myRole!.isNotEmpty)
                                                    _clubChip(
                                                        ExpoIcons
                                                            .shield_outlined,
                                                        'You: $myRole'),
                                                ]),
                                            const SizedBox(height: 11),
                                            if (msCanInviteToClub(myStatus))
                                              Row(children: [
                                                Expanded(
                                                    child: SizedBox(
                                                        height: 42,
                                                        child:
                                                            OutlinedButton.icon(
                                                          key: const ValueKey(
                                                              'club-invite-friend'),
                                                          style: OutlinedButton.styleFrom(
                                                              foregroundColor:
                                                                  MsColors
                                                                      .black,
                                                              side: const BorderSide(
                                                                  color: MsColors
                                                                      .black),
                                                              shape: RoundedRectangleBorder(
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              13))),
                                                          onPressed: busy
                                                              ? null
                                                              : _inviteFriend,
                                                          icon: const Icon(
                                                              ExpoIcons
                                                                  .person_add_outlined,
                                                              size: 18),
                                                          label: const Text(
                                                              'Invite friend',
                                                              style: TextStyle(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w900)),
                                                        ))),
                                                if (!isCreator) ...[
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                      child: SizedBox(
                                                          height: 42,
                                                          child: OutlinedButton(
                                                              style: OutlinedButton.styleFrom(
                                                                  foregroundColor:
                                                                      MsColors
                                                                          .red,
                                                                  side: const BorderSide(
                                                                      color: MsColors
                                                                          .red),
                                                                  shape: RoundedRectangleBorder(
                                                                      borderRadius:
                                                                          BorderRadius.circular(
                                                                              13))),
                                                              onPressed: busy
                                                                  ? null
                                                                  : _leave,
                                                              child: const Text(
                                                                  'Leave club',
                                                                  style: TextStyle(
                                                                      fontWeight:
                                                                          FontWeight.w900))))),
                                                ],
                                              ])
                                            else if (myStatus == 'invited')
                                              Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    const Text(
                                                        'You were invited to this club. Accept the invitation to see its posts and members.',
                                                        style: TextStyle(
                                                            color:
                                                                MsColors.muted,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w700)),
                                                    const SizedBox(height: 10),
                                                    Row(children: [
                                                      Expanded(
                                                          child: SizedBox(
                                                              height: 42,
                                                              child: FilledButton(
                                                                  key: const ValueKey(
                                                                      'club-accept-invitation'),
                                                                  style: FilledButton.styleFrom(
                                                                      backgroundColor:
                                                                          MsColors
                                                                              .yellow,
                                                                      foregroundColor:
                                                                          MsColors
                                                                              .black,
                                                                      shape: RoundedRectangleBorder(
                                                                          borderRadius: BorderRadius.circular(
                                                                              13))),
                                                                  onPressed: busy
                                                                      ? null
                                                                      : () => _respondInvite(
                                                                          true),
                                                                  child: const Text(
                                                                      'Accept invitation',
                                                                      style: TextStyle(
                                                                          fontWeight: FontWeight.w900))))),
                                                      const SizedBox(width: 8),
                                                      Expanded(
                                                          child: SizedBox(
                                                              height: 42,
                                                              child: OutlinedButton(
                                                                  key: const ValueKey(
                                                                      'club-decline-invitation'),
                                                                  style: OutlinedButton.styleFrom(
                                                                      foregroundColor:
                                                                          MsColors
                                                                              .black,
                                                                      shape: RoundedRectangleBorder(
                                                                          borderRadius: BorderRadius.circular(
                                                                              13))),
                                                                  onPressed: busy
                                                                      ? null
                                                                      : () => _respondInvite(
                                                                          false),
                                                                  child: const Text(
                                                                      'Decline',
                                                                      style: TextStyle(
                                                                          fontWeight:
                                                                              FontWeight.w900))))),
                                                    ]),
                                                  ])
                                            else if (myStatus == 'pending')
                                              Row(children: [
                                                const Expanded(
                                                    child: Text(
                                                        'Request pending. The club admin will review it.',
                                                        style: TextStyle(
                                                            color:
                                                                MsColors.muted,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w700))),
                                                OutlinedButton(
                                                    onPressed: busy
                                                        ? null
                                                        : () => _leave(
                                                            withdraw: true),
                                                    child:
                                                        const Text('Withdraw')),
                                              ])
                                            else if (!isMember)
                                              SizedBox(
                                                  width: double.infinity,
                                                  height: 42,
                                                  child: FilledButton(
                                                      style: FilledButton.styleFrom(
                                                          backgroundColor:
                                                              MsColors.yellow,
                                                          foregroundColor:
                                                              MsColors.black,
                                                          shape: RoundedRectangleBorder(
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          13))),
                                                      onPressed:
                                                          busy ? null : _join,
                                                      child: Text(
                                                          busy
                                                              ? 'Joining...'
                                                              : 'Join club',
                                                          style: const TextStyle(
                                                              fontWeight:
                                                                  FontWeight.w900)))),
                                          ])),
                                ])),
                        if (isAdmin && pendingMembers.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          const Text('Join requests',
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 8),
                          MsCard(
                              padding: const EdgeInsets.all(13),
                              radius: 16,
                              child: Column(children: [
                                for (final m in pendingMembers)
                                  _memberRow(m, request: true),
                              ])),
                        ],
                        const SizedBox(height: 14),
                        Text('Members ($memberCount)',
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 8),
                        MsCard(
                            padding: const EdgeInsets.all(13),
                            radius: 16,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                      'For privacy, you only see members who are your friends, friends of friends, classmates or schoolmates. The total count includes everybody.',
                                      style: TextStyle(
                                          color: MsColors.muted,
                                          fontSize: 12,
                                          height: 1.35)),
                                  const SizedBox(height: 10),
                                  if (approvedMembers.isEmpty)
                                    const Text('No members to show yet.',
                                        style: TextStyle(color: MsColors.muted))
                                  else
                                    for (final m in approvedMembers)
                                      _memberRow(m),
                                ])),
                        if (isMember) ...[
                          const SizedBox(height: 14),
                          MsCard(
                              padding: const EdgeInsets.all(12),
                              radius: 16,
                              child: Column(children: [
                                Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      MsAvatar(
                                          name: ApiClient.instance.myName,
                                          imageUrl: ApiClient.instance
                                              .userMedia(
                                                  ApiClient.instance.user,
                                                  'avatar'),
                                          radius: 19),
                                      const SizedBox(width: 9),
                                      Expanded(
                                          child: TextField(
                                              controller: _composer,
                                              maxLength: 1000,
                                              minLines: 1,
                                              maxLines: 4,
                                              decoration: InputDecoration(
                                                  hintText:
                                                      'Share with $name...',
                                                  counterText: '',
                                                  border: InputBorder.none,
                                                  enabledBorder:
                                                      InputBorder.none,
                                                  focusedBorder:
                                                      InputBorder.none))),
                                    ]),
                                if (_media != null) ...[
                                  const SizedBox(height: 8),
                                  Row(children: [
                                    const Icon(ExpoIcons.image_outlined,
                                        size: 18),
                                    const SizedBox(width: 7),
                                    Expanded(
                                        child: Text(_media!.name,
                                            overflow: TextOverflow.ellipsis,
                                            maxLines: 1,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12.5))),
                                    IconButton(
                                        icon: const Icon(ExpoIcons.close,
                                            size: 18),
                                        onPressed: () => setState(() {
                                              _media = null;
                                              _mediaMime = null;
                                            })),
                                  ]),
                                ],
                                const SizedBox(height: 6),
                                Row(children: [
                                  TextButton.icon(
                                      onPressed: busy ? null : _pickMediaSheet,
                                      icon: const Icon(ExpoIcons.image_outlined,
                                          size: 18),
                                      label: const Text('Photo / video')),
                                  const Spacer(),
                                  FilledButton(
                                      style: FilledButton.styleFrom(
                                          backgroundColor: MsColors.black,
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12))),
                                      onPressed: busy ? null : _post,
                                      child: Text(busy ? 'Posting...' : 'Post',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w900))),
                                ]),
                              ])),
                        ],
                        const SizedBox(height: 14),
                        const Text('Club posts',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 8),
                        if (posts.isEmpty)
                          MsCard(
                              padding: const EdgeInsets.all(16),
                              radius: 16,
                              child: Text(
                                  isMember
                                      ? 'No posts yet. Start the conversation.'
                                      : 'No posts yet.',
                                  textAlign: TextAlign.center,
                                  style:
                                      const TextStyle(color: MsColors.muted)))
                        else
                          for (final raw in posts) ...[
                            if (raw is Map)
                              _ClubPostCard(
                                  post: Map<String, dynamic>.from(raw),
                                  clubName: name,
                                  isMember: isMember,
                                  onChanged: load),
                            const SizedBox(height: 10),
                          ],
                      ],
                    ]))));
  }

  Widget _clubChip(IconData icon, String label) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
          color: MsColors.grey, borderRadius: BorderRadius.circular(14)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14),
        const SizedBox(width: 5),
        Text(label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
      ]));
}

/// Invite friend picker: the member's real friends from
/// /api/friends, searchable on the phone (no extra
/// requests), each Invite posting {userId} to the existing
/// /api/clubs/:id/invite, exactly like the PWA inviteToClub.
/// Friends already in the club or already pending show
/// that state instead of a dead Invite button.
class _ClubInviteSheet extends StatefulWidget {
  final String clubId;
  final String clubName;
  final List<dynamic> members;
  const _ClubInviteSheet(
      {required this.clubId, required this.clubName, required this.members});
  @override
  State<_ClubInviteSheet> createState() => _ClubInviteSheetState();
}

class _ClubInviteSheetState extends State<_ClubInviteSheet> {
  List<Map<String, dynamic>> friends = [];
  bool loading = true;
  String? error;
  String query = '';
  final Set<String> invited = {};
  final Set<String> inviting = {};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await ApiClient.instance.getJson('/api/friends') as Map;
      friends = [
        for (final raw in (r['friends'] as List?) ?? [])
          if (raw is Map) Map<String, dynamic>.from(raw)
      ];
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _invite(Map<String, dynamic> friend) async {
    final id = '${friend['id'] ?? ''}';
    if (id.isEmpty || inviting.contains(id) || invited.contains(id)) {
      return;
    }
    setState(() => inviting.add(id));
    try {
      await ApiClient.instance
          .postJson('/api/clubs/${widget.clubId}/invite', {'userId': id});
      if (!mounted) return;
      setState(() {
        inviting.remove(id);
        invited.add(id);
      });
      snack(context, 'Invite sent.');
    } catch (e) {
      if (!mounted) return;
      setState(() => inviting.remove(id));
      snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext c) {
    final shown = [
      for (final f in friends)
        if (query.isEmpty ||
            '${f['name'] ?? ''}'.toLowerCase().contains(query.toLowerCase()))
          f
    ];
    return SafeArea(
        child: Padding(
            padding: EdgeInsets.fromLTRB(
                16, 2, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Invite friend',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 3),
                  Text('Invite a friend to ${widget.clubName}.',
                      style: const TextStyle(
                          color: MsColors.muted, fontSize: 12.5)),
                  const SizedBox(height: 12),
                  if (loading)
                    const Padding(
                        padding: EdgeInsets.symmetric(vertical: 26),
                        child: Center(
                            child: CircularProgressIndicator(
                                color: MsColors.black)))
                  else if (error != null) ...[
                    Text(error!,
                        style: const TextStyle(
                            color: MsColors.muted,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: MsColors.black,
                            foregroundColor: Colors.white),
                        onPressed: load,
                        child: const Text('Try again')),
                  ] else if (friends.isEmpty)
                    const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Text('Add friends first.',
                            style: TextStyle(
                                color: MsColors.muted,
                                fontWeight: FontWeight.w700)))
                  else ...[
                    TextField(
                        key: const ValueKey('club-invite-search'),
                        onChanged: (v) => setState(() => query = v),
                        textInputAction: TextInputAction.search,
                        decoration: const InputDecoration(
                            hintText: 'Search friends',
                            prefixIcon: Icon(ExpoIcons.search, size: 19),
                            isDense: true)),
                    const SizedBox(height: 8),
                    if (shown.isEmpty)
                      const Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Text('No friends match.',
                              style: TextStyle(
                                  color: MsColors.muted,
                                  fontWeight: FontWeight.w700)))
                    else
                      ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 380),
                          child: ListView.builder(
                              shrinkWrap: true,
                              itemCount: shown.length,
                              itemBuilder: (_, i) {
                                final f = shown[i];
                                final id = '${f['id'] ?? ''}';
                                final name = '${f['name'] ?? 'Student'}';
                                final state =
                                    msClubInviteState(id, widget.members);
                                final sub = [
                                  if ('${f['class_level'] ?? f['classLevel'] ?? ''}'
                                      .isNotEmpty)
                                    '${f['class_level'] ?? f['classLevel']}',
                                  if ('${f['school'] ?? ''}'.isNotEmpty)
                                    '${f['school']}',
                                ].join(' - ');
                                final done =
                                    invited.contains(id) || state != null;
                                final label = invited.contains(id)
                                    ? 'Invited'
                                    : state == 'member'
                                        ? 'Member'
                                        : state == 'invited'
                                            ? 'Invited'
                                            : state == 'pending'
                                                ? 'Pending'
                                                : inviting.contains(id)
                                                    ? 'Inviting...'
                                                    : 'Invite';
                                return Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 6),
                                    child: Row(children: [
                                      MsAvatar(
                                          name: name,
                                          imageUrl: ApiClient.instance
                                              .userMedia(f, 'avatar'),
                                          radius: 21),
                                      const SizedBox(width: 10),
                                      Expanded(
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                            VerifiedName(
                                                name: name,
                                                size: 14.5,
                                                badge: hasVerifiedBadge(f),
                                                pink: isPinkBadge(name)),
                                            if (sub.isNotEmpty)
                                              Text(sub,
                                                  style: const TextStyle(
                                                      color: MsColors.muted,
                                                      fontSize: 11.5),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  maxLines: 1,
                                                  softWrap: false),
                                          ])),
                                      const SizedBox(width: 8),
                                      FilledButton(
                                          key: ValueKey('club-invite-$id'),
                                          style: FilledButton.styleFrom(
                                              backgroundColor: done
                                                  ? MsColors.grey
                                                  : MsColors.black,
                                              foregroundColor: done
                                                  ? MsColors.muted
                                                  : MsColors.yellow,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 14),
                                              minimumSize: const Size(0, 36),
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999))),
                                          onPressed:
                                              done || inviting.contains(id)
                                                  ? null
                                                  : () => _invite(f),
                                          child: Text(label,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 12.5))),
                                    ]));
                              })),
                  ],
                ])));
  }
}

/// One club post with its real club endpoints: like, comments,
/// save, report and edit own caption. Feed PostCard actions
/// point at /api/posts, so club posts get their own card in
/// the same approved visual language.
class _ClubPostCard extends StatefulWidget {
  final Map<String, dynamic> post;
  final String clubName;
  final bool isMember;
  final VoidCallback onChanged;
  const _ClubPostCard(
      {required this.post,
      required this.clubName,
      required this.isMember,
      required this.onChanged});
  @override
  State<_ClubPostCard> createState() => _ClubPostCardState();
}

class _ClubPostCardState extends State<_ClubPostCard> {
  late bool liked;
  late int likes;
  late bool saved;
  late String text;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    liked = widget.post['liked'] == 1 || widget.post['liked'] == true;
    likes = (widget.post['likes'] as num?)?.toInt() ?? 0;
    saved = widget.post['saved'] == 1 || widget.post['saved'] == true;
    text = '${widget.post['text'] ?? ''}';
  }

  String get id => '${widget.post['id']}';
  bool get own =>
      '${widget.post['user_id'] ?? ''}' == ApiClient.instance.myId &&
      ApiClient.instance.myId.isNotEmpty;

  Future<void> _like() async {
    if (busy) return;
    setState(() {
      busy = true;
      liked = !liked;
      likes += liked ? 1 : -1;
      if (likes < 0) likes = 0;
    });
    try {
      final r =
          await ApiClient.instance.postJson('/api/club-posts/$id/like') as Map;
      if (mounted) {
        setState(() {
          final serverLiked = r['liked'] == true;
          if (serverLiked != liked) {
            likes += serverLiked ? 1 : -1;
            if (likes < 0) likes = 0;
            liked = serverLiked;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          liked = !liked;
          likes += liked ? 1 : -1;
          if (likes < 0) likes = 0;
        });
        snack(context, '$e');
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _save() async {
    try {
      final r =
          await ApiClient.instance.postJson('/api/club-posts/$id/save') as Map;
      if (mounted) {
        setState(() => saved = r['saved'] == true);
        snack(context, saved ? 'Saved' : 'Removed from saved');
      }
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  Future<void> _report() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
              title: const Text('Report this post?',
                  style: TextStyle(fontWeight: FontWeight.w900)),
              content: const Text(
                  'Admins will review it against Community Standards.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(d, false),
                    child: const Text('Cancel')),
                FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: MsColors.red,
                        foregroundColor: Colors.white),
                    onPressed: () => Navigator.pop(d, true),
                    child: const Text('Report')),
              ],
            ));
    if (ok != true || !mounted) return;
    try {
      await ApiClient.instance.postJson('/api/club-posts/$id/report',
          {'reason': 'Against community standards'});
      if (mounted) snack(context, 'Reported. Thank you for keeping us safe.');
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  Future<void> _edit() async {
    final ctl = TextEditingController(text: text);
    final next = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
              title: const Text('Edit caption',
                  style: TextStyle(fontWeight: FontWeight.w900)),
              content: TextField(
                  controller: ctl,
                  maxLength: 1000,
                  maxLines: 4,
                  autofocus: true,
                  decoration:
                      const InputDecoration(hintText: 'Write a caption')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(d),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(d, ctl.text.trim()),
                    child: const Text('Save')),
              ],
            ));
    Future.delayed(const Duration(milliseconds: 400), () => ctl.dispose());
    if (next == null || next == text || !mounted) return;
    try {
      await ApiClient.instance.patchJson('/api/club-posts/$id', {'text': next});
      if (mounted) setState(() => text = next);
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  Future<void> _comments() async {
    await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) =>
            _ClubCommentsSheet(postId: id, isMember: widget.isMember));
    widget.onChanged();
  }

  @override
  Widget build(BuildContext c) {
    final p = widget.post;
    final name = '${p['name'] ?? 'Student'}';
    final imageKey = '${p['image_key'] ?? ''}';
    final mediaUrl =
        imageKey.isEmpty ? '' : ApiClient.instance.mediaUrl('/media/$imageKey');
    final isVideo =
        RegExp(r'\.(mp4|webm|mov)$', caseSensitive: false).hasMatch(imageKey);
    final posterKey = '${p['poster_key'] ?? ''}';
    final sub = [
      if ('${p['class_level'] ?? ''}'.isNotEmpty) '${p['class_level']}',
      if ('${p['school'] ?? ''}'.isNotEmpty) '${p['school']}',
    ].join(' - ');
    return MsCard(
        padding: const EdgeInsets.all(13),
        radius: 18,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            InkWell(
                onTap: () => openUserProfile(c, p),
                customBorder: const CircleBorder(),
                child: MsAvatar(
                    name: name,
                    imageUrl: ApiClient.instance.userMedia(p, 'avatar'),
                    radius: 20)),
            const SizedBox(width: 10),
            Expanded(
                child: InkWell(
                    onTap: () => openUserProfile(c, p),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          VerifiedName(
                              name: name,
                              size: 14.5,
                              badge: hasVerifiedBadge(p),
                              pink: isPinkBadge(name)),
                          if (sub.isNotEmpty)
                            Text(sub,
                                style: const TextStyle(
                                    color: MsColors.muted, fontSize: 11.5),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                softWrap: false),
                          Text(
                              '${timeAgo(p['created_at'])} - ${widget.clubName}',
                              style: const TextStyle(
                                  color: MsColors.muted, fontSize: 11.5),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              softWrap: false),
                        ]))),
            PopupMenuButton<String>(
                icon: const Icon(ExpoIcons.more_horiz, size: 20),
                onSelected: (v) {
                  if (v == 'edit') _edit();
                  if (v == 'save') _save();
                  if (v == 'report') _report();
                },
                itemBuilder: (_) => [
                      if (own)
                        const PopupMenuItem(
                            value: 'edit', child: Text('Edit caption')),
                      PopupMenuItem(
                          value: 'save',
                          child: Text(saved ? 'Saved' : 'Save post')),
                      if (!own)
                        const PopupMenuItem(
                            value: 'report', child: Text('Report post')),
                    ]),
          ]),
          if (text.isNotEmpty) ...[
            const SizedBox(height: 9),
            Text(text, style: const TextStyle(height: 1.4, fontSize: 14.5)),
          ],
          if (mediaUrl.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: isVideo
                    ? PostVideo(
                        resumeId: 'club-post:$id',
                        url: mediaUrl,
                        posterUrl: posterKey.isEmpty
                            ? ''
                            : ApiClient.instance.mediaUrl('/media/$posterKey'))
                    : MsCachedImage(
                        url: ApiClient.instance
                            .mediaUrl('/media/$imageKey?v=feed'),
                        width: double.infinity,
                        height: 260,
                        fit: BoxFit.cover,
                        decodeWidth: 720)),
          ],
          const SizedBox(height: 10),
          Row(children: [
            InkWell(
                onTap: _like,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(
                          liked
                              ? ExpoIcons.favorite
                              : ExpoIcons.favorite_border,
                          size: 20,
                          color: liked ? MsColors.red : null),
                      const SizedBox(width: 5),
                      Text('$likes',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]))),
            const SizedBox(width: 8),
            InkWell(
                onTap: _comments,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(ExpoIcons.chat_bubble_outline, size: 20),
                      const SizedBox(width: 5),
                      Text('${p['comments'] ?? 0}',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]))),
            const Spacer(),
            IconButton(
                icon: Icon(
                    saved
                        ? ExpoIcons.bookmark
                        : ExpoIcons.bookmark_border_rounded,
                    size: 21),
                onPressed: _save),
          ]),
        ]));
  }
}

class _ClubCommentsSheet extends StatefulWidget {
  final String postId;
  final bool isMember;
  const _ClubCommentsSheet({required this.postId, required this.isMember});
  @override
  State<_ClubCommentsSheet> createState() => _ClubCommentsSheetState();
}

class _ClubCommentsSheetState extends State<_ClubCommentsSheet> {
  List<dynamic> comments = [];
  bool loading = true;
  String? error;
  bool busy = false;
  // Feature 5: club comment ids with a delete in flight.
  final Set<String> deletingCommentIds = {};
  final _ctl = TextEditingController();

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final r = await ApiClient.instance
          .getJson('/api/club-posts/${widget.postId}/comments') as Map;
      comments = (r['comments'] as List?) ?? [];
      error = null;
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _send() async {
    final text = _ctl.text.trim();
    if (text.isEmpty || busy) return;
    setState(() => busy = true);
    try {
      await ApiClient.instance.postJson(
          '/api/club-posts/${widget.postId}/comments', {'text': text});
      _ctl.clear();
      await load();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  /// Feature 5: delete own club comment within 24 hours,
  /// same rule and endpoint shape as post comments.
  Future<void> _deleteComment(Map<String, dynamic> m) async {
    final id = '${m['id'] ?? ''}';
    if (id.isEmpty || deletingCommentIds.contains(id)) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
              title: const Text('Delete comment?',
                  style: TextStyle(fontWeight: FontWeight.w900)),
              content: const Text('This cannot be undone.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(d, false),
                    child: const Text('Cancel')),
                FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: MsColors.red,
                        foregroundColor: Colors.white),
                    onPressed: () => Navigator.pop(d, true),
                    child: const Text('Delete')),
              ],
            ));
    if (ok != true || !mounted) return;
    if (deletingCommentIds.contains(id)) return;
    setState(() => deletingCommentIds.add(id));
    try {
      await ApiClient.instance.deleteJson('/api/club-comments/$id');
      if (!mounted) return;
      setState(() => comments.removeWhere(
          (raw) => raw is Map && '${raw['id']}' == id));
      snack(context, 'Comment deleted.');
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.status == 410) {
        setState(() {
          for (final raw in comments) {
            if (raw is Map && '${raw['id']}' == id) {
              raw['canDelete'] = false;
            }
          }
        });
      }
      snack(context, '$e');
    } finally {
      if (mounted) setState(() => deletingCommentIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext c) => SafeArea(
      child: Padding(
          padding: EdgeInsets.fromLTRB(
              16, 2, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Comments',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 380),
                    child: loading || error != null
                        ? LoadState(
                            loading: loading, error: error, onRetry: load)
                        : comments.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 18),
                                child: Text('No comments yet.',
                                    style: TextStyle(color: MsColors.muted)))
                            : ListView.builder(
                                shrinkWrap: true,
                                itemCount: comments.length,
                                itemBuilder: (_, i) {
                                  final m = Map<String, dynamic>.from(
                                      comments[i] as Map);
                                  final name = '${m['name'] ?? 'Student'}';
                                  return Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 11),
                                      child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            MsAvatar(
                                                name: name,
                                                imageUrl: ApiClient.instance
                                                    .userMedia(m, 'avatar'),
                                                radius: 17),
                                            const SizedBox(width: 9),
                                            Expanded(
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                  VerifiedName(
                                                      name: name,
                                                      size: 13.5,
                                                      badge:
                                                          hasVerifiedBadge(m),
                                                      pink: isPinkBadge(name)),
                                                  // Clickable @tags,
                                                  // like PWA club
                                                  // comments.
                                                  MsMentionText(
                                                      '${m['text'] ?? ''}',
                                                      source: m,
                                                      style: const TextStyle(
                                                          height: 1.35)),
                                                  Row(children: [
                                                    Text(
                                                        timeAgo(
                                                            m['created_at']),
                                                        style: const TextStyle(
                                                            color:
                                                                MsColors.muted,
                                                            fontSize: 11)),
                                                    if (commentCanDelete(
                                                        m,
                                                        ApiClient
                                                            .instance.myId))
                                                      InkWell(
                                                        key: ValueKey(
                                                            'club-comment-delete-${m['id']}'),
                                                        onTap: deletingCommentIds
                                                                .contains(
                                                                    '${m['id']}')
                                                            ? null
                                                            : () =>
                                                                _deleteComment(
                                                                    m),
                                                        child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal: 6,
                                                                  vertical: 3),
                                                          child: Text(
                                                              deletingCommentIds
                                                                      .contains(
                                                                          '${m['id']}')
                                                                  ? 'Deleting...'
                                                                  : 'Delete',
                                                              style: TextStyle(
                                                                  color: deletingCommentIds
                                                                          .contains(
                                                                              '${m['id']}')
                                                                      ? MsColors
                                                                          .muted
                                                                      : MsColors
                                                                          .red,
                                                                  fontSize: 11.5,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700)),
                                                        ),
                                                      ),
                                                  ]),
                                                ])),
                                          ]));
                                })),
                const SizedBox(height: 10),
                if (widget.isMember)
                  Row(children: [
                    Expanded(
                        child: TextField(
                            controller: _ctl,
                            maxLength: 500,
                            decoration: const InputDecoration(
                                hintText: 'Write a comment...',
                                counterText: '',
                                isDense: true))),
                    const SizedBox(width: 8),
                    FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: MsColors.black,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12))),
                        onPressed: busy ? null : _send,
                        child: const Text('Send',
                            style: TextStyle(fontWeight: FontWeight.w900))),
                  ])
                else
                  const Text('Join the club to comment.',
                      style: TextStyle(color: MsColors.muted)),
              ])));
}

String _noteDesc(String s) {
  final n = s.toLowerCase();
  if (n.contains('math')) return 'Algebra, Geometry, Calculus & more';
  if (n.contains('english') && !n.contains('literature'))
    return 'Comprehension, Grammar & Essay Writing';
  if (n.contains('literature')) return 'Prose, Poetry, Drama & Set Texts';
  if (n.contains('biolog')) return 'Cells, Genetics, Ecology & Human Systems';
  if (n.contains('chem')) return 'Atomic Structure, Acids, Reactions & More';
  if (n.contains('phys')) return 'Mechanics, Light, Electricity & Waves';
  if (n.contains('geograph')) return 'Maps, Climate, Landforms & Regions';
  if (n.contains('government') || n.contains('civic'))
    return 'Constitution, Democracy & Governance';
  if (n.contains('econom')) return 'Markets, Demand, Supply & Trade';
  if (n.contains('computer')) return 'Hardware, Software & Programming';
  if (n.contains('agric')) return 'Crops, Livestock & Farm Management';
  return 'Quality notes, past questions & answers';
}

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});
  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  Map<String, dynamic> data = {};
  bool loading = true;
  String? error;
  String query = '';
  String filter = 'All';
  static const filters = ['All', 'WAEC', 'NECO', 'JAMB'];
  static const exams = ['WAEC', 'NECO', 'JAMB'];
  final Set<String> starred = {};
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final raw = await rootBundle.loadString('assets/data/pastquestions.json');
      data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  // Correction 1 (Zenas): exactly like the PWA. Grouped Science /
  // Arts / Commercial departments, every subject with ALL its
  // WAEC, NECO and JAMB years, never one year per subject.
  // 143 download placements across the three departments.
  List<Map<String, dynamic>> get departments =>
      ((data['departments'] as List?) ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
  Map<String, dynamic> get pdfs =>
      Map<String, dynamic>.from((data['pdfs'] as Map?) ?? {});
  List<Map<String, dynamic>> linksFor(String exam, String subject) {
    final bySubject = pdfs[exam];
    if (bySubject is! Map) return [];
    final list = bySubject[subject];
    if (list is! List) return [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  int get totalNotes {
    var n = 0;
    for (final d in departments) {
      for (final s in ((d['subjects'] as List?) ?? [])) {
        for (final e in exams) n += linksFor(e, '$s').length;
      }
    }
    return n;
  }

  Future<void> openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null && uri.hasScheme && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) snack(context, 'Download link unavailable');
  }

  Color colorOf(String subject) {
    final n = subject.toLowerCase();
    if (n.contains('math') || n.contains('phys')) return MsColors.yellow;
    if (n.contains('english') || n.contains('literature')) return MsColors.red;
    if (n.contains('biolog') || n.contains('agric')) return MsColors.green;
    if (n.contains('chem')) return MsColors.black;
    const cols = [
      MsColors.yellow,
      MsColors.red,
      MsColors.green,
      MsColors.black
    ];
    return cols[subject.hashCode.abs() % cols.length];
  }

  String? bookArt(String subject) {
    final n = subject.toLowerCase();
    if (n.contains('further')) return null;
    if (n.contains('math')) return 'assets/art/book-mathematics.png';
    if (n.contains('literature')) return 'assets/art/book-literature.png';
    if (n.contains('english')) return 'assets/art/book-english.png';
    if (n.contains('biolog')) return 'assets/art/book-biology.png';
    if (n.contains('chem')) return 'assets/art/book-chemistry.png';
    if (n.contains('phys')) return 'assets/art/book-physics.png';
    return null;
  }

  IconData iconOf(String subject) {
    final n = subject.toLowerCase();
    if (n.contains('math')) return ExpoIcons.calculate_outlined;
    if (n.contains('english') || n.contains('literature'))
      return ExpoIcons.auto_stories_outlined;
    if (n.contains('biolog') || n.contains('agric'))
      return ExpoIcons.eco_outlined;
    if (n.contains('chem')) return ExpoIcons.science_outlined;
    if (n.contains('phys')) return ExpoIcons.bolt_outlined;
    if (n.contains('geograph')) return ExpoIcons.public_outlined;
    if (n.contains('government') || n.contains('civic'))
      return ExpoIcons.account_balance_outlined;
    if (n.contains('econom')) return ExpoIcons.trending_up;
    if (n.contains('computer')) return ExpoIcons.computer_outlined;
    return ExpoIcons.menu_book_outlined;
  }

  Widget _yearChip(String year, String url) => InkWell(
      onTap: () => openUrl(url),
      borderRadius: BorderRadius.circular(14),
      child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
              color: const Color(0xFFFFF6DC),
              borderRadius: BorderRadius.circular(14),
              border:
                  Border.all(color: MsColors.yellow.withValues(alpha: 0.7))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(ExpoIcons.file_download_outlined,
                size: 13, color: MsColors.black),
            const SizedBox(width: 4),
            Text(year,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: MsColors.black)),
          ])));
  Widget _subjectCard(BuildContext c, String subject) {
    final col = colorOf(subject);
    final shownExams = filter == 'All' ? exams : [filter];
    var count = 0;
    for (final e in exams) count += linksFor(e, subject).length;
    return MsCard(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        radius: 16,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                if (bookArt(subject) != null)
                  ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(bookArt(subject)!,
                          width: 44, height: 50, fit: BoxFit.cover))
                else
                  _bookTile(col, iconOf(subject)),
                const SizedBox(width: 10),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                      _fitText(
                          subject,
                          const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.3,
                              height: 1.1)),
                      const SizedBox(height: 3),
                      Text(
                          count == 0
                              ? 'Coming soon'
                              : '${_noteDesc(subject)} - $count PDFs',
                          style: const TextStyle(
                              color: MsColors.muted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700)),
                    ])),
                InkWell(
                    onTap: () => setState(() => starred.contains(subject)
                        ? starred.remove(subject)
                        : starred.add(subject)),
                    customBorder: const CircleBorder(),
                    child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                            starred.contains(subject)
                                ? ExpoIcons.star_rounded
                                : ExpoIcons.star_border_rounded,
                            color: MsColors.yellow,
                            size: 20))),
              ]),
              for (final exam in shownExams) ...[
                const SizedBox(height: 8),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                      width: 46,
                      child: Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(exam,
                              style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.4)))),
                  Expanded(
                      child: linksFor(exam, subject).isEmpty
                          ? const Padding(
                              padding: EdgeInsets.only(top: 5),
                              child: Text('Coming soon',
                                  style: TextStyle(
                                      color: MsColors.muted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700)))
                          : Wrap(spacing: 6, runSpacing: 6, children: [
                              for (final link in linksFor(exam, subject))
                                _yearChip('${link['year']}', '${link['url']}'),
                            ])),
                ]),
              ],
            ]));
  }

  @override
  Widget build(BuildContext c) {
    final q = query.toLowerCase();
    bool subjectShown(String s) =>
        s.toLowerCase().contains(q) &&
        (filter == 'All' || linksFor(filter, s).isNotEmpty);
    final groups = [
      for (final d in departments)
        if (((d['subjects'] as List?) ?? []).any((s) => subjectShown('$s')))
          (
            d,
            ((d['subjects'] as List?) ?? [])
                .map((s) => '$s')
                .where(subjectShown)
                .toList()
          ),
    ];
    return Scaffold(
        bottomNavigationBar: const MsBottomNav(selected: 0),
        body: SafeArea(
            child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                children: [
              _compactHeader(
                  spiral: true,
                  subtitle: 'Learn  \u2022  Share  \u2022  Grow',
                  actionWidth: 88,
                  action: Row(mainAxisSize: MainAxisSize.min, children: [
                    MsIconButton(
                        icon: ExpoIcons.bookmark_border_rounded,
                        onTap: () => Navigator.push(
                            c,
                            MaterialPageRoute(
                                builder: (_) => const GenericListScreen(
                                    title: 'Saved and Study Library',
                                    path: '/api/saved',
                                    listKey: 'posts',
                                    emptyText: 'No saved posts yet.')))),
                    const SizedBox(width: 10),
                    _bell(c),
                  ])),
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                const Expanded(
                    child: Text('Notes Library',
                        style: TextStyle(
                            fontSize: 29,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -1))),
                Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                    decoration: BoxDecoration(
                        color: const Color(0xFFFFF0C2),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: const [
                          BoxShadow(
                              color: Color(0x14000000),
                              blurRadius: 14,
                              offset: Offset(0, 6))
                        ]),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(ExpoIcons.menu_book_outlined,
                          size: 17, color: MsColors.black),
                      const SizedBox(width: 6),
                      Text('$totalNotes Notes',
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: MsColors.black)),
                      const SizedBox(width: 5),
                      Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                              color: MsColors.green, shape: BoxShape.circle))
                    ])),
              ]),
              const SizedBox(height: 4),
              const Text(
                  'WAEC, NECO and JAMB past questions in PDF - tap a year to download.',
                  style: TextStyle(color: MsColors.muted, fontSize: 13.5)),
              const SizedBox(height: 9),
              _searchBox(
                  c,
                  'Search notes and subjects',
                  Container(
                      margin: const EdgeInsets.all(4),
                      width: 36,
                      decoration: const BoxDecoration(
                          color: MsColors.yellow, shape: BoxShape.circle),
                      child: const Icon(ExpoIcons.tune,
                          size: 19, color: MsColors.black)),
                  (v) => setState(() => query = v)),
              const SizedBox(height: 8),
              SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final f in filters)
                      Padding(
                          padding: const EdgeInsets.only(right: 7),
                          child: InkWell(
                              onTap: () => setState(() => filter = f),
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 7),
                                  decoration: filter == f
                                      ? BoxDecoration(
                                          color: MsColors.black,
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          boxShadow: const [
                                              BoxShadow(
                                                  color: Color(0x26000000),
                                                  blurRadius: 12,
                                                  offset: Offset(0, 5))
                                            ])
                                      : msCardDecoration(c, radius: 20),
                                  child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (f == 'All') ...[
                                          Icon(ExpoIcons.grid_view_rounded,
                                              size: 15,
                                              color: filter == f
                                                  ? Colors.white
                                                  : null),
                                          const SizedBox(width: 6)
                                        ],
                                        Text(f,
                                            style: TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 13,
                                                color: filter == f
                                                    ? Colors.white
                                                    : null)),
                                      ])))),
                  ])),
              const SizedBox(height: 9),
              if (loading || error != null)
                LoadState(loading: loading, error: error, onRetry: load)
              else if (groups.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('No notes match yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: MsColors.muted)))
              else
                for (final g in groups) ...[
                  Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 8),
                      child: Row(children: [
                        Container(
                            width: 5,
                            height: 20,
                            decoration: BoxDecoration(
                                color: MsColors.yellow,
                                borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 8),
                        Text('${g.$1['name']}',
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.4)),
                        const SizedBox(width: 8),
                        Text('${g.$2.length} subjects',
                            style: const TextStyle(
                                color: MsColors.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w700)),
                      ])),
                  for (final subject in g.$2) ...[
                    _subjectCard(c, subject),
                    const SizedBox(height: 7),
                  ],
                ],
            ])));
  }
}

/// Correction 9: the invite link uses @username like the
/// PWA, never the raw account UUID. Username comes from the
/// profile fields when present, else it is derived from the
/// name exactly like msProfileUsername; the UUID is only a
/// last fallback when there is no name at all. A server link
/// that already carries @username is kept as sent.
String msInviteLink(Map? user, {String? serverLink}) {
  final link = (serverLink ?? '').trim();
  if (link.contains('/invite/@')) return link;
  final u = user ?? const {};
  var username = '';
  for (final key in const ['username', 'userName', 'tag', 'handle']) {
    final v = '${u[key] ?? ''}'.trim().replaceFirst(RegExp(r'^@'), '');
    if (v.isNotEmpty && v != 'null') {
      username = v;
      break;
    }
  }
  if (username.isEmpty) {
    username = msProfileUsername('${u['name'] ?? ''}');
  }
  if (username.isNotEmpty) {
    return '${ApiClient.base}/invite/@$username';
  }
  final id = '${u['id'] ?? ''}'.trim();
  return id.isEmpty
      ? '${ApiClient.base}/invite'
      : '${ApiClient.base}/invite/$id';
}

/// Students who registered through the invite link, from
/// whichever list key the backend sends. Empty when none.
List<Map<String, dynamic>> msInvitedUsers(Map r) {
  for (final key in const [
    'invited',
    'invitedUsers',
    'invites',
    'referrals',
    'joined',
    'registered'
  ]) {
    final v = r[key];
    if (v is List) {
      return [
        for (final e in v)
          if (e is Map) Map<String, dynamic>.from(e)
      ];
    }
  }
  return const [];
}

class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key});
  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  String info = 'Loading your invite link...';
  List<Map<String, dynamic>> invited = [];
  int invitedCount = 0;
  bool loaded = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await ApiClient.instance.getJson('/api/invite') as Map;
      final map = Map<String, dynamic>.from(r);
      // The backend may also return the inviter profile;
      // prefer it, then the signed-in user, for @username.
      final profile = map['user'] is Map
          ? Map<String, dynamic>.from(map['user'] as Map)
          : ApiClient.instance.user;
      setState(() {
        info = msInviteLink(profile,
            serverLink: '${map['link'] ?? map['url'] ?? ''}');
        invited = msInvitedUsers(map);
        invitedCount = (map['invitedCount'] as num?)?.toInt() ??
            (map['count'] as num?)?.toInt() ??
            invited.length;
        loaded = true;
      });
    } catch (_) {
      setState(() {
        info = msInviteLink(ApiClient.instance.user);
        loaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      bottomNavigationBar: const MsBottomNav(selected: 4),
      body: SafeArea(
          child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
              children: [
            _compactHeader(action: _bell(c)),
            const SizedBox(height: 12),
            Row(children: [
              InkWell(
                  onTap: () => Navigator.maybePop(c),
                  customBorder: const CircleBorder(),
                  child: Container(
                      width: 38,
                      height: 38,
                      decoration: msCardDecoration(c, radius: 19),
                      child:
                          const Icon(ExpoIcons.arrow_back_ios_new, size: 17))),
              const SizedBox(width: 10),
              Expanded(child: _sectionTitle('Invite Friends')),
              _confetti(),
            ]),
            const SizedBox(height: 12),
            Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                    color: MsColors.black,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x33000000),
                          blurRadius: 24,
                          offset: Offset(0, 12))
                    ]),
                child: Row(children: [
                  _artTile(ExpoIcons.person_add_alt_1_rounded, MsColors.yellow,
                      w: 58, h: 58, iconSize: 30),
                  const SizedBox(width: 12),
                  const Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('Bring your school friends in.',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                height: 1.2)),
                        SizedBox(height: 6),
                        Text(
                            'Share your link below. They join MiddleSchools free.',
                            style:
                                TextStyle(color: Colors.white70, height: 1.4)),
                      ])),
                ])),
            const SizedBox(height: 11),
            MsCard(
                padding: const EdgeInsets.all(13),
                radius: 16,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Your invite link',
                          style: TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 15)),
                      const SizedBox(height: 8),
                      Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                              color: MsColors.grey,
                              borderRadius: BorderRadius.circular(14)),
                          child: SelectableText(info,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, height: 1.4))),
                      const SizedBox(height: 11),
                      SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                  backgroundColor: MsColors.yellow,
                                  foregroundColor: MsColors.black,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(15))),
                              onPressed: () => copyText(c, info),
                              icon:
                                  const Icon(ExpoIcons.copy_rounded, size: 20),
                              label: const Text('Copy invite link',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15)))),
                    ])),
            const SizedBox(height: 11),
            // Correction 9: who actually joined, by name, not a
            // count alone. Honest empty state when nobody has yet.
            MsCard(
                padding: const EdgeInsets.all(13),
                radius: 16,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Expanded(
                            child: Text('Friends who joined',
                                style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15))),
                        if (loaded)
                          Text('$invitedCount',
                              style: const TextStyle(
                                  color: MsColors.muted,
                                  fontWeight: FontWeight.w900)),
                      ]),
                      const SizedBox(height: 8),
                      if (!loaded)
                        const Text('Loading...',
                            style: TextStyle(color: MsColors.muted))
                      else if (invited.isEmpty)
                        const Text(
                            'No invited friends have joined yet. '
                            'Share your link and they will show here.',
                            style:
                                TextStyle(color: MsColors.muted, height: 1.35))
                      else
                        for (final u in invited)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 9),
                              child: Row(children: [
                                MsAvatar(
                                    name: '${u['name'] ?? 'Student'}',
                                    imageUrl: ApiClient.instance
                                        .userMedia(u, 'avatar'),
                                    radius: 19),
                                const SizedBox(width: 10),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      VerifiedName(
                                          name: '${u['name'] ?? 'Student'}',
                                          size: 14,
                                          badge: hasVerifiedBadge(u),
                                          pink: isPinkBadge(
                                              '${u['name'] ?? ''}')),
                                      if ('${u['school'] ?? ''}'.isNotEmpty)
                                        Text('${u['school']}',
                                            style: const TextStyle(
                                                color: MsColors.muted,
                                                fontSize: 11.5),
                                            overflow: TextOverflow.ellipsis,
                                            maxLines: 1,
                                            softWrap: false),
                                    ])),
                                const Icon(ExpoIcons.check_circle,
                                    color: MsColors.green, size: 18),
                              ])),
                    ])),
          ])));
}

/// Correction 2 (Zenas, 2026-12-30): My Classes is different
/// from the Class section. Class is the class community.
/// My Classes is your class plus the whole week's timetable,
/// exactly like the PWA: you are in <class> at <school>,
/// class rep, your class / classmates / lessons-per-week
/// stats, Monday to Friday timetable with today highlighted,
/// rep-only Add/Edit per day, and a button that opens the
/// class community. It never lists School/Class community
/// rows as if they were classes.
class MyClassesScreen extends StatefulWidget {
  const MyClassesScreen({super.key});
  @override
  State<MyClassesScreen> createState() => _MyClassesScreenState();
}

class _MyClassesScreenState extends State<MyClassesScreen> {
  Map<String, dynamic>? community;
  List<dynamic> timetable = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool force = false}) async {
    if (mounted) {
      setState(() {
        loading = community == null;
        error = null;
      });
    }
    try {
      // Shared five-minute communities cache, created once per
      // open, never in build: opening My Classes or pull
      // refreshing never refetches it in a loop.
      community = await ApiClient.instance.communities(force: force);
      final t = await ApiClient.instance.getJson('/api/class/timetable');
      timetable = ((t as Map)['timetable'] as List?) ?? [];
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  Map<String, dynamic> get _klass =>
      Map<String, dynamic>.from((community?['class'] as Map?) ?? {});
  Map<String, dynamic>? get _rep {
    final rep = _klass['rep'];
    return rep is Map ? Map<String, dynamic>.from(rep) : null;
  }

  bool get _isRep =>
      _rep != null && '${_rep!['id'] ?? ''}' == ApiClient.instance.myId;

  Future<void> _editDay(String day) async {
    final saved = await editTimetableDaySheet(context, day, timetable);
    if (saved && mounted) {
      snack(context, '$day timetable saved.');
      await load();
    }
  }

  void _openClassCommunity() {
    // Class is a shell tab: switch to it and return to the
    // shell, exactly like tapping Class in the bottom nav.
    shellTab.value = 2;
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Widget _stat(String value, String label) => Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.4)),
        const SizedBox(height: 1),
        Text(label,
            style: const TextStyle(
                color: MsColors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600)),
      ]));

  @override
  Widget build(BuildContext c) {
    final me = ApiClient.instance.user ?? {};
    final className =
        '${_klass['name'] ?? me['class_level'] ?? me['classLevel'] ?? 'Class'}';
    final schoolName = '${me['school'] ?? ''}';
    final classmates = _klass['memberCount'];
    final rep = _rep;
    return Scaffold(
        // Reached from the Profile side menu, so Profile stays
        // highlighted. Highlighting Class here was the mix-up.
        bottomNavigationBar: const MsBottomNav(selected: 4),
        body: SafeArea(
            child: RefreshIndicator(
                onRefresh: () => load(force: true),
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                    children: [
                      _compactHeader(action: _bell(c)),
                      const SizedBox(height: 8),
                      Row(children: [
                        InkWell(
                            onTap: () => Navigator.maybePop(c),
                            customBorder: const CircleBorder(),
                            child: Container(
                                width: 38,
                                height: 38,
                                decoration: msCardDecoration(c, radius: 19),
                                child: const Icon(ExpoIcons.arrow_back_ios_new,
                                    size: 17))),
                        const SizedBox(width: 10),
                        Expanded(child: _sectionTitle('My Classes')),
                        _confetti(),
                      ]),
                      const SizedBox(height: 12),
                      if (loading || error != null)
                        LoadState(
                            loading: loading,
                            error: error,
                            onRetry: () => load(force: true))
                      else ...[
                        MsCard(
                            padding: const EdgeInsets.all(13),
                            radius: 16,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      schoolName.isEmpty
                                          ? 'You are in $className. This is your timetable for the whole week.'
                                          : 'You are in $className at $schoolName. This is your timetable for the whole week.',
                                      style: const TextStyle(
                                          height: 1.4,
                                          fontWeight: FontWeight.w600)),
                                  if (rep != null) ...[
                                    const SizedBox(height: 5),
                                    Row(children: [
                                      const Icon(ExpoIcons.person_outline,
                                          size: 15, color: MsColors.muted),
                                      const SizedBox(width: 5),
                                      Expanded(
                                          child: Text(
                                              'Class rep: ${rep['name'] ?? ''}',
                                              style: const TextStyle(
                                                  color: MsColors.muted,
                                                  fontWeight:
                                                      FontWeight.w700))),
                                    ]),
                                  ],
                                  const SizedBox(height: 12),
                                  Row(children: [
                                    _stat(className, 'Your class'),
                                    _stat(
                                        classmates == null
                                            ? '-'
                                            : '$classmates',
                                        'Classmates'),
                                    _stat('${timetable.length}',
                                        'Lessons / week'),
                                  ]),
                                ])),
                        const SizedBox(height: 12),
                        MsTimetableWeek(
                            timetable: timetable,
                            isClassRep: _isRep,
                            repName:
                                rep == null ? null : '${rep['name'] ?? ''}',
                            onEditDay: _editDay),
                        SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                    backgroundColor: MsColors.black,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(14))),
                                onPressed: _openClassCommunity,
                                icon: const Icon(ExpoIcons.groups_outlined,
                                    size: 18, color: MsColors.yellow),
                                label: const Text('Open my class community',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w900)))),
                      ],
                    ]))));
  }
}

/// Approved gold crown artwork for the Premium hero.
class _CrownPainter extends CustomPainter {
  const _CrownPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // glow + orbit ellipse
    canvas.drawCircle(
        Offset(w * 0.52, h * 0.55),
        w * 0.42,
        Paint()
          ..color = MsColors.yellow.withValues(alpha: 0.20)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22));
    canvas.save();
    canvas.translate(w / 2, h * 0.86);
    canvas.rotate(-0.10);
    canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w * 1.15, height: h * 0.34),
        Paint()
          ..color = MsColors.yellow.withValues(alpha: 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    canvas.restore();
    final path = Path()
      ..moveTo(w * 0.08, h * 0.78)
      ..lineTo(w * 0.02, h * 0.30)
      ..lineTo(w * 0.30, h * 0.52)
      ..lineTo(w * 0.50, h * 0.14)
      ..lineTo(w * 0.70, h * 0.52)
      ..lineTo(w * 0.98, h * 0.30)
      ..lineTo(w * 0.92, h * 0.78)
      ..close();
    canvas.drawPath(
        path,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFFE27A),
                Color(0xFFFFC531),
                Color(0xFFD99A00)
              ]).createShader(Rect.fromLTWH(0, 0, w, h)));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.08, h * 0.78, w * 0.84, h * 0.13),
            const Radius.circular(6)),
        Paint()..color = const Color(0xFFE8AC00));
    for (final x in [0.02, 0.50, 0.98])
      canvas.drawCircle(Offset(w * x, h * (x == 0.50 ? 0.10 : 0.26)), 5.5,
          Paint()..color = const Color(0xFFFFD968));
    for (final x in [0.28, 0.50, 0.72])
      canvas.drawCircle(Offset(w * x, h * 0.845), 4,
          Paint()..color = const Color(0xFFFFF0C2));
    // sparkles
    for (final o in [Offset(w * 0.06, h * 0.08), Offset(w * 0.92, h * 0.06)]) {
      final s = Paint()
        ..color = MsColors.yellow
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(o + const Offset(-6, 0), o + const Offset(6, 0), s);
      canvas.drawLine(o + const Offset(0, -6), o + const Offset(0, 6), s);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});
  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

/// Premium valid-till date, plain day month year.
String msPremiumDateText(DateTime d) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December'
  ];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

class _PremiumScreenState extends State<PremiumScreen> {
  bool busy = false;
  String status = '';
  // Build166: Flutterwave opens externally and its redirect
  // lands on the web app, so returning to mobile never sent
  // tx_ref and Check payment only refreshed the profile - a
  // paid student stayed basic. The tx_ref is kept on device
  // (per account) and confirmed with the backend, which
  // re-verifies with Flutterwave before activating Premium.
  String get _txKey =>
      'ms_premium_tx_${ApiClient.instance.myId}';
  Future<String> _savedTx() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_txKey) ?? '';
  }
  Future<void> _saveTx(String tx) async {
    final p = await SharedPreferences.getInstance();
    if (tx.isEmpty) { await p.remove(_txKey); }
    else { await p.setString(_txKey, tx); }
  }
  @override
  void initState() {
    super.initState();
    // One quiet refresh so Subscribed/valid-till is current,
    // never a stale cached user. No polling. If a payment was
    // started on this phone and Premium is not active yet,
    // confirm it once on open (paid while away activates).
    ApiClient.instance.refreshMe().then((_) async {
      if (!mounted) return;
      setState(() {});
      if (!ApiClient.instance.isPremium &&
          (await _savedTx()).isNotEmpty) {
        await check(quiet: true);
      }
    }).catchError((_) => null);
  }

  Future<void> buy() async {
    setState(() => busy = true);
    try {
      final r =
          await ApiClient.instance.postJson('/api/verified/checkout') as Map;
      final link = '${r['link'] ?? ''}';
      await _saveTx('${r['tx_ref'] ?? ''}');
      if (link.isEmpty) {
        setState(() => status = '${r['message'] ?? 'Payment opening soon.'}');
      } else {
        // In-app browser: student never leaves MiddleSchools.
        // Success closes the window and confirms at once;
        // cancel/close returns unverified, no charge, and the
        // saved tx_ref still recovers a truly paid payment.
        final ret = await openPaymentBrowser(
            context, link, 'Get Verified - ₦1,000');
        if (!mounted) return;
        if (ret.cancelled) {
          setState(() => status =
              'Payment cancelled. No charge was made and Premium was not activated. If you already paid, tap Check payment.');
        } else {
          setState(() => status = 'Confirming your payment...');
          await check();
        }
      }
    } catch (e) {
      setState(() => status = '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> check({bool quiet = false}) async {
    try {
      // Confirm with the backend (it re-verifies the exact
      // tx_ref with Flutterwave; with no saved tx_ref it
      // recovers this student's newest pending payment),
      // then refresh the profile so Subscribed shows at once.
      final tx = await _savedTx();
      final r = await ApiClient.instance.postJson(
          '/api/verified/confirm',
          {if (tx.isNotEmpty) 'tx_ref': tx}) as Map;
      await ApiClient.instance.refreshMe();
      if (ApiClient.instance.isPremium || r['status'] == 'paid') {
        await _saveTx('');
      }
      if (!mounted) return;
      setState(() => status = ApiClient.instance.isPremium
          ? 'Premium active. Blue badge, calls and premium pack unlocked.'
          : quiet
              ? status
              : '${r['message'] ?? 'Payment not confirmed yet. If you paid, wait a moment and check again.'}');
    } catch (e) {
      if (!quiet && mounted) setState(() => status = '$e');
    }
  }

  // Approved compact row: small icon tile, title plus sub, trailing art,
  // so all five features and the CTA fit one phone screen.
  Widget feature(
          String art, Color tint, String title, String body, Widget trailing) =>
      MsCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          radius: 16,
          child: Row(children: [
            Image.asset(art, width: 44, height: 44, fit: BoxFit.contain),
            const SizedBox(width: 9),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(title,
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.3,
                              height: 1.12))),
                  const SizedBox(height: 2),
                  // Full approved description, never ellipsised: badge copy
                  // wraps to 3 lines, the rest fit 2 at this width.
                  Text(body,
                      style: const TextStyle(
                          color: MsColors.muted, height: 1.22, fontSize: 11)),
                ])),
            const SizedBox(width: 6),
            trailing,
          ]));
  @override
  Widget build(BuildContext c) {
    final me = ApiClient.instance.user ?? {};
    // Correction 3: a subscribed student sees Subscribed,
    // Premium active, valid till and days left, with no
    // pay-again button. Admin/official count as subscribed.
    final subscribed = msIsPremiumUser(me);
    final validTill = msPremiumUntil(me);
    final daysLeft = msPremiumDaysLeft(me);
    return Scaffold(
        bottomNavigationBar: const MsBottomNav(selected: 4),
        body: SafeArea(
            child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                children: [
              _compactHeader(action: _bell(c)),
              const SizedBox(height: 8),
              Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF1A1A1A),
                            MsColors.black,
                            Color(0xFF241A00)
                          ]),
                      boxShadow: const [
                        BoxShadow(
                            color: Color(0x40000000),
                            blurRadius: 28,
                            offset: Offset(0, 14))
                      ]),
                  child: Stack(children: [
                    Positioned(
                        right: -70,
                        top: -90,
                        child: Container(
                            width: 230,
                            height: 230,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color:
                                        MsColors.yellow.withValues(alpha: 0.55),
                                    width: 2)))),
                    Positioned(
                        right: -40,
                        top: -60,
                        child: Container(
                            width: 170,
                            height: 170,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color:
                                        MsColors.yellow.withValues(alpha: 0.30),
                                    width: 1.5)))),
                    Positioned(
                        right: 22,
                        top: 78,
                        child: Icon(ExpoIcons.auto_awesome,
                            color: MsColors.yellow.withValues(alpha: 0.9),
                            size: 20)),
                    Positioned(
                        right: 88,
                        top: 108,
                        child: Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                                color: MsColors.yellow,
                                shape: BoxShape.circle))),
                    Positioned(
                        right: 14,
                        bottom: 10,
                        child: Image.asset('assets/art/premium-crown.png',
                            width: 104, height: 96, fit: BoxFit.contain)),
                    Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                        width: 56,
                                        height: 56,
                                        decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(17),
                                            border: Border.all(
                                                color: MsColors.yellow,
                                                width: 2),
                                            boxShadow: const [
                                              BoxShadow(
                                                  color: Color(0x55FFC531),
                                                  blurRadius: 18,
                                                  offset: Offset(0, 6))
                                            ]),
                                        child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(15),
                                            child: Image.asset(
                                                'assets/icon/icon-512.png',
                                                fit: BoxFit.cover))),
                                    const SizedBox(width: 11),
                                    Expanded(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                          Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                  border: Border.all(
                                                      color: MsColors.yellow)),
                                              child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Image.asset(
                                                        'assets/art/premium-crown.png',
                                                        width: 17,
                                                        height: 15,
                                                        fit: BoxFit.contain),
                                                    const SizedBox(width: 5),
                                                    const Text('PREMIUM',
                                                        style: TextStyle(
                                                            color:
                                                                MsColors.yellow,
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            fontSize: 11.5,
                                                            letterSpacing: 1.4))
                                                  ])),
                                          const SizedBox(height: 5),
                                          const FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text('MiddleSchools',
                                                  maxLines: 1,
                                                  softWrap: false,
                                                  style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 26,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      height: 1.05,
                                                      letterSpacing: -0.5))),
                                          const Text('Premium',
                                              style: TextStyle(
                                                  color: MsColors.yellow,
                                                  fontSize: 26,
                                                  fontWeight: FontWeight.w900,
                                                  height: 1.05,
                                                  letterSpacing: -0.5)),
                                        ])),
                                  ]),
                              const SizedBox(height: 7),
                              const SizedBox(
                                  width: 205,
                                  child: Text(
                                      'Unlock more ways to learn, connect and stand out.',
                                      style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12.5,
                                          height: 1.28))),
                              const SizedBox(height: 8),
                              Row(children: [
                                Container(
                                    width: 4,
                                    height: 28,
                                    decoration: BoxDecoration(
                                        color: MsColors.yellow,
                                        borderRadius:
                                            BorderRadius.circular(2))),
                                const SizedBox(width: 10),
                                // Scale down on a narrow phone
                                // instead of overflowing the card.
                                const Flexible(
                                    child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text('\u20a61,000',
                                                  style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 34,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      letterSpacing: -0.8)),
                                              Text(' / 30 days',
                                                  style: TextStyle(
                                                      color: Colors.white70,
                                                      fontSize: 13.5)),
                                            ]))),
                              ]),
                            ])),
                  ])),
              const SizedBox(height: 6),
              feature(
                  'assets/art/premium-icon-badge.png',
                  const Color(0xFF1D9BF0),
                  'Blue verification badge',
                  "Get a blue checkmark next to your name so classmates and teachers know it's you.",
                  Container(
                      padding: const EdgeInsets.fromLTRB(3, 3, 7, 3),
                      decoration: msCardDecoration(c, radius: 20),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        MsAvatar(
                            name: ApiClient.instance.myName,
                            imageUrl:
                                ApiClient.instance.userMedia(me, 'avatar'),
                            radius: 11),
                        const SizedBox(width: 4),
                        ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 52),
                            child: _fitText(
                                ApiClient.instance.myName.split(' ').first,
                                const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 11.5))),
                        const SizedBox(width: 3),
                        const MsVerifiedBadge(size: 14),
                      ]))),
              const SizedBox(height: 6),
              feature(
                  'assets/art/premium-icon-calls.png',
                  MsColors.yellow,
                  'Premium voice and video calls',
                  'Crystal-clear voice and video calls with friends and classmates.',
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                        width: 30,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: const Color(0xFFFFF0C2),
                            borderRadius: BorderRadius.circular(10)),
                        child: const Icon(ExpoIcons.call_rounded,
                            size: 17, color: MsColors.black)),
                    Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        decoration: const BoxDecoration(
                            color: MsColors.yellow, shape: BoxShape.circle)),
                    Container(
                        width: 30,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: const Color(0xFFFFF0C2),
                            borderRadius: BorderRadius.circular(10)),
                        child: const Icon(ExpoIcons.videocam_rounded,
                            size: 18, color: MsColors.black)),
                  ])),
              const SizedBox(height: 6),
              feature(
                  'assets/art/premium-icon-stickers.png',
                  MsColors.red,
                  'Premium stickers',
                  'Exclusive colourful sticker packs for chats and moments.',
                  Image.asset('assets/art/premium-stickers.png',
                      width: 72, height: 42, fit: BoxFit.contain)),
              const SizedBox(height: 6),
              feature(
                  'assets/art/premium-icon-animated.png',
                  MsColors.green,
                  'Animated profile picture',
                  'Make your profile move with GIFs and animated avatars.',
                  Image.asset('assets/art/premium-animated.png',
                      width: 72, height: 42, fit: BoxFit.contain)),
              const SizedBox(height: 6),
              feature(
                  'assets/art/premium-icon-themes.png',
                  MsColors.yellow,
                  'Premium profile themes',
                  'Personalise your profile with exclusive colours and styles.',
                  Image.asset('assets/art/premium-themes.png',
                      width: 72, height: 30, fit: BoxFit.contain)),
              const SizedBox(height: 10),
              if (subscribed)
                MsCard(
                    padding: const EdgeInsets.all(14),
                    radius: 18,
                    child: Row(children: [
                      Container(
                          width: 46,
                          height: 46,
                          decoration: const BoxDecoration(
                              color: MsColors.green, shape: BoxShape.circle),
                          child: const Icon(ExpoIcons.check_circle,
                              color: Colors.white, size: 26)),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            const Text('Subscribed',
                                style: TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 2),
                            const Text('Premium active',
                                style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: MsColors.green)),
                            if (validTill != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                  'Valid till ${msPremiumDateText(validTill)}'
                                  ' - $daysLeft ${daysLeft == 1 ? 'day' : 'days'} left',
                                  style: const TextStyle(
                                      color: MsColors.muted,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5)),
                            ],
                          ])),
                      Image.asset('assets/art/premium-crown.png',
                          width: 40, height: 36, fit: BoxFit.contain),
                    ]))
              else
                SizedBox(
                    height: 46,
                    child: FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: MsColors.black,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30))),
                        onPressed: busy ? null : buy,
                        child: busy
                            ? const Text('Opening...',
                                style: TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w900))
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                    Image.asset('assets/art/premium-crown.png',
                                        width: 26,
                                        height: 23,
                                        fit: BoxFit.contain),
                                    SizedBox(width: 8),
                                    Flexible(
                                        child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                      'Subscribe - Get Verified',
                                                      style: TextStyle(
                                                          color:
                                                              MsColors.yellow,
                                                          fontSize: 16.5,
                                                          fontWeight:
                                                              FontWeight.w900)),
                                                  Text(
                                                      ' - \u20a61,000 / 30 days',
                                                      style: TextStyle(
                                                          fontSize: 16.5,
                                                          fontWeight:
                                                              FontWeight.w900)),
                                                ]))),
                                  ]))),
              const SizedBox(height: 8),
              // Approved lock line, with the real Check payment action kept
              // as a compact pill on the same row so CTA stays on screen.
              if (!subscribed)
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(ExpoIcons.lock_outline,
                      size: 15, color: MsColors.muted),
                  const SizedBox(width: 5),
                  const Flexible(
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Pay securely. Cancel anytime.',
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                  color: MsColors.muted, fontSize: 12.5)))),
                  const SizedBox(width: 10),
                  SizedBox(
                      height: 30,
                      child: OutlinedButton(
                          onPressed: () => check(),
                          style: OutlinedButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              side: const BorderSide(color: MsColors.line),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16))),
                          child: const Text('Check payment',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12.5)))),
                ]),
              if (status.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: MsCard(
                        padding: const EdgeInsets.all(11),
                        radius: 16,
                        child: Text(status,
                            style: const TextStyle(
                                color: MsColors.muted,
                                height: 1.35,
                                fontSize: 13)))),
            ])));
  }
}

/// Promote checkout. With a postId (own post three-dot menu) it is
/// exactly the approved screen. Without one (Promote official
/// account button, the PWA Advertise entry) the student first
/// picks one of their own real posts, then the same purpose,
/// duration and real /api/promote/checkout flow applies. No mock
/// checkout: payment is Flutterwave via the backend link, except
/// Zenas's own account (backend freePromote flag), which promotes
/// free and goes live immediately with no payment link.
class PromoteScreen extends StatefulWidget {
  final String? postId;
  const PromoteScreen({super.key, this.postId});
  @override
  State<PromoteScreen> createState() => _PromoteScreenState();
}

class _PromoteScreenState extends State<PromoteScreen> {
  int days = 7;
  String purpose = 'like';
  bool busy = false;
  String status = '';
  String? selectedPostId;
  List<dynamic> ownPosts = [];
  bool loadingPosts = false;
  String? postsError;
  @override
  void initState() {
    super.initState();
    selectedPostId = widget.postId;
    if (selectedPostId == null) loadOwnPosts();
    // Recovery: paid promotion confirms once on reopen.
    _confirmPromo();
  }

  Future<void> loadOwnPosts() async {
    setState(() {
      loadingPosts = true;
      postsError = null;
    });
    try {
      // One-user posts endpoint first (item 9), posts
      // embedded in /api/users/:id as the fallback.
      ownPosts = await ApiClient.instance.userPosts(ApiClient.instance.myId) ??
          (((await ApiClient.instance
                  .getJson('/api/users/${ApiClient.instance.myId}'))
              as Map)['posts'] as List?) ??
          [];
      if (ownPosts.isNotEmpty)
        selectedPostId = '${(ownPosts.first as Map)['id']}';
    } catch (e) {
      postsError = '$e';
    }
    if (mounted) setState(() => loadingPosts = false);
  }

  Widget postPicker(BuildContext c) {
    if (loadingPosts)
      return const Padding(
          padding: EdgeInsets.symmetric(vertical: 14),
          child: Row(children: [
            SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2.4, color: MsColors.black)),
            SizedBox(width: 10),
            Text('Loading your posts...',
                style: TextStyle(fontWeight: FontWeight.w800))
          ]));
    if (postsError != null)
      return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            const Expanded(
                child: Text('Your posts could not load.',
                    style: TextStyle(
                        color: MsColors.muted, fontWeight: FontWeight.w700))),
            TextButton(onPressed: loadOwnPosts, child: const Text('Retry')),
          ]));
    if (ownPosts.isEmpty)
      return const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Post something first, then promote it here.',
              style: TextStyle(
                  color: MsColors.muted, fontWeight: FontWeight.w700)));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final raw in ownPosts.take(10))
        Builder(builder: (_) {
          final post = Map<String, dynamic>.from(raw as Map);
          final id = '${post['id']}';
          final selected = selectedPostId == id;
          final text = '${post['text'] ?? ''}'.trim();
          final image = ApiClient.instance.mediaUrl(post['image']);
          return Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: InkWell(
                  onTap: () => setState(() => selectedPostId = id),
                  borderRadius: BorderRadius.circular(15),
                  child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: msCardDecoration(c,
                              radius: 15,
                              color: selected ? const Color(0xFFFFF6DC) : null)
                          .copyWith(
                              border: Border.all(
                                  color:
                                      selected ? MsColors.black : MsColors.line,
                                  width: selected ? 1.8 : 1)),
                      child: Row(children: [
                        if (image.isNotEmpty) ...[
                          ClipRRect(
                              borderRadius: BorderRadius.circular(9),
                              child: isVideoMediaUrl(image)
                                  ? SizedBox(
                                      width: 40,
                                      height: 40,
                                      child: MsLoopingVideo(
                                          url: image,
                                          fallback: const ColoredBox(
                                              color: MsColors.black)))
                                  : MsCachedImage(
                                      url: image,
                                      width: 40,
                                      height: 40,
                                      fit: BoxFit.cover,
                                      decodeWidth: 120,
                                      animatedDecodeWidth: 120,
                                      shrinkAnimated: true,
                                      stillWhenDataSaver: true,
                                      errorBuilder: () => const SizedBox(
                                          width: 40,
                                          height: 40,
                                          child: Icon(ExpoIcons
                                              .broken_image_outlined)))),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                            child: Text(
                                text.isEmpty
                                    ? '${post['type'] ?? 'Your post'}'
                                    : text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.25))),
                        const SizedBox(width: 8),
                        Icon(
                            selected
                                ? ExpoIcons.check_circle
                                : ExpoIcons.radio_button_unchecked,
                            color: selected ? MsColors.green : MsColors.muted,
                            size: 23),
                      ]))));
        }),
    ]);
  }

  static const prices = {7: 2500, 10: 3500, 12: 4000, 15: 5000, 30: 9000};
  static const notes = {
    7: 'Great to start',
    10: 'More reach',
    12: 'Steady boost',
    15: 'Popular choice',
    30: 'Best value'
  };
  static const purposes = [
    ('like', 'Like', 'assets/art/promote-like.png'),
    ('visibility', 'Visibility', 'assets/art/promote-visibility.png'),
    ('click', 'Click', 'assets/art/promote-click.png'),
    ('visit', 'Visit', 'assets/art/promote-visit.png'),
    ('message', 'Message', 'assets/art/promote-message.png'),
    ('add_friend', 'Add friend', 'assets/art/promote-addfriend.png'),
  ];
  bool get freePromote => ApiClient.instance.freePromote;
  String get _promoTxKey => 'ms_promote_tx_${ApiClient.instance.myId}';
  Future<void> _savePromoTx(String tx) async {
    final p = await SharedPreferences.getInstance();
    if (tx.isEmpty) { await p.remove(_promoTxKey); }
    else { await p.setString(_promoTxKey, tx); }
  }
  Future<void> _confirmPromo() async {
    try {
      final p = await SharedPreferences.getInstance();
      final tx = p.getString(_promoTxKey) ?? '';
      if (tx.isEmpty) return;
      final r = await ApiClient.instance
          .postJson('/api/promote/confirm', {'tx_ref': tx}) as Map;
      if (r['status'] == 'paid' || r['status'] == 'active') {
        await _savePromoTx('');
      }
      if (mounted) {
        setState(() => status =
            '${r['message'] ?? 'Payment not confirmed yet. If you paid, reopen Promote to check again.'}');
      }
    } catch (e) {
      if (mounted) setState(() => status = '$e');
    }
  }
  Future<void> buy() async {
    final postId = selectedPostId;
    if (postId == null || postId.isEmpty) {
      setState(() => status = 'Choose one of your posts first.');
      return;
    }
    setState(() => busy = true);
    try {
      final r = await ApiClient.instance.postJson('/api/promote/checkout',
          {'postId': postId, 'days': days, 'purpose': purpose}) as Map;
      final link = '${r['link'] ?? ''}';
      if (r['free'] == true || r['status'] == 'active')
        setState(() => status =
            '${r['message'] ?? 'Promotion is live free for your account.'}');
      else if (link.isEmpty)
        setState(() => status = '${r['message'] ?? 'Payment opening soon.'}');
      else {
        await _savePromoTx('${r['tx_ref'] ?? ''}');
        final ret =
            await openPaymentBrowser(context, link, 'Promote your post');
        if (!mounted) return;
        if (ret.cancelled) {
          setState(() => status =
              'Payment cancelled. No charge was made and the promotion was not activated. If you already paid, reopen Promote to confirm.');
        } else {
          setState(() => status = 'Confirming your payment...');
          await _confirmPromo();
        }
      }
    } catch (e) {
      setState(() => status = '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  String money(int v) =>
      '₦${v.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},')}';
  @override
  Widget build(BuildContext c) => Scaffold(
      bottomNavigationBar: const MsBottomNav(selected: 0),
      body: SafeArea(
          child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              children: [
            _compactHeader(
                action: MsIconButton(
                    icon: ExpoIcons.help_outline_rounded,
                    onTap: () => snack(c,
                        'Promote reaches more students inside MiddleSchools.'))),
            const SizedBox(height: 8),
            Row(children: [
              InkWell(
                  onTap: () => Navigator.pop(c),
                  customBorder: const CircleBorder(),
                  child: Container(
                      width: 38,
                      height: 38,
                      decoration: msCardDecoration(c, radius: 19),
                      child:
                          const Icon(ExpoIcons.arrow_back_ios_new, size: 18))),
              const SizedBox(width: 10),
              const Text('Promote',
                  style: TextStyle(
                      fontSize: 29,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1)),
            ]),
            const Padding(
                padding: EdgeInsets.only(left: 48, top: 2),
                child: Text('Promote your post inside MiddleSchools.',
                    style: TextStyle(color: MsColors.muted, fontSize: 13.5))),
            const SizedBox(height: 10),
            if (widget.postId == null) ...[
              const Text('Choose your post',
                  style:
                      TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              postPicker(c),
              const SizedBox(height: 6),
            ],
            const Text('What do you want?',
                style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 8,
                    childAspectRatio: 1.58),
                itemCount: purposes.length,
                itemBuilder: (_, i) {
                  final p = purposes[i];
                  final selected = purpose == p.$1;
                  return InkWell(
                      onTap: () => setState(() => purpose = p.$1),
                      borderRadius: BorderRadius.circular(15),
                      child: Container(
                          decoration: msCardDecoration(c,
                                  radius: 15,
                                  color:
                                      selected ? const Color(0xFFFFF6DC) : null)
                              .copyWith(
                                  border: Border.all(
                                      color: selected
                                          ? MsColors.black
                                          : MsColors.line,
                                      width: selected ? 1.8 : 1)),
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Image.asset(p.$3,
                                    width: 40, height: 36, fit: BoxFit.contain),
                                const SizedBox(height: 5),
                                FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(p.$2,
                                        maxLines: 1,
                                        softWrap: false,
                                        style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800))),
                              ])));
                }),
            const SizedBox(height: 10),
            Row(children: [
              const Expanded(
                  child: Text('Choose duration',
                      style: TextStyle(
                          fontSize: 17.5, fontWeight: FontWeight.w900))),
              Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                      color: const Color(0xFFFFF0C2),
                      borderRadius: BorderRadius.circular(16)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(ExpoIcons.auto_awesome,
                        size: 13, color: MsColors.black),
                    const SizedBox(width: 4),
                    Text(freePromote
                        ? 'Free for your account'
                        : 'Best value on 30 days',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: MsColors.black))
                  ])),
            ]),
            const SizedBox(height: 8),
            for (final d in prices.keys) ...[
              InkWell(
                  onTap: () => setState(() => days = d),
                  borderRadius: BorderRadius.circular(15),
                  child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: msCardDecoration(c,
                              radius: 15,
                              color: days == d ? const Color(0xFFEAF8EE) : null)
                          .copyWith(
                              border: Border.all(
                                  color: days == d
                                      ? MsColors.green
                                      : MsColors.line,
                                  width: days == d ? 1.8 : 1)),
                      child: Row(children: [
                        Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                                color: (d == 7 || d == 30
                                        ? MsColors.green
                                        : d == 12
                                            ? MsColors.red
                                            : MsColors.yellow)
                                    .withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(10)),
                            child: Icon(ExpoIcons.calendar_month_outlined,
                                size: 20,
                                color: d == 7 || d == 30
                                    ? MsColors.green
                                    : d == 12
                                        ? MsColors.red
                                        : MsColors.black)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text('$d days',
                                  style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w900,
                                      height: 1.1)),
                              Text(freePromote
                                  ? 'Free for your account'
                                  : notes[d]!,
                                  style: const TextStyle(
                                      color: MsColors.muted,
                                      fontSize: 12,
                                      height: 1.15)),
                            ])),
                        if (d == 30 && !freePromote)
                          Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(
                                  color: MsColors.yellow,
                                  borderRadius: BorderRadius.circular(12)),
                              child: const Text('Save more',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11))),
                        Text(freePromote ? 'Free' : money(prices[d]!),
                            style: const TextStyle(
                                fontSize: 15.5, fontWeight: FontWeight.w900)),
                        const SizedBox(width: 9),
                        Icon(
                            days == d
                                ? ExpoIcons.check_circle
                                : ExpoIcons.radio_button_unchecked,
                            color: days == d ? MsColors.green : MsColors.muted,
                            size: 23),
                      ]))),
              const SizedBox(height: 7),
            ],
            Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                    color: const Color(0xFFEAF8EE),
                    borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Icon(ExpoIcons.people_outline,
                      color: MsColors.green, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(
                          freePromote
                              ? 'Your account promotes free. No payment needed.'
                              : 'Reach more students in your school and beyond.',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13)))
                ])),
            const SizedBox(height: 10),
            FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: MsColors.yellow,
                    foregroundColor: MsColors.black,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14))),
                onPressed: busy ? null : buy,
                child: busy
                    ? const Text('Opening...',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w900))
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                            Text(freePromote ? 'Promote free' : 'Promote now',
                                style: TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w900)),
                            const SizedBox(width: 8),
                            const Icon(ExpoIcons.arrow_forward_rounded, size: 20)
                          ])),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(ExpoIcons.verified_user_outlined,
                  size: 15, color: MsColors.green),
              const SizedBox(width: 5),
              Flexible(
                  child: Text(
                      freePromote
                          ? 'No payment needed for your account.'
                          : 'You can pause or stop anytime.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: MsColors.muted, fontSize: 12.5)))
            ]),
            if (status.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: MsCard(
                      padding: const EdgeInsets.all(11),
                      radius: 16,
                      child: Text(status,
                          style: const TextStyle(
                              color: MsColors.muted,
                              height: 1.35,
                              fontSize: 13)))),
          ])));
}

class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});
  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  List<dynamic> events = [];
  bool loading = true;
  String? error;
  String school = '';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await ApiClient.instance.getJson('/api/events') as Map;
      events = (r['events'] as List?) ?? [];
      school = '${r['school'] ?? ''}';
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  /// Anybody can create an event for their own school.
  Future<void> create() async {
    final title = TextEditingController();
    final note = TextEditingController();
    DateTime? when;
    TimeOfDay? time;
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, setD) => AlertDialog(
                    title: const Text('Create school event'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          controller: title,
                          decoration:
                              const InputDecoration(labelText: 'Event title')),
                      TextField(
                          controller: note,
                          decoration: const InputDecoration(
                              labelText: 'Place and note (optional)')),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                            child: OutlinedButton(
                                onPressed: () async {
                                  final d = await showDatePicker(
                                      context: c,
                                      firstDate: DateTime.now(),
                                      lastDate: DateTime.now()
                                          .add(const Duration(days: 365)),
                                      initialDate: DateTime.now());
                                  if (d != null) setD(() => when = d);
                                },
                                child: Text(when == null
                                    ? 'Choose date'
                                    : '${when!.day}/${when!.month}/${when!.year}'))),
                        const SizedBox(width: 8),
                        Expanded(
                            child: OutlinedButton(
                                onPressed: () async {
                                  final t = await showTimePicker(
                                      context: c, initialTime: TimeOfDay.now());
                                  if (t != null) setD(() => time = t);
                                },
                                child: Text(time == null
                                    ? 'Choose time'
                                    : time!.format(c)))),
                      ]),
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Create event'))
                    ])));
    if (ok == true) {
      if (title.text.trim().isEmpty || when == null) {
        snack(context, 'Add title and date.');
        return;
      }
      final at = DateTime(when!.year, when!.month, when!.day, time?.hour ?? 9,
          time?.minute ?? 0);
      try {
        await ApiClient.instance.postJson('/api/events', {
          'title': title.text.trim(),
          'note': note.text.trim(),
          'eventAt': at.millisecondsSinceEpoch
        });
        if (mounted) snack(context, 'Event created');
        load();
      } catch (e) {
        if (mounted) snack(context, '$e');
      }
    }
  }

  /// Interested auto-adds to Android calendar and schedules alarm
  /// reminders 3 days before, 1 day before and same day.
  Future<void> interested(Map<String, dynamic> e) async {
    try {
      final r = await ApiClient.instance
          .postJson('/api/events/${e['id']}/interested') as Map;
      final nowInterested = r['interested'] == true;
      if (nowInterested) {
        final at = e['eventAt'] is num
            ? DateTime.fromMillisecondsSinceEpoch((e['eventAt'] as num).toInt())
            : null;
        if (at != null) {
          await scheduleEventReminders(e, at);
          await addToAndroidCalendar(e, at);
        }
        if (mounted)
          snack(context,
              'Interested. Added to calendar with reminders 3 days, 1 day and same day.');
      }
      load();
    } catch (err) {
      if (mounted) snack(context, '$err');
    }
  }

  Future<void> addToAndroidCalendar(Map<String, dynamic> e, DateTime at) async {
    try {
      // Native calendar insert intent in MainActivity
      // (middleschools/device), no android_intent_plus
      // plugin in the APK (problem 14).
      await const MethodChannel('middleschools/device')
          .invokeMethod('addCalendarEvent', {
        'title': '${e['title']}',
        'description': '${e['note'] ?? ''} - MiddleSchools School Events',
        'beginTime': at.millisecondsSinceEpoch,
        'endTime': at.add(const Duration(hours: 2)).millisecondsSinceEpoch,
        'eventLocation': '${e['note'] ?? school}',
        'availability': 1,
      });
    } catch (_) {}
  }

  Future<void> scheduleEventReminders(
      Map<String, dynamic> e, DateTime at) async {
    try {
      // Africa/Lagos is fixed UTC+1 with no daylight
      // saving, so a hand-built fixed-offset Location is
      // exact and the whole-world timezone database
      // (latest_all) no longer ships in the APK
      // (problem 14). The timezone core stays because
      // zonedSchedule takes a TZDateTime.
      final lagos = tz.Location('Africa/Lagos', [tz.minTime], [0],
          [tz.TimeZone(60 * 60 * 1000, isDst: false, abbreviation: 'WAT')]);
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      try {
        await plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
        await plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.requestExactAlarmsPermission();
      } catch (_) {}
      final base = ('${e['id']}').hashCode.abs() % 100000;
      final reminders = [
        (3, at.subtract(const Duration(days: 3)), 'in 3 days'),
        (1, at.subtract(const Duration(days: 1)), 'tomorrow'),
        (0, DateTime(at.year, at.month, at.day, 7), 'today'),
      ];
      for (var i = 0; i < reminders.length; i++) {
        final when = reminders[i].$2;
        if (when.isBefore(DateTime.now())) continue;
        await plugin.zonedSchedule(
            base * 10 + i,
            'School event ${reminders[i].$3}',
            '${e['title']} - ${e['note'] ?? school}',
            tz.TZDateTime.from(when, lagos),
            const NotificationDetails(
                android: AndroidNotificationDetails(
                    'school_events', 'School Events',
                    channelDescription:
                        'School event reminders 3 days, 1 day and same day',
                    importance: Importance.max,
                    priority: Priority.high)),
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime);
      }
    } catch (_) {}
  }

  String monthName(int m) => const [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December'
      ][m - 1];
  String monthShort(int m) => monthName(m).substring(0, 3).toUpperCase();
  String clock(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  Widget build(BuildContext c) {
    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    final week = [for (var i = 0; i < 7; i++) monday.add(Duration(days: i))];
    bool hasEvent(DateTime d) => events.any((raw) {
          final e = Map<String, dynamic>.from(raw as Map);
          if (e['eventAt'] is! num) return false;
          final at = DateTime.fromMillisecondsSinceEpoch(
              (e['eventAt'] as num).toInt());
          return at.year == d.year && at.month == d.month && at.day == d.day;
        });
    return Scaffold(
        bottomNavigationBar: const MsBottomNav(selected: 1),
        body: SafeArea(
            child: RefreshIndicator(
                onRefresh: load,
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                    children: [
                      Row(children: [
                        ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset('assets/icon/icon-512.png',
                                width: 40, height: 40, fit: BoxFit.cover)),
                        const SizedBox(width: 10),
                        const Expanded(
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text('School Events',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w900)))),
                        SizedBox(
                            width: 38,
                            height: 38,
                            child: OverflowBox(
                                alignment: Alignment.centerRight,
                                maxWidth: 80,
                                maxHeight: 60,
                                child: Transform.scale(
                                    scale: 0.86,
                                    alignment: Alignment.centerRight,
                                    child: _bell(c)))),
                      ]),
                      const SizedBox(height: 6),
                      // Location line with the real anybody-can-create action as a
                      // compact pill on the same row (approved has no big button,
                      // and the big button pushed the 3rd event off screen).
                      Row(children: [
                        const Icon(ExpoIcons.location_on, size: 16),
                        const SizedBox(width: 5),
                        Expanded(
                            child: _fitText(
                                'Your school only - ${school.isEmpty ? 'Saki, Oyo State' : school}',
                                const TextStyle(
                                    color: MsColors.muted, fontSize: 13.5))),
                        const SizedBox(width: 8),
                        SizedBox(
                            height: 32,
                            child: FilledButton.icon(
                                onPressed: create,
                                icon:
                                    const Icon(ExpoIcons.add_rounded, size: 16),
                                label: const Text('Create Event',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13)),
                                style: FilledButton.styleFrom(
                                    backgroundColor: MsColors.yellow,
                                    foregroundColor: MsColors.black,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(16))))),
                      ]),
                      const SizedBox(height: 10),
                      MsCard(
                          padding: const EdgeInsets.all(12),
                          radius: 18,
                          child: Column(children: [
                            Row(children: [
                              Text(monthName(now.month),
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900)),
                              const Spacer(),
                              Text('${now.year}',
                                  style: const TextStyle(
                                      color: MsColors.muted, fontSize: 14)),
                              const Icon(ExpoIcons.chevron_right,
                                  color: MsColors.muted, size: 20),
                            ]),
                            const SizedBox(height: 10),
                            Row(children: [
                              for (final d in week)
                                Expanded(
                                    child: Column(children: [
                                  Text(
                                      const [
                                        'MON',
                                        'TUE',
                                        'WED',
                                        'THU',
                                        'FRI',
                                        'SAT',
                                        'SUN'
                                      ][d.weekday - 1],
                                      style: const TextStyle(
                                          color: MsColors.muted,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 11)),
                                  const SizedBox(height: 5),
                                  Container(
                                      width: 36,
                                      height: 36,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: d.day == now.day &&
                                                  d.month == now.month
                                              ? MsColors.black
                                              : Colors.transparent),
                                      child: Text('${d.day}',
                                          style: TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w800,
                                              color: d.day == now.day &&
                                                      d.month == now.month
                                                  ? Colors.white
                                                  : null))),
                                  const SizedBox(height: 3),
                                  if (hasEvent(d))
                                    Container(
                                        width: 6,
                                        height: 6,
                                        decoration: const BoxDecoration(
                                            color: MsColors.green,
                                            shape: BoxShape.circle))
                                  else
                                    const SizedBox(height: 6),
                                ]))
                            ]),
                          ])),
                      const SizedBox(height: 12),
                      const Text('Upcoming in your school',
                          style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5)),
                      const SizedBox(height: 9),
                      if (loading || error != null)
                        LoadState(loading: loading, error: error, onRetry: load)
                      else if (events.isEmpty)
                        const Padding(
                            padding: EdgeInsets.all(28),
                            child: Text(
                                'No school events yet. Anybody can create one.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: MsColors.muted, fontSize: 16)))
                      else
                        for (var i = 0; i < events.length; i++) ...[
                          Builder(builder: (_) {
                            final e =
                                Map<String, dynamic>.from(events[i] as Map);
                            final at = e['eventAt'] is num
                                ? DateTime.fromMillisecondsSinceEpoch(
                                    (e['eventAt'] as num).toInt())
                                : null;
                            final isInterested = e['interested'] == true;
                            final cols = [
                              const Color(0xFFFFD34D),
                              const Color(0xFF8FE388),
                              const Color(0xFFFF8A8A)
                            ];
                            final col = cols[i % cols.length];
                            return MsCard(
                                padding: const EdgeInsets.all(11),
                                radius: 18,
                                child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                          width: 60,
                                          height: 72,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                              color: col,
                                              borderRadius:
                                                  BorderRadius.circular(15),
                                              boxShadow: const [
                                                BoxShadow(
                                                    color: Color(0x1A000000),
                                                    blurRadius: 10,
                                                    offset: Offset(0, 5))
                                              ]),
                                          child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Text(
                                                    at == null
                                                        ? '--'
                                                        : '${at.day}'
                                                            .padLeft(2, '0'),
                                                    style: const TextStyle(
                                                        fontSize: 26,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        height: 1,
                                                        color: MsColors.black)),
                                                Text(
                                                    at == null
                                                        ? ''
                                                        : monthShort(at.month),
                                                    style: const TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        color: MsColors.black)),
                                              ])),
                                      const SizedBox(width: 12),
                                      Expanded(
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                            // Full real title: wraps to 2 lines, never ellipsised.
                                            Text('${e['title']}',
                                                style: const TextStyle(
                                                    fontSize: 17,
                                                    fontWeight: FontWeight.w900,
                                                    height: 1.12)),
                                            const SizedBox(height: 5),
                                            Row(children: [
                                              const Icon(ExpoIcons.schedule,
                                                  size: 16),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                  child: Text(
                                                      '${at == null ? '' : clock(at)}'
                                                      '${'${e['note'] ?? ''}'.isNotEmpty ? ' - ${e['note']}' : ''}',
                                                      style: const TextStyle(
                                                          fontSize: 13)))
                                            ]),
                                            const SizedBox(height: 4),
                                            Row(children: [
                                              const Icon(
                                                  ExpoIcons.people_outline,
                                                  size: 16),
                                              const SizedBox(width: 6),
                                              Text(
                                                  '${e['interestedCount'] ?? e['interested_count'] ?? 0} interested',
                                                  style: const TextStyle(
                                                      color: MsColors.muted,
                                                      fontSize: 13))
                                            ]),
                                            const SizedBox(height: 9),
                                            Row(children: [
                                              Expanded(
                                                  child: isInterested
                                                      ? FilledButton.icon(
                                                          style: FilledButton.styleFrom(
                                                              backgroundColor: MsColors
                                                                  .black,
                                                              foregroundColor:
                                                                  Colors.white,
                                                              padding: const EdgeInsets.symmetric(
                                                                  vertical: 9),
                                                              tapTargetSize: MaterialTapTargetSize
                                                                  .shrinkWrap,
                                                              shape: RoundedRectangleBorder(
                                                                  borderRadius:
                                                                      BorderRadius.circular(
                                                                          20))),
                                                          onPressed: () =>
                                                              interested(e),
                                                          icon: const Icon(
                                                              ExpoIcons.check,
                                                              size: 17),
                                                          label: const FittedBox(
                                                              fit: BoxFit.scaleDown,
                                                              child: Text('Interested', maxLines: 1, softWrap: false, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5))))
                                                      : OutlinedButton(style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 9), tapTargetSize: MaterialTapTargetSize.shrinkWrap, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))), onPressed: () => interested(e), child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Interested', maxLines: 1, softWrap: false, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5))))),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                  child: InkWell(
                                                      onTap: () =>
                                                          interested(e),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              20),
                                                      child: Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  vertical: 9,
                                                                  horizontal:
                                                                      4),
                                                          decoration: BoxDecoration(
                                                              color: isInterested
                                                                  ? const Color(
                                                                      0xFFFFF0C2)
                                                                  : MsColors
                                                                      .grey,
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          20)),
                                                          child: Row(
                                                              mainAxisAlignment:
                                                                  MainAxisAlignment
                                                                      .center,
                                                              children: [
                                                                Icon(
                                                                    isInterested
                                                                        ? ExpoIcons
                                                                            .notifications_active
                                                                        : ExpoIcons
                                                                            .notifications_none,
                                                                    size: 17,
                                                                    color: isInterested
                                                                        ? MsColors
                                                                            .black
                                                                        : MsColors
                                                                            .muted),
                                                                const SizedBox(
                                                                    width: 5),
                                                                Flexible(
                                                                    child: FittedBox(
                                                                        fit: BoxFit
                                                                            .scaleDown,
                                                                        child: Text(
                                                                            isInterested
                                                                                ? 'Reminder on'
                                                                                : 'Remind me',
                                                                            maxLines:
                                                                                1,
                                                                            softWrap:
                                                                                false,
                                                                            style: TextStyle(
                                                                                fontWeight: FontWeight.w800,
                                                                                fontSize: 13,
                                                                                color: isInterested ? MsColors.black : MsColors.muted)))),
                                                              ])))),
                                            ]),
                                          ])),
                                    ]));
                          }),
                          const SizedBox(height: 10),
                        ],
                    ]))));
  }
}
