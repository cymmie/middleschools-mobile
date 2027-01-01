import 'dart:convert';
import '../../host/expo_icons.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../host/api_client.dart';
import '../../host/crypto_keys.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../../host/push_calls.dart';
import '../../host/media_cache.dart';
import '../menu/menu_screens.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback onSignedOut;
  const SettingsScreen({super.key, required this.onSignedOut});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final settings = AppSettings.instance;
  int cacheBytes = 0;
  bool loadingCache = true;
  @override
  void initState() {
    super.initState();
    measureCache();
  }

  Future<Directory> cacheDir() async {
    final d = await getTemporaryDirectory();
    return Directory('${d.path}/ms_cache');
  }

  Future<void> measureCache() async {
    var total = 0;
    try {
      final p = await SharedPreferences.getInstance();
      for (final k in p.getKeys()) {
        total += '${p.get(k)}'.length;
      }
      final dir = await cacheDir();
      if (await dir.exists()) {
        await for (final f in dir.list(recursive: true)) {
          if (f is File) total += await f.length();
        }
      }
      // The bounded download-once media cache is the big one;
      // the old measure missed it entirely (wrong directory).
      total += await MsMediaCache.totalBytes();
    } catch (_) {}
    if (mounted)
      setState(() {
        cacheBytes = total;
        loadingCache = false;
      });
  }

  String fmt(int b) => b < 1024
      ? '$b B'
      : b < 1024 * 1024
          ? '${(b / 1024).toStringAsFixed(1)} KB'
          : b < 1024 * 1024 * 1024
              ? '${(b / 1024 / 1024).toStringAsFixed(1)} MB'
              : '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  Future<void> freeStorage() async {
    final dir = await cacheDir();
    if (await dir.exists()) await dir.delete(recursive: true);
    await MsMediaCache.clearAll();
    final p = await SharedPreferences.getInstance();
    for (final k in p.getKeys().toList()) {
      if (k.startsWith('cache_') || k == 'sync_last') await p.remove(k);
    }
    await measureCache();
    if (mounted)
      snack(context, 'Cache cleared. Your account and chats are safe.');
  }

  Future<void> exportBackup() async {
    try {
      final chats = await ApiClient.instance.getJson('/api/chats/list');
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/middleschools-chats-backup.json');
      await file.writeAsString(jsonEncode({
        'exportedAt': DateTime.now().toIso8601String(),
        'user': ApiClient.instance.user,
        'chats': chats,
        'note':
            'Encrypted message bodies stay encrypted. This backup lists your chats and groups.'
      }));
      if (mounted) snack(context, 'Backup saved on this phone: ${file.path}');
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  Future<void> changePassword() async {
    final cur = TextEditingController();
    final next = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Change password'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      controller: cur,
                      obscureText: true,
                      decoration:
                          const InputDecoration(labelText: 'Current password')),
                  const SizedBox(height: 10),
                  TextField(
                      controller: next,
                      obscureText: true,
                      decoration: const InputDecoration(
                          labelText: 'New password, at least 6 characters')),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Change'))
                ]));
    if (ok != true) return;
    try {
      // Re-lock the encrypted key backup with the new password,
      // exactly like PWA, or next login cannot restore chats.
      try {
        await KeyService.instance.syncWithPassword(cur.text);
      } catch (_) {}
      String? keyBackup;
      try {
        keyBackup = await KeyService.instance.buildBackupCiphertext(next.text);
      } catch (_) {}
      await ApiClient.instance.postJson('/api/settings/password', {
        'currentPassword': cur.text,
        'newPassword': next.text,
        if (keyBackup != null) 'keyBackup': keyBackup
      });
      if (mounted) snack(context, 'Password changed');
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  Future<void> deleteAccount() async {
    final pw = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Delete account'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text(
                      'This deletes your account, posts, messages and friendships. This cannot be undone.'),
                  const SizedBox(height: 10),
                  TextField(
                      controller: pw,
                      obscureText: true,
                      decoration:
                          const InputDecoration(labelText: 'Your password')),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      style:
                          FilledButton.styleFrom(backgroundColor: MsColors.red),
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Delete'))
                ]));
    if (ok != true) return;
    try {
      await ApiClient.instance
          .postJson('/api/settings/delete-account', {'password': pw.text});
      await PushCalls.unregisterToken();
      await ApiClient.instance.logout();
      widget.onSignedOut();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  Widget row(IconData icon, String title, String sub, VoidCallback? onTap,
          {Color? color, Widget? trailing, bool danger = false}) =>
      InkWell(
          onTap: onTap,
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(children: [
                Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                        color:
                            (color ?? MsColors.yellow).withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(10)),
                    child: Icon(icon,
                        color: danger ? MsColors.red : MsColors.black,
                        size: 19)),
                const SizedBox(width: 10),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(title,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              height: 1.15,
                              color: danger ? MsColors.red : null)),
                      Text(sub,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: MsColors.muted,
                              fontSize: 11.5,
                              height: 1.15)),
                    ])),
                const SizedBox(width: 6),
                trailing ??
                    const Icon(ExpoIcons.chevron_right_rounded,
                        color: MsColors.muted, size: 20),
              ])));
  Widget divider() =>
      const Divider(height: 1, indent: 56, endIndent: 12, color: MsColors.line);
  Widget gap() => const SizedBox(height: 9);
  @override
  Widget build(BuildContext c) {
    final me = ApiClient.instance.user ?? {};
    // Correction 5: Premium/Admin shows Premium Plan, never
    // Free Plan. The old flag missed admin/official and
    // verified_until subscribers.
    final premium = msIsPremiumUser(me);
    final premiumUntil = msPremiumUntil(me);
    return Scaffold(
        appBar: AppBar(
            leading: IconButton(
                icon: const Icon(ExpoIcons.arrow_back_ios_new, size: 18),
                onPressed: () => Navigator.maybePop(c)),
            title:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Settings',
                  style: TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 22, height: 1.1)),
              Container(width: 36, height: 2.5, color: MsColors.yellow),
            ]),
            actions: [
              Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: MsIconButton(
                      icon: ExpoIcons.settings_outlined,
                      onTap: () => snack(c, 'Settings')))
            ]),
        body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
            children: [
              MsCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      leading: MsAvatar(
                          name: ApiClient.instance.myName,
                          imageUrl: ApiClient.instance.userMedia(me, 'avatar'),
                          radius: 23),
                      title: Row(children: [
                        Flexible(
                            child: Text(ApiClient.instance.myName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: 15),
                                overflow: TextOverflow.ellipsis)),
                        if (hasVerifiedBadge(me)) ...[
                          const SizedBox(width: 5),
                          MsVerifiedBadge(
                              pink: isPinkBadge(ApiClient.instance.myName),
                              size: 15)
                        ]
                      ]),
                      subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                '${me['school'] ?? 'Student'} - ${me['class_level'] ?? me['classLevel'] ?? ''}',
                                style: const TextStyle(
                                    color: MsColors.muted, fontSize: 11),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                softWrap: false),
                            const SizedBox(height: 3),
                            Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                    color: const Color(0xFFFFF3C4),
                                    borderRadius: BorderRadius.circular(8)),
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                          ExpoIcons.workspace_premium_rounded,
                                          size: 12,
                                          color: MsColors.black),
                                      const SizedBox(width: 4),
                                      Text(msPlanLabel(me),
                                          style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w900,
                                              color: MsColors.black))
                                    ])),
                          ]),
                      trailing: const CircleAvatar(
                          backgroundColor: MsColors.black,
                          radius: 15,
                          child: Icon(ExpoIcons.chevron_right,
                              color: Colors.white, size: 17)),
                      onTap: () => Navigator.maybePop(c))),
              gap(),
              MsCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    row(
                        settings.themeChoice == 'dark'
                            ? ExpoIcons.dark_mode_outlined
                            : settings.themeChoice == 'light'
                                ? ExpoIcons.light_mode_outlined
                                : ExpoIcons.brightness_auto_outlined,
                        'Theme',
                        'Appearance for the app', () async {
                      await settings.cycleTheme();
                      if (mounted) setState(() {});
                    },
                        trailing: const Icon(ExpoIcons.swap_horiz_rounded,
                            color: MsColors.muted)),
                    divider(),
                    row(
                        ExpoIcons.workspace_premium_outlined,
                        'MiddleSchools Premium',
                        premium
                            ? (premiumUntil != null
                                ? 'Subscribed - Premium active, valid till '
                                    '${premiumUntil.day}/${premiumUntil.month}/${premiumUntil.year}'
                                : 'Subscribed - Premium active')
                            : 'Blue badge, calls & stickers - ₦1,000 / 30 days',
                        () {
                      Navigator.push(
                          c,
                          MaterialPageRoute(
                              builder: (_) => const PremiumScreen()));
                    }, color: MsColors.yellow),
                    divider(),
                    row(ExpoIcons.lock_outline, 'Change Password',
                        'Update your account password', changePassword,
                        color: MsColors.green),
                    divider(),
                    row(ExpoIcons.shield_outlined, 'Privacy',
                        'Control who can find you and reach you', () {
                      Navigator.push(
                          c,
                          MaterialPageRoute(
                              builder: (_) => const PrivacyScreen()));
                    }),
                    divider(),
                    row(ExpoIcons.school_outlined, 'School verification',
                        'Confirm you truly belong to your school', () {
                      Navigator.push(
                          c,
                          MaterialPageRoute(
                              builder: (_) =>
                                  const SchoolVerificationScreen()));
                    }, color: MsColors.green),
                    divider(),
                    row(ExpoIcons.notifications_none, 'Notifications',
                        'Messages, updates & reminders', null,
                        color: MsColors.green,
                        trailing: Transform.scale(
                            scale: 0.85,
                            child: Switch(
                                value: settings.notifications,
                                activeThumbColor: Colors.white,
                                activeTrackColor: MsColors.green,
                                inactiveTrackColor: const Color(0xFFE3E3E0),
                                inactiveThumbColor: Colors.white,
                                onChanged: (v) async {
                                  settings.notifications = v;
                                  await settings.save();
                                  setState(() {});
                                }))),
                    divider(),
                    row(ExpoIcons.storage_outlined, 'Storage and Data',
                        '${loadingCache ? 'Measuring' : fmt(cacheBytes)} used - Manage cache',
                        () {
                      Navigator.push(
                          c,
                          MaterialPageRoute(
                              builder: (_) => StorageDataScreen(
                                  cacheBytes: cacheBytes,
                                  fmt: fmt,
                                  onClear: freeStorage,
                                  onBackup: exportBackup)));
                    }, color: MsColors.green),
                    divider(),
                    row(ExpoIcons.cloud_upload_outlined, 'Chats Backup',
                        'Export backup to this phone', exportBackup),
                    divider(),
                    row(ExpoIcons.download_outlined, 'Media Auto Download',
                        'Photos, videos & documents', null,
                        color: MsColors.green,
                        trailing: Transform.scale(
                            scale: 0.85,
                            child: Switch(
                                value: settings.autoDownload != 'never',
                                activeThumbColor: Colors.white,
                                activeTrackColor: MsColors.green,
                                inactiveTrackColor: const Color(0xFFE3E3E0),
                                inactiveThumbColor: Colors.white,
                                onChanged: (v) async {
                                  settings.autoDownload = v ? 'wifi' : 'never';
                                  await settings.save();
                                  setState(() {});
                                }))),
                    divider(),
                    row(ExpoIcons.shield_outlined, 'Safety Centre',
                        'Report, block & safety tools', () {
                      Navigator.push(
                          c,
                          MaterialPageRoute(
                              builder: (_) => const SafetyScreen()));
                    }, color: MsColors.green),
                    divider(),
                    row(ExpoIcons.groups_outlined, 'Community Standards',
                        'Rules for a safe community', () {
                      Navigator.push(
                          c,
                          MaterialPageRoute(
                              builder: (_) =>
                                  const CommunityStandardsScreen()));
                    }),
                    divider(),
                    row(ExpoIcons.headset_mic_outlined, 'Customer Support',
                        'Help centre & FAQs', () async {
                      final uri = Uri.parse('tel:+2348022686075');
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri);
                      } else if (c.mounted) snack(c, 'Call +2348022686075');
                    },
                        trailing:
                            Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(ExpoIcons.chevron_right,
                              color: MsColors.muted),
                          const SizedBox(width: 6),
                          Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                  color: MsColors.yellow,
                                  borderRadius: BorderRadius.circular(10)),
                              child: const Text('24/7',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 10.5))),
                        ])),
                  ])),
              gap(),
              Container(
                  decoration: msCardDecoration(c,
                          radius: 16, color: const Color(0xFFFFF1F1))
                      .copyWith(
                          border: Border.all(color: const Color(0xFFFFC9C9))),
                  child: row(ExpoIcons.delete_outline, 'Delete Account',
                      'Permanently remove your account', deleteAccount,
                      color: MsColors.red, danger: true)),
              const SizedBox(height: 11),
              SizedBox(
                  height: 46,
                  child: FilledButton(
                      onPressed: () async {
                        await PushCalls.unregisterToken();
                        await ApiClient.instance.logout();
                        widget.onSignedOut();
                      },
                      style: FilledButton.styleFrom(
                          backgroundColor: MsColors.black,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13))),
                      child: const Row(children: [
                        Icon(ExpoIcons.logout_rounded, size: 19),
                        Spacer(),
                        Text('Logout',
                            style: TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 14.5)),
                        Spacer(),
                        Icon(ExpoIcons.arrow_forward_rounded, size: 19)
                      ]))),
              const SizedBox(height: 12),
              const Center(
                  child: Text('MiddleSchools\nVersion 0.3.56',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: MsColors.muted, fontSize: 11))),
            ]));
  }
}

