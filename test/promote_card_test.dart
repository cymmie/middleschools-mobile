// Promote sponsored card fix (v0.3.42): ONE Promote card with
// a tappable Promote header, real likes/comments/shares
// counts, Like showing Liked state plus count and toggling
// the original post reaction from the server response, a
// working action for every purpose (visibility, like, click,
// visit, message, add_friend) internal and external, and the
// Advertisement Sponsored card in a separate slot, never
// adjacent to the Promote card. Ads stay ON and the Smart
// Link opens only from Learn More. No network: ApiClient
// runs on a fake shared client and url_launcher is mocked.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/chats/chats_screen.dart'
    show DmScreen;
import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/features/profile/profile_screen.dart'
    show UserProfileScreen;
import 'package:middleschools/host/api_client.dart';

int _promoSeq = 0;
String nextPromoId() => 'promo-test-${++_promoSeq}';

class Harness {
  final requests = <({String method, String path, Map body})>[];
  final launches = <String>[];
  String? clipboard;
  Map<String, dynamic> reactResponse = {'likes': 20, 'myReaction': 'love'};
  int reactStatus = 200;
  Completer<http.Response>? reactGate;
  List<dynamic> feedPosts = [];
  List<dynamic> feedPromoted = [];

  List<({String method, String path, Map body})> to(String part) =>
      requests.where((r) => r.path.contains(part)).toList();
  List<String> events(String kind) => requests
      .where((r) =>
          r.path == '/api/promote/event' && r.body['event'] == kind)
      .map((r) => '${r.body['promo_id']}')
      .toList();

  http.Response json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body), status,
      headers: {'content-type': 'application/json'});

  void install() {
    ApiClient.instance.user = {'id': 'me-1', 'name': 'Me Test'};
    ApiClient.instance.debugSetClient(MockClient((req) async {
      final path = req.url.path;
      Map body = {};
      if (req.body.isNotEmpty) {
        try {
          body = jsonDecode(req.body) as Map;
        } catch (_) {}
      }
      requests.add((method: req.method, path: path, body: body));
      if (path == '/api/promote/event') return json({'ok': true});
      if (path.endsWith('/react')) {
        final gate = reactGate;
        if (gate != null) return gate.future;
        return json(
            reactStatus == 200
                ? reactResponse
                : {'error': 'No connection'},
            reactStatus);
      }
      if (path == '/api/friends/request') return json({'ok': true});
      if (path == '/api/ad/like') {
        return json({
          'smartLink':
              'https://full-measure.org/4/4162804160d7424f0df76e48c546cc29'
        });
      }
      if (path == '/api/promoted') {
        return json({'promoted': feedPromoted});
      }
      if (path == '/api/communities') {
        return json({
          'school': {'name': 'Saki Secondary School', 'memberCount': 640},
          'class': {'name': 'SS2 Science', 'memberCount': 42},
        });
      }
      if (path == '/api/posts') return json({'posts': feedPosts});
      if (path.endsWith('/comments')) return json({'comments': []});
      if (path.endsWith('/posts') && path.startsWith('/api/users/')) {
        return json({'posts': []});
      }
      if (path.startsWith('/api/users/')) {
        final id = path.split('/').last;
        return json({
          'user': {
            'id': id,
            'name': id.startsWith('promote') ? 'Promote' : 'Nathan Adeyemi',
            'avatar': '',
            'school': 'Saki Secondary School',
            'class_level': 'SS2',
            'friendStatus': 'none',
          },
          'posts': [],
        });
      }
      if (path == '/api/search') {
        return json({
          'students': [
            {'id': 'promote-9', 'name': 'Promote', 'avatar': ''}
          ]
        });
      }
      if (path.startsWith('/api/messages/')) {
        return json({'messages': [], 'online': true, 'typing': false});
      }
      if (path == '/api/friends') return json({'friends': []});
      return json({});
    }));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'),
            (call) async {
      if (call.method == 'canLaunch') return true;
      if (call.method == 'launch') {
        launches.add('${(call.arguments as Map)['url']}');
        return true;
      }
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = '${(call.arguments as Map)['text']}';
      }
      return null;
    });
  }
}

