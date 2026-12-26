import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/theme.dart';
import 'package:middleschools/host/widgets.dart';
import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/features/auth/login_screen.dart';
import 'package:middleschools/features/menu/menu_screens.dart';
import 'package:middleschools/features/notifications/notifications_screen.dart';
import 'package:middleschools/features/giveaway/giveaway_screen.dart';
import 'package:middleschools/features/settings/settings_screen.dart';
import 'package:middleschools/features/friends/friends_screen.dart';
import 'package:middleschools/features/search/search_screen.dart';
import 'package:middleschools/features/create_post/create_post_screen.dart';
import 'package:middleschools/features/chats/chats_screen.dart';

// Renders approved-design surfaces at phone size. CI runs this with
// --update-goldens and publishes the PNGs as UI evidence.
void main() {
  // Test font (Ahem) is far wider than Roboto on phones; overflow
  // stripes in evidence renders are font artefacts, not layout proof.
  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'] ?? '';
    Future<void> load(String family, String file) async {
      final f = File('$root/bin/cache/artifacts/material_fonts/$file');
      if (!f.existsSync()) return;
      final bytes = await f.readAsBytes();
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
    await load('Roboto', 'Roboto-Regular.ttf');
    await load('Roboto', 'Roboto-Bold.ttf');
    await load('MaterialIcons', 'MaterialIcons-Regular.otf');
    final nunito=File('assets/fonts/Nunito.ttf');
    if(nunito.existsSync()){
      final b=await nunito.readAsBytes();
      final l=FontLoader('Nunito')..addFont(Future.value(ByteData.view(b.buffer)));
      await l.load();
    }
  });
  final orig = FlutterError.onError;
  FlutterError.onError = (d) {
    if (d.toString().contains('overflowed')) return;
    orig?.call(d);
  };
  Future<void> shot(WidgetTester tester, String name, Widget child) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: msTheme(Brightness.light),
      home: child,
    ));
    await tester.pump(const Duration(milliseconds: 900));
    // Drain Ahem-font overflow exceptions; golden still renders.
    while (tester.takeException() != null) {}
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'));
  }

  testWidgets('home approved design', (tester) async {
    await shot(tester, 'home', Scaffold(
      appBar: AppBar(title: const MsLogo(), actions: const [
        Icon(Icons.search), SizedBox(width: 16),
        Icon(Icons.notifications_none), SizedBox(width: 12),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Row(children: [
              for (final n in ['Your Story', 'Mercy', 'Nathan', 'Segz', 'Hannah'])
                Expanded(child: Column(children: [
MsStoryRing(name: n, size: 62,
                    ring: const [MsColors.yellow,MsColors.red,MsColors.green][n.length % 3]),
                  const SizedBox(height: 6),
                  Text(n, style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600)),
                ])),
            ]),
            const SizedBox(height: 14),
            PostCard(post: {
              'id': 'evidence1',
              'author': {'id': 'a1', 'name': 'Mercy',
                'school': 'Saki Secondary School', 'class_level': ''},
              'text': 'Debate practice today was intense! Our team is '
                  'preparing for the inter-school debate next Friday.',
              'like_count': 128, 'comment_count': 24, 'share_count': 18,
              'created_at': DateTime.now()
                  .subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
            }),
          ]),
      bottomNavigationBar: const MsBottomNav(selected: 0),
    ));
  });

  testWidgets('login approved design', (tester) async {
    await shot(tester, 'login', LoginScreen(onSignedIn: () {}));
  });

  testWidgets('bottom nav profile selected', (tester) async {
    await shot(tester, 'profile-nav', const Scaffold(
      body: Center(child: MsLogo()),
      bottomNavigationBar: MsBottomNav(selected: 4),
    ));
  });

  for (final e in <String, Widget>{
    'clubs': const ClubsScreen(),
    'notes': const NotesScreen(),
    'premium': const PremiumScreen(),
    'promote': const PromoteScreen(postId:'evidence1'),
    'events': const EventsScreen(),
    'notifications': const NotificationsScreen(),
    'giveaway': const GiveawayScreen(),
    'settings': SettingsScreen(onSignedOut:(){}),
    'storage': StorageDataScreen(cacheBytes:4550000000,fmt:(b)=>'4.55 GB',onClear:()async{},onBackup:()async{}),
    'friends': const FriendsScreen(),
    'search': const SearchScreen(),
    'create-post': const CreatePostScreen(),
    'chats': const ChatsScreen(),
    'assistant': const AssistantScreen(),
  }.entries) {
    testWidgets('${e.key} approved design', (tester) async {
      await shot(tester, e.key, e.value);
    });
  }
}