class StorageDataScreen extends StatefulWidget {
  final int cacheBytes;
  final String Function(int) fmt;
  final Future<void> Function() onClear;
  final Future<void> Function() onBackup;
  const StorageDataScreen(
      {super.key,
      required this.cacheBytes,
      required this.fmt,
      required this.onClear,
      required this.onBackup});
  @override
  State<StorageDataScreen> createState() => _StorageDataScreenState();
}

class _StorageDataScreenState extends State<StorageDataScreen> {
  final settings = AppSettings.instance;
  Map<String, int> cats = {
    'Media': 0,
    'Chats': 0,
    'Documents': 0,
    'Voice Notes': 0,
    'Other': 0
  };
  @override
  void initState() {
    super.initState();
    cats['Other'] = widget.cacheBytes;
    scan();
  }

  // Real per-category bytes measured on this phone. Each file is
  // counted once, in one category; anything uncategorised (and the
  // measured cache the scan cannot see, e.g. preferences) is Other.
  // The legend therefore shows the true breakdown, never the total
  // repeated on every row.
  String fmtBytes(int b) => b < 1024
      ? '$b B'
      : b < 1024 * 1024
          ? '${(b / 1024).toStringAsFixed(1)} KB'
          : b < 1024 * 1024 * 1024
              ? '${(b / 1024 / 1024).toStringAsFixed(1)} MB'
              : '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  Future<void> scan() async {
    // Refresh the real TrafficStats session total (all app
    // traffic: photos, video, calls, chat) before painting it.
    await MsDataMeter.instance.sampleNativeTraffic();
    final next = {
      'Media': 0,
      'Chats': 0,
      'Documents': 0,
      'Voice Notes': 0,
      'Other': 0
    };
    try {
      for (final dir in [
        await getApplicationDocumentsDirectory(),
        await getTemporaryDirectory(),
        await getApplicationSupportDirectory()
      ]) {
        if (!await dir.exists()) continue;
        await for (final f in dir.list(recursive: true)) {
          if (f is! File) continue;
          final n = f.path.toLowerCase();
          final len = await f.length();
          if (RegExp(r'\.(jpg|jpeg|png|webp|mp4|mov)$').hasMatch(n))
            next['Media'] = next['Media']! + len;
          else if (n.contains('backup') || n.endsWith('.json'))
            next['Chats'] = next['Chats']! + len;
          else if (RegExp(r'\.(pdf|doc|docx|txt)$').hasMatch(n))
            next['Documents'] = next['Documents']! + len;
          else if (RegExp(r'\.(mp3|m4a|ogg|wav)$').hasMatch(n))
            next['Voice Notes'] = next['Voice Notes']! + len;
          else
            next['Other'] = next['Other']! + len;
        }
      }
    } catch (_) {}
    final scanned = next.values.fold(0, (a, b) => a + b);
    if (scanned < widget.cacheBytes)
      next['Other'] = next['Other']! + (widget.cacheBytes - scanned);
    if (mounted) setState(() => cats = next);
  }

  int get total => cats.values.fold(0, (a, b) => a + b);
  Widget toggle(IconData icon, String title, String sub, bool value,
          ValueChanged<bool> onChanged,
          {Color? color}) =>
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(children: [
            Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: (color ?? MsColors.yellow).withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(11)),
                child: Icon(icon, color: MsColors.black, size: 20)),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                          height: 1.15)),
                  Text(sub,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: MsColors.muted, fontSize: 11.5, height: 1.15)),
                ])),
            Transform.scale(
                scale: 0.85,
                child: Switch(
                    value: value,
                    activeThumbColor: Colors.white,
                    activeTrackColor: MsColors.green,
                    inactiveTrackColor: const Color(0xFFE3E3E0),
                    inactiveThumbColor: Colors.white,
                    onChanged: onChanged)),
          ]));
  Widget divider() =>
      const Divider(height: 1, indent: 58, endIndent: 12, color: MsColors.line);
  @override
  Widget build(BuildContext c) {
    final colors = [
      MsColors.yellow,
      MsColors.red,
      MsColors.green,
      MsColors.black,
      Colors.grey
    ];
    return Scaffold(
        appBar: AppBar(
            toolbarHeight: 68,
            leading: IconButton(
                icon: const Icon(ExpoIcons.arrow_back_rounded),
                onPressed: () => Navigator.maybePop(c)),
            title:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const MsLogo(),
              const SizedBox(height: 3),
              const Text('Storage and Data',
                  style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 20,
                      letterSpacing: -0.5,
                      height: 1.1)),
              const Text('Manage storage, downloads & data usage',
                  style: TextStyle(
                      color: MsColors.muted, fontSize: 11, height: 1.15)),
            ]),
            actions: [
              PopupMenuButton<String>(
                  itemBuilder: (_) => [
                        const PopupMenuItem(
                            value: 'clear', child: Text('Clear cache'))
                      ],
                  onSelected: (_) async {
                    await widget.onClear();
                    await scan();
                  })
            ]),
        body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
            children: [
              MsCard(
                  padding: const EdgeInsets.all(13),
                  child: Column(children: [
                    Row(children: [
                      SizedBox(
                          width: 104,
                          height: 104,
                          child: Stack(alignment: Alignment.center, children: [
                            CustomPaint(
                                size: const Size(104, 104),
                                painter: _DonutPainter(
                                    cats.values.toList(), colors)),
                            Column(mainAxisSize: MainAxisSize.min, children: [
                              Text(fmtBytes(total),
                                  style: const TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w900,
                                      height: 1.1)),
                              const Text('used by MiddleSchools',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: MsColors.muted,
                                      fontSize: 10,
                                      height: 1.15)),
                            ]),
                          ])),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(children: [
                        for (var i = 0; i < cats.length; i++)
                          Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 3.5),
                              child: Row(children: [
                                Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                        color: colors[i],
                                        shape: BoxShape.circle)),
                                const SizedBox(width: 7),
                                Expanded(
                                    child: Text(cats.keys.elementAt(i),
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            const TextStyle(fontSize: 12.5))),
                                Text(
                                    total == 0
                                        ? fmtBytes(cats.values.elementAt(i))
                                        : '${fmtBytes(cats.values.elementAt(i))}  ${(cats.values.elementAt(i) * 100 / total).round()}%',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5)),
                              ])),
                      ])),
                    ]),
                    const SizedBox(height: 11),
                    ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: Row(children: [
                          for (var i = 0; i < cats.length; i++)
                            Expanded(
                                flex: total == 0
                                    ? 1
                                    : (cats.values.elementAt(i) *
                                            100 ~/
                                            total) +
                                        1,
                                child: Container(height: 7, color: colors[i]))
                        ])),
                  ])),
              const SizedBox(height: 9),
              MsCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                                color: const Color(0xFFFFE1E1),
                                borderRadius: BorderRadius.circular(11)),
                            child: const Icon(
                                ExpoIcons.cleaning_services_outlined,
                                color: MsColors.red,
                                size: 20)),
                        title: const Text('Free Up Storage',
                            style: TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 13.5)),
                        subtitle: const Text(
                            'Review large files and chats to free space',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: MsColors.muted, fontSize: 11.5)),
                        trailing:
                            Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                  color: const Color(0xFFFFF3C4),
                                  borderRadius: BorderRadius.circular(7)),
                              child: Text(fmtBytes(widget.cacheBytes),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 10.5))),
                          const Icon(ExpoIcons.chevron_right,
                              color: MsColors.muted, size: 20)
                        ]),
                        onTap: () async {
                          await widget.onClear();
                          await scan();
                        }),
                    divider(),
                    ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                                color: MsColors.green,
                                borderRadius: BorderRadius.circular(11)),
                            child: const Icon(ExpoIcons.data_saver_on_outlined,
                                color: Colors.white, size: 20)),
                        title: const Text('Data used this session',
                            style: TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 13.5)),
                        subtitle: Text(
                            '${fmtBytes(MsDataMeter.instance.totalBytes)} measured - '
                            '${MsDataMeter.instance.mbPer10Minutes().toStringAsFixed(1)} MB per 10 minutes',
                            style: const TextStyle(
                                color: MsColors.muted, fontSize: 11.5))),
                    divider(),
                    ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                                color: MsColors.black,
                                borderRadius: BorderRadius.circular(11)),
                            child: const Icon(ExpoIcons.cloud_upload_outlined,
                                color: Colors.white, size: 20)),
                        title: const Text('Chats Backup',
                            style: TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 13.5)),
                        subtitle: const Text('Export chat backup to this phone',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: MsColors.muted, fontSize: 11.5)),
                        trailing: const Icon(ExpoIcons.chevron_right,
                            color: MsColors.muted, size: 20),
                        onTap: widget.onBackup),
                  ])),
              const SizedBox(height: 12),
              Row(children: [
                const Expanded(
                    child: Text('Media Auto Download',
                        style: TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 14.5))),
                Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: MsColors.grey,
                        borderRadius: BorderRadius.circular(9)),
                    child: Text(
                        settings.autoDownload == 'wifi'
                            ? 'When on Wi-Fi'
                            : settings.autoDownload == 'mobile'
                                ? 'Wi-Fi & data'
                                : 'Never',
                        style: const TextStyle(
                            fontSize: 10.5, color: MsColors.muted)))
              ]),
              const SizedBox(height: 7),
              MsCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    toggle(
                        ExpoIcons.wifi,
                        'On Wi-Fi',
                        'Auto-download on Wi-Fi',
                        settings.autoDownload == 'wifi' ||
                            settings.autoDownload == 'mobile', (v) async {
                      settings.autoDownload = v ? 'wifi' : 'never';
                      await settings.save();
                      setState(() {});
                    }),
                    divider(),
                    toggle(
                        ExpoIcons.signal_cellular_alt,
                        'On Mobile Data',
                        'Auto-download on mobile data',
                        settings.autoDownload == 'mobile', (v) async {
                      settings.autoDownload = v ? 'mobile' : 'wifi';
                      await settings.save();
                      setState(() {});
                    }, color: MsColors.green),
                    divider(),
                    toggle(
                        ExpoIcons.block_outlined,
                        'Never',
                        "Don't auto-download media",
                        settings.autoDownload == 'never', (v) async {
                      settings.autoDownload = v ? 'never' : 'wifi';
                      await settings.save();
                      setState(() {});
                    }, color: Colors.grey),
                  ])),
              const SizedBox(height: 10),
              MsCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    toggle(
                        ExpoIcons.photo_outlined,
                        'Save to Gallery',
                        'Save received media to device gallery',
                        settings.saveToGallery, (v) async {
                      settings.saveToGallery = v;
                      await settings.save();
                      setState(() {});
                    }),
                    divider(),
                    toggle(
                        ExpoIcons.data_saver_on_outlined,
                        'Data Saver',
                        'Reduce data usage for calls & media',
                        settings.dataSaver, (v) async {
                      settings.dataSaver = v;
                      await settings.save();
                      setState(() {});
                    }, color: Colors.grey),
                    divider(),
                    toggle(
                        ExpoIcons.play_circle_outline,
                        'Video Autoplay on Mobile Data',
                        'Autoplay videos when using mobile data',
                        settings.videoAutoplayMobileData, (v) async {
                      settings.videoAutoplayMobileData = v;
                      await settings.save();
                      setState(() {});
                    }, color: MsColors.red),
                  ])),
              const SizedBox(height: 10),
              MsCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        leading:
                            const Icon(ExpoIcons.layers_outlined, size: 21),
                        title: const Text('Cache Size',
                            style: TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 13.5)),
                        subtitle: const Text(
                            'Temporary files from MiddleSchools',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: MsColors.muted, fontSize: 11.5)),
                        trailing: Text(fmtBytes(widget.cacheBytes),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 13))),
                    Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 11),
                        child: FilledButton.icon(
                            onPressed: () async {
                              await widget.onClear();
                              await scan();
                            },
                            icon: const Icon(ExpoIcons.delete_outline),
                            label: const Text('Clear Cache'),
                            style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFFFE1E1),
                                foregroundColor: MsColors.red,
                                minimumSize: const Size.fromHeight(40),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12))))),
                  ])),
              const SizedBox(height: 11),
              const Center(
                  child: Text('MiddleSchools v0.3.56 - Storage & Data',
                      style: TextStyle(color: MsColors.muted, fontSize: 11))),
            ]));
  }
}