Map<String, dynamic> internalPromo({
  String purpose = 'visibility',
  bool withCounts = true,
  bool withPromoteId = true,
  String? myReaction,
  String? link,
}) =>
    {
      'promo_id': nextPromoId(),
      'kind': 'internal',
      'purpose': purpose,
      'post_id': 'orig-1',
      'author_id': 'author-1',
      'name': 'Nathan Adeyemi',
      'avatar': '',
      'school': 'Saki Secondary School',
      'class_level': 'SS2',
      'text': 'Debate practice today was intense for our whole team.',
      'image': '',
      if (withPromoteId) 'promote_account_id': 'promote-1',
      if (withCounts) ...{
        'likes': 12,
        'comments': 3,
        'shares': 2,
        'myReaction': myReaction,
      },
      if (link != null) 'link_url': link,
    };

Map<String, dynamic> externalPromo({
  String purpose = 'visibility',
  String? link,
  String? whatsapp,
  int? likes,
}) =>
    {
      'promo_id': nextPromoId(),
      'kind': 'external',
      'purpose': purpose,
      'business': 'Saki Books',
      'promo_text': 'WAEC past questions for SSS students.',
      'creative': '',
      'promote_account_id': 'promote-1',
      if (link != null) 'link_url': link,
      if (whatsapp != null) 'whatsapp': whatsapp,
      if (likes != null) 'likes': likes,
    };

Future<void> pumpCard(WidgetTester tester, Widget card) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: ListView(
              padding: const EdgeInsets.all(12), children: [card]))));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump(const Duration(milliseconds: 100));
}