class _DonutPainter extends CustomPainter {
  final List<int> values;
  final List<Color> colors;
  _DonutPainter(this.values, this.colors);
  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<int>(0, (a, b) => a + b);
    var start = -1.57;
    final rect = Offset.zero & size;
    if (total == 0) {
      canvas.drawArc(
          rect.deflate(10),
          0,
          6.283,
          false,
          Paint()
            ..color = Colors.grey.shade300
            ..style = PaintingStyle.stroke
            ..strokeWidth = 19);
      return;
    }
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * 6.283;
      if (sweep > 0)
        canvas.drawArc(
            rect.deflate(10),
            start,
            sweep,
            false,
            Paint()
              ..color = colors[i]
              ..style = PaintingStyle.stroke
              ..strokeWidth = 19);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => old.values != values;
}

/// Correction 5: mobile Settings Privacy carries the full
/// PWA Privacy contents, not an empty Safety page. The PWA
/// Settings order is Blocked students, then Privacy; both
/// live here so the student finds the blocked list and the
/// unblock button under Privacy, exactly as named.
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});
  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  Map<String, dynamic>? privacy;
  List<Map<String, dynamic>>? blocked;
  String? privacyError;
  String? blockedError;
  final Set<String> saving = {};
  final Set<String> unblocking = {};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    await Future.wait([loadPrivacy(), loadBlocked()]);
  }

  Future<void> loadPrivacy() async {
    try {
      final d = await ApiClient.instance.getJson('/api/settings/privacy');
      final raw = d is Map ? d['privacy'] : null;
      if (mounted)
        setState(() {
          privacy = {
            'discoverable': true,
            'friendRequests': true,
            'profilePublic': true,
            'typing': true,
            'friendsVisibility': 'everybody',
            if (raw is Map) ...Map<String, dynamic>.from(raw),
          };
          privacyError = null;
        });
    } catch (e) {
      if (mounted) setState(() => privacyError = '$e');
    }
  }

  Future<void> loadBlocked() async {
    try {
      final d = await ApiClient.instance.getJson('/api/blocks');
      final raw = d is Map ? d['blocked'] : null;
      if (mounted)
        setState(() {
          blocked = [
            if (raw is List)
              for (final u in raw)
                if (u is Map) Map<String, dynamic>.from(u),
          ];
          blockedError = null;
        });
    } catch (e) {
      if (mounted) setState(() => blockedError = '$e');
    }
  }

  bool toggleValue(String key) => privacy?[key] != false;
  Future<void> savePrivacy(Map<String, dynamic> next, String okText) async {
    final before = privacy == null ? null : Map<String, dynamic>.from(privacy!);
    setState(() => privacy = next);
    try {
      final d =
          await ApiClient.instance.postJson('/api/settings/privacy', next);
      final raw = d is Map ? d['privacy'] : null;
      if (mounted) {
        setState(() {
          if (raw is Map)
            privacy = {...next, ...Map<String, dynamic>.from(raw)};
        });
        ScaffoldMessenger.of(context).clearSnackBars();
        snack(context, okText);
      }
    } catch (e) {
      if (mounted) {
        setState(() => privacy = before);
        snack(context, '$e');
      }
    }
  }

  Future<void> setToggle(String key, bool on) async {
    if (privacy == null || saving.contains(key)) return;
    saving.add(key);
    await savePrivacy({...privacy!, key: on}, 'Privacy updated.');
    saving.remove(key);
    if (mounted) setState(() {});
  }

  Future<void> setFriendsVisibility(String value) async {
    if (privacy == null || saving.contains('friendsVisibility')) return;
    if (privacy!['friendsVisibility'] == value) return;
    saving.add('friendsVisibility');
    await savePrivacy(
        {...privacy!, 'friendsVisibility': value}, 'Friends visibility saved.');
    saving.remove('friendsVisibility');
    if (mounted) setState(() {});
  }

  Future<void> unblock(Map<String, dynamic> user) async {
    final id = '${user['id'] ?? ''}';
    if (id.isEmpty || unblocking.contains(id)) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Unblock this student?'),
                content: const Text(
                    'They will be able to see your profile and send you a '
                    'friend request again.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Unblock')),
                ]));
    if (ok != true || !mounted) return;
    setState(() => unblocking.add(id));
    try {
      await ApiClient.instance.deleteJson('/api/block/$id');
      if (mounted) {
        setState(() => blocked?.removeWhere((u) => '${u['id']}' == id));
        ScaffoldMessenger.of(context).clearSnackBars();
        snack(context, 'Unblocked.');
      }
    } catch (e) {
      if (mounted) snack(context, '$e');
    } finally {
      unblocking.remove(id);
      if (mounted) setState(() {});
    }
  }

  Widget sectionHead(IconData icon, String title) => Row(children: [
        Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: MsColors.yellow.withValues(alpha: 0.24),
                borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: MsColors.black, size: 19)),
        const SizedBox(width: 10),
        Expanded(
            child: Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.w900, fontSize: 16))),
      ]);
  Widget errorRetry(String error, VoidCallback retry) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(error, style: const TextStyle(color: MsColors.red, height: 1.35)),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: retry, child: const Text('Try again')),
      ]);
  // Correction 5 exact switch: the PWA premium gold switch
  // from Zenas's screenshot. Gold gradient pill 50x29 below
  // the label, white 23px thumb, grey #cbd5e1 when off.
  // PWA source: .privacy-row .switch in index.html, premium
  // --grad linear-gradient(120deg,#a87400,#f6c453 55%,#d4a017).
  Widget privacyToggle(String key, String label, String desc) {
    final on = toggleValue(key);
    final enabled = !saving.contains(key);
    return Semantics(
        button: true,
        toggled: on,
        label: label,
        child: InkWell(
            onTap: enabled ? () => setToggle(key, !on) : null,
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              height: 1.2)),
                      const SizedBox(height: 2),
                      Text(desc,
                          style: const TextStyle(
                              color: MsColors.muted,
                              fontSize: 13.5,
                              height: 1.3)),
                      const SizedBox(height: 10),
                      AnimatedContainer(
                          key: ValueKey('privacy-switch-$key'),
                          duration: const Duration(milliseconds: 200),
                          width: 50,
                          height: 29,
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: on ? null : const Color(0xFFCBD5E1),
                              gradient: on
                                  ? const LinearGradient(
                                      begin: Alignment(-0.87, -0.5),
                                      end: Alignment(0.87, 0.5),
                                      colors: [
                                          Color(0xFFA87400),
                                          Color(0xFFF6C453),
                                          Color(0xFFD4A017)
                                        ],
                                      stops: [
                                          0,
                                          0.55,
                                          1
                                        ])
                                  : null),
                          child: AnimatedAlign(
                              duration: const Duration(milliseconds: 200),
                              alignment: on
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 3),
                                  child: Container(
                                      width: 23,
                                      height: 23,
                                      decoration: BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                                color: Colors.black
                                                    .withValues(alpha: 0.25),
                                                blurRadius: 4,
                                                offset: const Offset(0, 1))
                                          ]))))),
                    ]))));
  }

  Widget blockedRow(Map<String, dynamic> user) {
    final name = '${user['name'] ?? 'Student'}';
    final classLevel = '${user['classLevel'] ?? user['class_level'] ?? ''}';
    final school =
        '${user['school'] ?? ''}'.replaceFirst(RegExp(r', Saki.*$'), '');
    final detail = [classLevel, school].where((s) => s.isNotEmpty).join(' · ');
    final id = '${user['id'] ?? ''}';
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          MsAvatar(name: name, imageUrl: '${user['avatar'] ?? ''}', radius: 22),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 14)),
                if (detail.isNotEmpty)
                  Text(detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: MsColors.muted, fontSize: 12)),
              ])),
          const SizedBox(width: 8),
          OutlinedButton(
              onPressed: unblocking.contains(id) ? null : () => unblock(user),
              style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: MsColors.line),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11))),
              child: Text(unblocking.contains(id) ? 'Unblocking' : 'Unblock',
                  style: const TextStyle(fontWeight: FontWeight.w900))),
        ]));
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(
          leading: IconButton(
              icon: const Icon(ExpoIcons.arrow_back_ios_new, size: 18),
              onPressed: () => Navigator.maybePop(c)),
          title:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Privacy',
                style: TextStyle(
                    fontWeight: FontWeight.w900, fontSize: 22, height: 1.1)),
            Container(width: 36, height: 2.5, color: MsColors.yellow),
          ])),
      body: RefreshIndicator(
          onRefresh: load,
          child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                MsCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          sectionHead(
                              ExpoIcons.shield_outlined, 'Blocked students'),
                          const SizedBox(height: 8),
                          if (blockedError != null)
                            errorRetry(blockedError!, loadBlocked)
                          else if (blocked == null)
                            const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child:
                                    Center(child: CircularProgressIndicator()))
                          else if (blocked!.isEmpty)
                            const Text(
                                'You have not blocked anyone. Block a friend from their '
                                'profile if you need distance.',
                                style: TextStyle(
                                    color: MsColors.muted, height: 1.4))
                          else ...[
                            for (var i = 0; i < blocked!.length; i++) ...[
                              if (i > 0)
                                const Divider(height: 1, color: MsColors.line),
                              blockedRow(blocked![i]),
                            ],
                          ],
                        ])),
                const SizedBox(height: 9),
                MsCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          sectionHead(ExpoIcons.shield_outlined, 'Privacy'),
                          const SizedBox(height: 8),
                          const Text(
                              'Control who can find you and reach you. More privacy '
                              'controls are coming.',
                              style: TextStyle(
                                  color: MsColors.muted, height: 1.4)),
                          const SizedBox(height: 6),
                          if (privacyError != null)
                            errorRetry(privacyError!, loadPrivacy)
                          else if (privacy == null)
                            const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child:
                                    Center(child: CircularProgressIndicator()))
                          else ...[
                            privacyToggle(
                                'discoverable',
                                'Appear in suggested friends',
                                'Students from other schools can discover you in Friends'),
                            const Divider(height: 1, color: MsColors.line),
                            privacyToggle(
                                'friendRequests',
                                'Allow friend requests',
                                'Other students can send you friend requests'),
                            const Divider(height: 1, color: MsColors.line),
                            privacyToggle('profilePublic', 'Public profile',
                                'Anyone can view your profile and timeline'),
                            const Divider(height: 1, color: MsColors.line),
                            privacyToggle('typing', 'Typing indicators',
                                'Show when you are typing in chats'),
                            const Divider(height: 1, color: MsColors.line),
                            const SizedBox(height: 12),
                            const Text('Who can see my friends',
                                style: TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: 16)),
                            const SizedBox(height: 2),
                            const Text(
                                'Choose who can view your friend list on your profile',
                                style: TextStyle(
                                    color: MsColors.muted,
                                    fontSize: 13.5,
                                    height: 1.3)),
                            const SizedBox(height: 10),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              for (final option in const [
                                ('everybody', 'Everybody'),
                                ('friends', 'Friends only'),
                                ('onlyme', 'Only me'),
                              ])
                                Builder(builder: (context) {
                                  final selected =
                                      (privacy!['friendsVisibility'] ??
                                              'everybody') ==
                                          option.$1;
                                  return Semantics(
                                      button: true,
                                      selected: selected,
                                      label: option.$2,
                                      child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          onTap: saving.contains('friendsVisibility')
                                              ? null
                                              : () => setFriendsVisibility(
                                                  option.$1),
                                          child: Container(
                                              key: ValueKey(
                                                  'friends-visibility-${option.$1}'),
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 18, vertical: 10),
                                              decoration: BoxDecoration(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                  gradient: selected
                                                      ? const LinearGradient(
                                                          begin: Alignment(-0.87, -0.5),
                                                          end: Alignment(0.87, 0.5),
                                                          colors: [Color(0xFFA87400), Color(0xFFF6C453), Color(0xFFD4A017)],
                                                          stops: [0, 0.55, 1])
                                                      : null),
                                              child: Text(option.$2, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)))));
                                }),
                            ]),
                          ],
                        ])),
              ])));
}

/// Correction 7: mobile Settings School verification carries
/// the PWA section exactly: own status, request button, and
/// the awaiting list with Verify/Reject for those who can.
class SchoolVerificationScreen extends StatefulWidget {
  const SchoolVerificationScreen({super.key});
  @override
  State<SchoolVerificationScreen> createState() =>
      _SchoolVerificationScreenState();
}

class _SchoolVerificationScreenState extends State<SchoolVerificationScreen> {
  Map<String, dynamic>? data;
  String? error;
  bool requesting = false;
  final Set<String> deciding = {};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final d = await ApiClient.instance.getJson('/api/school-verify/pending');
      if (mounted) {
        setState(() {
          data = d is Map ? Map<String, dynamic>.from(d) : {};
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> retry() async {
    setState(() => error = null);
    await load();
  }

  Future<void> requestVerification() async {
    if (requesting) return;
    setState(() => requesting = true);
    try {
      await ApiClient.instance.postJson('/api/school-verify/request', {});
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        snack(context,
            'Verification requested. A teacher or class rep of your school will confirm you.');
      }
      await load();
    } catch (e) {
      if (mounted) snack(context, '$e');
    } finally {
      requesting = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> decide(Map<String, dynamic> student, bool approve) async {
    final id = '${student['id'] ?? ''}';
    if (id.isEmpty || deciding.contains(id)) return;
    setState(() => deciding.add(id));
    try {
      await ApiClient.instance.postJson(
          '/api/school-verify/$id/${approve ? 'approve' : 'reject'}', {});
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        snack(context, approve ? 'Student verified.' : 'Request rejected.');
      }
      await load();
    } catch (e) {
      if (mounted) snack(context, '$e');
    } finally {
      deciding.remove(id);
      if (mounted) setState(() {});
    }
  }

  Widget goldButton(String label, VoidCallback? onTap, {bool small = false}) =>
      Semantics(
          button: true,
          enabled: onTap != null,
          label: label,
          child: InkWell(
              borderRadius: BorderRadius.circular(small ? 11 : 13),
              onTap: onTap,
              child: Opacity(
                  opacity: onTap == null ? 0.55 : 1,
                  child: Container(
                      padding: EdgeInsets.symmetric(
                          horizontal: small ? 14 : 18,
                          vertical: small ? 8 : 12),
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(small ? 11 : 13),
                          gradient: const LinearGradient(
                              begin: Alignment(-0.87, -0.5),
                              end: Alignment(0.87, 0.5),
                              colors: [
                                Color(0xFFA87400),
                                Color(0xFFF6C453),
                                Color(0xFFD4A017)
                              ],
                              stops: [
                                0,
                                0.55,
                                1
                              ])),
                      child: Text(label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: small ? 13 : 14.5,
                              color: MsColors.black))))));

  Widget pendingRow(Map<String, dynamic> student, bool canVerify) {
    final name = '${student['name'] ?? 'Student'}';
    final school = '${student['school'] ?? ''}';
    final adminAffil = (name == 'Zenas Ayansipe' || name == 'Promote') &&
        (school == 'Baptist Medical Centre Secondary School, Saki' ||
            school == 'MiddleSchools');
    final detail = adminAffil
        ? 'Admin · MiddleSchools'
        : [
            '${student['classLevel'] ?? student['class_level'] ?? ''}',
            school.replaceFirst(RegExp(r', Saki.*$'), '')
          ].where((x) => x.isNotEmpty).join(' · ');
    final id = '${student['id'] ?? ''}';
    final busy = deciding.contains(id);
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          MsAvatar(
              name: name, imageUrl: '${student['avatar'] ?? ''}', radius: 22),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 14)),
                if (detail.isNotEmpty)
                  Text(detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: MsColors.muted, fontSize: 12)),
              ])),
          if (canVerify) ...[
            const SizedBox(width: 8),
            goldButton('Verify', busy ? null : () => decide(student, true),
                small: true),
            const SizedBox(width: 6),
            OutlinedButton(
                onPressed: busy ? null : () => decide(student, false),
                style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: MsColors.line),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11))),
                child: const Text('Reject',
                    style:
                        TextStyle(fontWeight: FontWeight.w900, fontSize: 13))),
          ],
        ]));
  }

  @override
  Widget build(BuildContext c) {
    final pending = <Map<String, dynamic>>[
      if (data?['pending'] is List)
        for (final u in data!['pending'] as List)
          if (u is Map) Map<String, dynamic>.from(u),
    ];
    final myStatus = '${data?['myStatus'] ?? 'none'}';
    final canVerify = data?['canVerify'] == true;
    const bodyStyle = TextStyle(height: 1.4, fontSize: 14);
    const boldStyle =
        TextStyle(height: 1.4, fontSize: 14, fontWeight: FontWeight.w900);
    return Scaffold(
        appBar: AppBar(
            leading: IconButton(
                icon: const Icon(ExpoIcons.arrow_back_ios_new, size: 18),
                onPressed: () => Navigator.maybePop(c)),
            title:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('School verification',
                  style: TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 22, height: 1.1)),
              Container(width: 36, height: 2.5, color: MsColors.yellow),
            ])),
        body: RefreshIndicator(
            onRefresh: load,
            child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  MsCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                      color: MsColors.yellow
                                          .withValues(alpha: 0.24),
                                      borderRadius: BorderRadius.circular(10)),
                                  child: const Icon(ExpoIcons.school_outlined,
                                      color: MsColors.black, size: 19)),
                              const SizedBox(width: 10),
                              const Expanded(
                                  child: Text('School verification',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 16))),
                            ]),
                            const SizedBox(height: 10),
                            if (error != null && data == null) ...[
                              Text(error!,
                                  style: const TextStyle(
                                      color: MsColors.red, height: 1.35)),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                  onPressed: retry,
                                  child: const Text('Try again')),
                            ] else if (data == null)
                              const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: Center(
                                      child: CircularProgressIndicator()))
                            else ...[
                              if (myStatus == 'verified')
                                const Text.rich(TextSpan(children: [
                                  TextSpan(
                                      text: 'School verified.',
                                      style: boldStyle),
                                  TextSpan(
                                      text: ' Your school has confirmed you.',
                                      style: bodyStyle),
                                ]))
                              else if (myStatus == 'pending')
                                const Text.rich(TextSpan(children: [
                                  TextSpan(
                                      text: 'Your school verification is ',
                                      style: bodyStyle),
                                  TextSpan(text: 'pending', style: boldStyle),
                                  TextSpan(
                                      text:
                                          ' - a teacher or class rep of your school will confirm you.',
                                      style: bodyStyle),
                                ]))
                              else ...[
                                const Text(
                                    'Confirm you truly belong to your school.',
                                    style: bodyStyle),
                                const SizedBox(height: 10),
                                goldButton('Request school verification',
                                    requesting ? null : requestVerification),
                              ],
                              if (pending.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                const Text('Students awaiting verification',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 15)),
                                const SizedBox(height: 4),
                                for (var i = 0; i < pending.length; i++) ...[
                                  if (i > 0)
                                    const Divider(
                                        height: 1, color: MsColors.line),
                                  pendingRow(pending[i], canVerify),
                                ],
                              ],
                            ],
                          ])),
                ])));
  }
}