/// Route pop transition can outlast [settle] on slower CI runners;
/// wait it out fully before asserting the screen is gone.
Future<void> settleBack(WidgetTester tester) async {
  await settle(tester);
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> expireSnack(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'), null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('slot plan: separate positions, ads stay on', () {
    test('promote after 2nd, sponsored after 4th, alternating', () {
      final plan = msFeedCardSlots(postCount: 14, promoCount: 3);
      expect(plan.map((s) => (s.afterIndex, s.kind)).toList(), [
        (1, 'promote'),
        (3, 'sponsored'),
        (5, 'promote'),
        (7, 'sponsored'),
        (9, 'promote'),
        (11, 'sponsored'),
        (13, 'sponsored'),
      ]);
      expect(plan.where((s) => s.kind == 'promote').map((s) => s.promoIndex),
          [0, 1, 2]);
    });
    test('never adjacent and never two cards in one slot', () {
      for (final posts in [2, 3, 6, 10, 14, 30]) {
        for (final promos in [0, 1, 5]) {
          final plan = msFeedCardSlots(postCount: posts, promoCount: promos);
          final indexes = plan.map((s) => s.afterIndex).toSet();
          expect(indexes.length, plan.length,
              reason: 'one card per slot, posts=$posts promos=$promos');
          for (var i = 1; i < plan.length; i++) {
            expect(plan[i].afterIndex - plan[i - 1].afterIndex,
                greaterThanOrEqualTo(2),
                reason: 'real posts between cards, never adjacent');
          }
        }
      }
    });
    test('short feed gets exactly one card, never both stacked', () {
      expect(msFeedCardSlots(postCount: 0, promoCount: 1).single.kind,
          'promote');
      expect(msFeedCardSlots(postCount: 1, promoCount: 1).single.kind,
          'promote');
      expect(msFeedCardSlots(postCount: 1, promoCount: 0).single.kind,
          'sponsored');
      expect(msFeedCardSlots(postCount: 0, promoCount: 0).length, 1);
    });
    test('ads stay on when promotions run out', () {
      final plan = msFeedCardSlots(postCount: 14, promoCount: 1);
      expect(plan.map((s) => s.kind).toList(), [
        'promote', 'sponsored', 'sponsored', 'sponsored',
        'sponsored', 'sponsored', 'sponsored',
      ]);
      final none = msFeedCardSlots(postCount: 14, promoCount: 0);
      expect(none.every((s) => s.kind == 'sponsored'), isTrue);
      expect(none.length, 7);
    });
  });

  group('payload parsing fallbacks', () {
    test('promote account id variants', () {
      expect(msPromoteAccountId({'promote_account_id': 'p1'}), 'p1');
      expect(msPromoteAccountId({'promoteAccountId': 'p2'}), 'p2');
      expect(
          msPromoteAccountId({
            'promote_account': {'id': 'p3'}
          }),
          'p3');
      expect(msPromoteAccountId({}), '');
      expect(msPromoteAccountId({'promote_account_id': null}), '');
    });
    test('counts parse numbers and strings, absent stays null', () {
      expect(msPromoCount({'likes': 7}, const ['likes']), 7);
      expect(msPromoCount({'likes': '8'}, const ['likes']), 8);
      expect(msPromoCount({}, const ['likes']), isNull);
      expect(msPromoCount({'likes': null}, const ['likes']), isNull);
    });
  });

  testWidgets(
      'internal visibility: counts row, Like count, header, '
      'server count wins on toggle on and off', (tester) async {
    final h = Harness()..install();
    final promo = internalPromo();
    await pumpCard(tester, PromotedCard(promo: promo, scope: 'school'));

    expect(find.text('Promote'), findsOneWidget);
    expect(find.text('Admin - Sponsored'), findsOneWidget);
    expect(find.byKey(const ValueKey('promote-profile-header')),
        findsOneWidget);
    expect(find.text('12 likes'), findsOneWidget);
    expect(find.text('3 comments'), findsOneWidget);
    expect(find.text('2 shares'), findsOneWidget);
    expect(find.text('Like 12'), findsOneWidget);
    expect(find.text('Comment 3'), findsOneWidget);
    expect(find.text('Share 2'), findsOneWidget);
    expect(h.events('view'), [promo['promo_id']]);

    // Server answers 20, not the optimistic 13: server wins.
    await tester.tap(find.byKey(const ValueKey('promote-like')));
    await settle(tester);
    expect(find.text('Liked 20'), findsOneWidget);
    expect(find.text('20 likes'), findsOneWidget);
    final react = h.to('/api/posts/orig-1/react');
    expect(react.length, 1);
    expect(react.single.body['reaction'], 'love');
    expect(h.events('like'), [promo['promo_id']]);

    h.reactResponse = {'likes': 19, 'myReaction': null};
    await tester.tap(find.byKey(const ValueKey('promote-like')));
    await settle(tester);
    expect(find.text('Like 19'), findsOneWidget);
    expect(find.text('19 likes'), findsOneWidget);
    expect(h.to('/api/posts/orig-1/react').length, 2);
    // Unlike does not fire another like event.
    expect(h.events('like').length, 1);
  });

  testWidgets('already liked original shows Liked state at once',
      (tester) async {
    Harness().install();
    await pumpCard(
        tester,
        PromotedCard(
            promo: internalPromo(purpose: 'like', myReaction: 'love'),
            scope: 'class'));
    expect(find.text('Liked 12'), findsOneWidget);
    expect(find.text('12 likes'), findsOneWidget);
  });

  testWidgets('older payload without counts or promote id still works',
      (tester) async {
    final h = Harness()..install();
    h.reactResponse = {'likes': 1, 'myReaction': 'love'};
    await pumpCard(
        tester,
        PromotedCard(
            promo: internalPromo(withCounts: false, withPromoteId: false)));
    expect(find.text('0 likes'), findsOneWidget);
    expect(find.text('Like 0'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('promote-like')));
    await settle(tester);
    expect(find.text('Liked 1'), findsOneWidget);
  });

  testWidgets('like failure reverts count and state', (tester) async {
    final h = Harness()..install();
    h.reactStatus = 500;
    await pumpCard(tester, PromotedCard(promo: internalPromo()));
    await tester.tap(find.byKey(const ValueKey('promote-like')));
    await settle(tester);
    expect(find.text('Like 12'), findsOneWidget);
    expect(find.text('12 likes'), findsOneWidget);
    await expireSnack(tester);
  });

  testWidgets('like double tap sends one reaction request',
      (tester) async {
    final h = Harness()..install();
    h.reactGate = Completer<http.Response>();
    await pumpCard(tester, PromotedCard(promo: internalPromo()));
    await tester.tap(find.byKey(const ValueKey('promote-like')));
    await tester.pump();
    expect(find.text('Liked 13'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('promote-like')),
        warnIfMissed: false);
    await tester.pump();
    expect(h.to('/react').length, 1);
    h.reactGate!.complete(h.json({'likes': 13, 'myReaction': 'love'}));
    h.reactGate = null;
    await settle(tester);
    expect(find.text('Liked 13'), findsOneWidget);
    expect(h.to('/react').length, 1);
  });

  testWidgets('promote header avatar and name open Promote profile by id',
      (tester) async {
    final h = Harness()..install();
    await pumpCard(tester, PromotedCard(promo: internalPromo()));
    await tester.tap(find.byKey(const ValueKey('promote-profile-header')));
    await settle(tester);
    expect(find.byType(UserProfileScreen), findsOneWidget);
    expect(h.to('/api/users/promote-1').isNotEmpty, isTrue);
    await tester.pageBack();
    await settleBack(tester);
    expect(find.byType(UserProfileScreen), findsNothing);
  });

  testWidgets('promote header without id opens Promote profile by name',
      (tester) async {
    final h = Harness()..install();
    await pumpCard(
        tester,
        PromotedCard(
            promo: externalPromo(purpose: 'visibility')
              ..remove('promote_account_id')));
    await tester.tap(find.text('Promote'));
    await settle(tester);
    expect(find.byType(UserProfileScreen), findsOneWidget);
    expect(h.to('/api/search').isNotEmpty, isTrue);
    await tester.pageBack();
    await settle(tester);
  });

  testWidgets('internal comment opens original comments, share sheet opens',
      (tester) async {
    final h = Harness()..install();
    await pumpCard(tester, PromotedCard(promo: internalPromo()));
    await tester.tap(find.byKey(const ValueKey('promote-share')));
    await settle(tester);
    expect(find.text('Copy link'), findsOneWidget);
    expect(find.text('Forward to friend'), findsOneWidget);
    expect(h.events('share').length, 1);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);

    await tester.tap(find.byKey(const ValueKey('promote-comment')));
    await settle(tester);
    expect(find.text('Comments'), findsOneWidget);
    expect(h.to('/api/posts/orig-1/comments').isNotEmpty, isTrue);
    expect(h.events('comment').length, 1);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await settle(tester);
  });

  testWidgets('internal click opens link, visit opens author profile',
      (tester) async {
    final h = Harness()..install();
    await pumpCard(
        tester,
        PromotedCard(
            promo: internalPromo(
                purpose: 'click', link: 'https://example.com/debate')));
    expect(find.text('Click'), findsOneWidget);
    // Base Like row stays beside the purpose button.
    expect(find.text('Like 12'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('promote-purpose')));
    await settle(tester);
    expect(h.launches, ['https://example.com/debate']);
    expect(h.events('click').length, 1);

    await pumpCard(
        tester, PromotedCard(promo: internalPromo(purpose: 'visit')));
    expect(find.text('Visit'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('promote-purpose')));
    await settle(tester);
    expect(find.byType(UserProfileScreen), findsOneWidget);
    expect(h.to('/api/users/author-1').isNotEmpty, isTrue);
    expect(h.events('visit').length, 1);
    await tester.pageBack();
    await settle(tester);
  });

  testWidgets('internal message opens the DM directly', (tester) async {
    final h = Harness()..install();
    await pumpCard(
        tester, PromotedCard(promo: internalPromo(purpose: 'message')));
    expect(find.text('Message'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('promote-purpose')));
    await settle(tester);
    expect(find.byType(DmScreen), findsOneWidget);
    expect(h.events('message').length, 1);
    await tester.pageBack();
    await settleBack(tester);
    expect(find.byType(DmScreen), findsNothing);
  });

  testWidgets('internal add friend sends one request then locks',
      (tester) async {
    final h = Harness()..install();
    await pumpCard(
        tester, PromotedCard(promo: internalPromo(purpose: 'add_friend')));
    expect(find.text('Add friend'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('promote-purpose')));
    await settle(tester);
    expect(find.text('Request sent'), findsOneWidget);
    final sent = h.to('/api/friends/request');
    expect(sent.length, 1);
    expect(sent.single.body['userId'], 'author-1');
    expect(h.events('add_friend').length, 1);
    await tester.tap(find.byKey(const ValueKey('promote-purpose')),
        warnIfMissed: false);
    await settle(tester);
    expect(h.to('/api/friends/request').length, 1);
    await expireSnack(tester);
  });

  testWidgets('external visibility and like: Liked state, share copies',
      (tester) async {
    final h = Harness()..install();
    await pumpCard(
        tester,
        PromotedCard(
            promo: externalPromo(
                purpose: 'visibility', link: 'https://example.com/books')));
    expect(find.text('Saki Books'), findsOneWidget);
    expect(find.text('Like'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Visit'), findsOneWidget);
    // No counts arrived, so no fake counts row.
    expect(find.byKey(const ValueKey('promote-counts')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('promote-like')));
    await settle(tester);
    expect(find.text('Liked'), findsOneWidget);
    expect(h.events('like').length, 1);
    expect(h.to('/react'), isEmpty);
    await tester.tap(find.byKey(const ValueKey('promote-share')));
    await settle(tester);
    expect(h.clipboard, contains('Saki Books'));
    expect(h.clipboard, contains('https://example.com/books'));
    await expireSnack(tester);

    await pumpCard(
        tester,
        PromotedCard(promo: externalPromo(purpose: 'like', likes: 7)));
    expect(find.text('Like 7'), findsOneWidget);
    expect(find.text('7 likes'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('promote-like')));
    await settle(tester);
    expect(find.text('Liked 8'), findsOneWidget);
  });

  testWidgets('external click, visit, message, add friend all act',
      (tester) async {
    final h = Harness()..install();

    await pumpCard(
        tester,
        PromotedCard(
            promo: externalPromo(
                purpose: 'click', link: 'https://example.com/click')));
    await tester.tap(find.byKey(const ValueKey('promote-purpose')));
    await settle(tester);
    expect(h.launches.last, 'https://example.com/click');
    expect(h.events('click').length, 1);

    await pumpCard(
        tester,
        PromotedCard(
            promo: externalPromo(purpose: 'visit', whatsapp: '+234 802 000 0000')));
    expect(find.text('Visit'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('promote-purpose')));
    await settle(tester);
    expect(h.launches.last, 'https://wa.me/2348020000000');
    expect(h.events('visit').length, 1);

    await pumpCard(
        tester,
        PromotedCard(
            promo: externalPromo(
                purpose: 'message', whatsapp: '2348020000000')));
    await tester.tap(find.byKey(const ValueKey('promote-purpose')));
    await settle(tester);
    expect(h.launches.last, 'https://wa.me/2348020000000');
    expect(h.events('message').length, 1);

    await pumpCard(
        tester,
        PromotedCard(
            promo: externalPromo(
                purpose: 'add_friend', link: 'https://example.com/friend')));
    expect(find.text('Add friend'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('promote-purpose')));
    await settle(tester);
    expect(h.launches.last, 'https://example.com/friend');
    expect(h.events('add_friend').length, 1);
  });

  testWidgets('sponsored card: ads on, Smart Link only from Learn More',
      (tester) async {
    final h = Harness()..install();
    await pumpCard(tester, const SponsoredCard());
    expect(find.text('Advertisement'), findsOneWidget);
    expect(find.text('Sponsored'), findsOneWidget);
    expect(find.text('Learn More'), findsOneWidget);
    await tester.tap(find.text('Advertisement'));
    await settle(tester);
    expect(h.launches, isEmpty);
    await tester.tap(find.text('Learn More'));
    await settle(tester);
    expect(h.launches.length, 1);
    expect(h.launches.single, contains('full-measure.org'));
  });

  testWidgets('school feed: promote and sponsored separated by posts',
      (tester) async {
    final h = Harness()..install();
    final now = DateTime.now().millisecondsSinceEpoch;
    h.feedPosts = [
      for (var i = 0; i < 14; i++)
        {
          'id': 'post-$i',
          'text': 'School post number $i about lessons and practice today.',
          'likes': i,
          'comments': 0,
          'shares': 0,
          'myReaction': null,
          'createdAt': now - i * 60000,
          'author': {
            'id': 'student-$i',
            'name': 'Student $i',
            'avatar': '',
            'school': 'Saki Secondary School',
            'class_level': 'SS2',
          },
        }
    ];
    final promo1 = internalPromo(purpose: 'visibility')
      ..['post_id'] = 'orig-elsewhere'
      ..['text'] = 'A promoted debate announcement for every school.';
    final promo2 =
        externalPromo(purpose: 'visit', link: 'https://example.com/visit');
    h.feedPromoted = [promo1, promo2];
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: FeedScreen(scope: 'school', title: 'School'))));
    await tester.pump();
    await settle(tester);
    await settle(tester);

    // Slots in scroll order: Promote after post 2,
    // Advertisement after post 4, Promote after post 6,
    // Advertisement after post 8. Each is found only by
    // scrolling further down past real posts, so no two
    // cards ever sit adjacent in the same slot.
    final scrollable = find.byType(Scrollable).first;
    final slotKeys = [
      'promo-slot-1-${promo1['promo_id']}',
      'sponsored-slot-3',
      'promo-slot-5-${promo2['promo_id']}',
      'sponsored-slot-7',
    ];
    for (final key in slotKeys) {
      final finder = find.byKey(ValueKey(key));
      await tester.scrollUntilVisible(finder, 300,
          scrollable: scrollable);
      await settle(tester);
      expect(finder, findsOneWidget, reason: 'slot $key in school feed');
      if (key.startsWith('promo')) {
        expect(
            find.descendant(
                of: finder, matching: find.byType(PromotedCard)),
            findsNothing);
        expect(finder.evaluate().single.widget, isA<PromotedCard>());
      } else {
        expect(finder.evaluate().single.widget, isA<SponsoredCard>());
      }
    }
  });

  test('source gates and version v0.3.54+57 everywhere', () {
    String read(String path) => File(path).readAsStringSync();
    final feed = read('lib/features/feed/feed_screen.dart');
    expect(feed, contains('promote_account_id'));
    expect(feed, contains('promote-profile-header'));
    expect(feed, contains('msFeedCardSlots'));
    expect(feed, isNot(contains('slotPromos')));
    // Smart Link handler is wired only to Learn More.
    expect('onTap:openSmartLink'.allMatches(feed).length, 1);
    expect(feed, contains('Learn More'));
    expect(read('pubspec.yaml'), contains('version: 0.3.54+57'));
    expect(read('lib/host/app.dart'), contains('v0.3.54'));
    expect(read('lib/features/settings/settings_screen.dart'),
        contains('Version 0.3.54'));
    final workflow = read('.github/workflows/build.yml');
    expect(workflow, contains('v0.3.54'));
    expect(workflow, contains('UI-evidence-v0.3.54.zip'));
    expect(workflow, contains('--no-tree-shake-icons'));
    expect(workflow, contains('test/promote_card_test.dart'));
    for (final path in [
      'lib/features/feed/feed_screen.dart',
      'test/promote_card_test.dart',
      'pubspec.yaml',
      '.github/workflows/build.yml',
    ]) {
      expect(read(path), isNot(contains('\u2014')),
          reason: 'zero em dashes in $path');
    }
  });
}