class SafetyScreen extends StatelessWidget {
  const SafetyScreen({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(
          title: const Text('Safety Centre',
              style: TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        MsCard(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                      color: MsColors.green.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(12)),
                  child: const Icon(ExpoIcons.shield_outlined,
                      size: 23, color: MsColors.black)),
              const SizedBox(height: 10),
              const Text(
                  'MiddleSchools is for secondary school students. No nudity anywhere. No bullying, harassment, exam malpractice or unsafe content.\n\n'
                  'Use long press on a post, comment or chat to report or block. Reports go to the admins, Zenas and the official MiddleSchools account.\n\n'
                  'Never share your password. Admins will never ask for it. If anything makes you unsafe, tell a teacher or parent and call MiddleSchools customer support on +2348022686075.',
                  style: TextStyle(height: 1.45, fontSize: 13.5)),
            ])),
      ]));
}

class CommunityStandardsScreen extends StatelessWidget {
  const CommunityStandardsScreen({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(
          title: const Text('Community Standards',
              style: TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        MsCard(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                      color: MsColors.yellow.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(12)),
                  child: const Icon(ExpoIcons.groups_outlined,
                      size: 23, color: MsColors.black)),
              const SizedBox(height: 10),
              const Text(
                  'Be kind and respectful. No nudity, sexual content, bullying, hate, violence, gambling, drugs, scams or exam malpractice expo.\n\n'
                  'Posts, stories, comments and messages that break these standards can be removed. Accounts can be banned.\n\n'
                  'Advertisements appear inside the Sponsored card in the feed, never as a popup. School-safe advertising only.',
                  style: TextStyle(height: 1.45, fontSize: 13.5)),
            ])),
      ]));
}
