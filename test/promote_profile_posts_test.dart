// Promote profile Posts fix (v0.3.43): the official Promote
// profile said "No posts yet" because Promote carries other
// accounts' promotions instead of authoring posts, so
// /api/users/:id/posts answered empty and nothing fell back.
// Posts now shows the active promotions Promote carries -
// Mercy creator and MiddleSchools Premium first - as the
// feed PromotedCard with real counts and the Premium Get
// Verified button, each once. Both backend shapes work:
// promoted entries in /api/users/:id/posts (promo-shaped or
// post-shaped) and the /api/promoted active list fallback.
// No network: fake ApiClient client.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/features/profile/profile_screen.dart'
    show UserProfileScreen;
import 'package:middleschools/host/api_client.dart';

const mercyText =
    'Meet the Creator. @ogunyinka.mercy - Mercy Ogunyinka, '
    'one of the creators of MiddleSchools.';
const premiumText =
    'Announcement: Why be basic when you can be PREMIUM? '
    'Tap Get Verified and shine different!';
const studentText =
    'Debate practice today was intense for our whole team.';

Map<String, dynamic> mercyPromo() => {
      'promo_id': 'mercy-repromote-1',
      'kind': 'internal',
      'purpose': 'visibility',
      'post_id': 'mercy-orig',
      'author_id': 'official-1',
      'name': 'MiddleSchools',
      'avatar': '',
      'school': 'MiddleSchools',
      'class_level': 'Admin',
      'text': mercyText,
      'image': '',
      'promote_account_id': 'promote-1',
      'official_promotion': true,
      'starts_at': 2000,
      'likes': 9,
      'comments': 2,
      'shares': 1,
      'myReaction': null,
    };

Map<String, dynamic> premiumPromo() => {
      'promo_id': 'seed-promote-premium',
      'kind': 'internal',
      'purpose': 'visibility',
      'post_id': 'premium-post',
      'author_id': 'premium-1',
      'name': 'MiddleSchools Premium',
      'avatar': '',
      'school': 'MiddleSchools',
      'class_level': 'Admin',
      'text': premiumText,
      'image': '',
      'promote_account_id': 'promote-1',
      'official_promotion': true,
      'premium_promotion': true,
      'starts_at': 1000,
      'likes': 6,
      'comments': 0,
      'shares': 3,
      'myReaction': null,
    };

Map<String, dynamic> studentPromo() => {
      'promo_id': 'student-promo-1',
      'kind': 'internal',
      'purpose': 'visibility',
      'post_id': 'student-post',
      'author_id': 'student-1',
      'name': 'Nathan Adeyemi',
      'avatar': '',
      'school': 'Saki Secondary School',
      'class_level': 'SS2',
      'text': studentText,
      'image': '',
      'promote_account_id': 'promote-1',
      'starts_at': 3000,
      'likes': 4,
      'comments': 1,
      'shares': 0,
      'myReaction': null,
    };

class Harness {
  Object userPostsBody = {'posts': <dynamic>[]};
  List<dynamic> promotedBody = [];
  final paths = <String>[];

  void install({bool premiumViewer = false}) {
    ApiClient.instance.user = {
      'id': 'me-1',
      'name': 'Me Test',
      if (premiumViewer) 'premium': true,
    };
    ApiClient.instance.debugSetClient(MockClient((req) async {
      final path = req.url.path;
      paths.add(path);
      http.Response json(Object body) => http.Response(
          jsonEncode(body), 200,
          headers: {'content-type': 'application/json'});
      if (path == '/api/promote/event') return json({'ok': true});
      if (path == '/api/promoted') {
        return json({'promoted': promotedBody});
      }
      if (path == '/api/users/promote-1/posts') {
        return json(userPostsBody);
      }
      if (path == '/api/users/promote-1') {
        return json({
          'user': {
            'id': 'promote-1',
            'name': 'Promote',
            'avatar': '',
            'cover': '',
            'bio': 'Promote your post inside MiddleSchools.',
            'school': '',
            'class_level': '',
            'friendStatus': 'none',
          },
          'posts': <dynamic>[],
        });
      }
      if (path == '/api/search') {
        return json({
          'students': [
            {'id': 'promote-1', 'name': 'Promote', 'avatar': ''}
          ]
        });
      }
      return json({});
    }));
  }
}

Future<void> pumpPromoteProfile(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(
      home: UserProfileScreen(
          userId: 'promote-1', name: 'Promote')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pump(const Duration(milliseconds: 150));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  group('merge helpers', () {
    test('empty profile posts + /api/promoted: newest first, '
        'duplicates and expired out', () {
      final out = msPromoteProfilePromotions(
        profileEntries: const [],
        promotedFallback: [
          studentPromo(),
          mercyPromo(),
          mercyPromo(),
          premiumPromo(),
          {...studentPromo(), 'promo_id': 'old-1',
            'post_id': 'old-post', 'status': 'expired',
            'text': 'An expired promotion that must not show.'},
          {...studentPromo(), 'promo_id': 'other-carrier',
            'post_id': 'other-post',
            'promote_account_id': 'someone-else',
            'text': 'Carried by another account, not Promote.'},
        ],
        promoteAccountId: 'promote-1',
      );
      expect(out.map((e) => e['promo_id']).toList(), [
        'student-promo-1',
        'mercy-repromote-1',
        'seed-promote-premium',
      ]);
      expect(out[1]['likes'], 9);
      expect(out[2]['premium_promotion'], isTrue);
    });

    test('post-shaped promoted entries normalize with counts; '
        'fallback duplicate merges, never repeats', () {
      final out = msPromoteProfilePromotions(
        profileEntries: [
          {
            'id': 'mercy-orig',
            'text': mercyText,
            'image': '',
            'promoted': true,
            'likes': 11,
            'comments': 2,
            'shares': 1,
            'myReaction': null,
            'author': {
              'id': 'official-1',
              'name': 'MiddleSchools',
              'avatar': '',
              'school': 'MiddleSchools',
              'class_level': 'Admin',
            },
          },
          {
            'id': 'premium-post',
            'text': premiumText,
            'image': '',
            'promotion': {
              'promo_id': 'seed-promote-premium',
              'kind': 'internal',
            },
            'likes': 6,
            'comments': 0,
            'shares': 3,
            'author': {
              'id': 'premium-1',
              'name': 'MiddleSchools Premium',
              'avatar': '',
              'school': 'MiddleSchools',
              'class_level': 'Admin',
            },
          },
          // Promote copy post of the Mercy original.
          {
            'id': 'mercy-copy',
            'text': 'Promoted: $mercyText',
            'image': '',
            'author': {'id': 'promote-1', 'name': 'Promote'},
          },
        ],
        promotedFallback: [mercyPromo(), premiumPromo()],
        promoteAccountId: 'promote-1',
      );
      expect(out.length, 2);
      expect(out[0]['post_id'], 'mercy-orig');
      expect(out[0]['name'], 'MiddleSchools');
      // Profile entry counts win over the fallback duplicate.
      expect(out[0]['likes'], 11);
      expect(out[0]['promo_id'], 'mercy-repromote-1');
      expect(out[1]['premium_promotion'], isTrue);
      expect(out[1]['official_promotion'], isTrue);
    });

    test('ordinary posts: copy and promoted original drop, '
        'Promote own plain post stays', () {
      final promotions = msPromoteProfilePromotions(
          promotedFallback: [mercyPromo()],
          promoteAccountId: 'promote-1');
      final posts = msPromoteProfilePosts([
        {
          'id': 'mercy-orig',
          'text': mercyText,
          'image': '',
          'author': {'id': 'official-1', 'name': 'MiddleSchools'},
        },
        {
          'id': 'mercy-copy',
          'text': 'Promoted: $mercyText',
          'image': '',
          'author': {'id': 'promote-1', 'name': 'Promote'},
        },
        {
          'id': 'promote-own',
          'text': 'Promote reaches more students inside '
              'MiddleSchools every day.',
          'image': '',
          'author': {'id': 'promote-1', 'name': 'Promote'},
        },
      ], promotions);
      expect(posts.map((e) => (e as Map)['id']).toList(),
          ['promote-own']);
    });

    test('external promotion and inactive windows', () {
      final out = msPromoteProfilePromotions(
        promotedFallback: [
          {
            'promo_id': 'ext-1',
            'kind': 'external',
            'purpose': 'visit',
            'business': 'Saki Books',
            'promo_text': 'WAEC past questions for SSS students.',
            'creative': '',
            'promote_account_id': 'promote-1',
            'link_url': 'https://example.com/books',
          },
          {...mercyPromo(), 'promo_id': 'gone-1',
            'post_id': 'gone-post',
            'expires_at': '2020-01-01T00:00:00Z',
            'text': 'Long expired house promotion text here.'},
        ],
        promoteAccountId: 'promote-1',
      );
      expect(out.map((e) => e['promo_id']).toList(), ['ext-1']);
      expect(out.single['kind'], 'external');
    });
  });

  testWidgets('Promote profile: empty user posts falls back to '
      '/api/promoted, Mercy + Premium cards, no No posts yet',
      (tester) async {
    final h = Harness()
      ..userPostsBody = {'posts': <dynamic>[]}
      ..promotedBody = [
        mercyPromo(),
        premiumPromo(),
        studentPromo(),
        mercyPromo(),
      ];
    h.install();
    await pumpPromoteProfile(tester);
    expect(find.text('No posts yet.'), findsNothing);
    expect(find.byType(PromotedCard), findsNWidgets(3));
    expect(find.text(mercyText), findsOneWidget);
    expect(find.text(premiumText), findsOneWidget);
    expect(find.text(studentText), findsOneWidget);
    // Correct counts; Premium card swaps comments for the
    // gold Get Verified button, Like/Share only.
    expect(find.text('9 likes'), findsOneWidget);
    expect(find.text('2 comments'), findsOneWidget);
    expect(find.text('6 likes'), findsOneWidget);
    expect(find.text('3 shares'), findsOneWidget);
    expect(find.text('0 comments'), findsNothing);
    expect(find.text('Get Verified'), findsOneWidget);
    expect(
        find.byKey(
            const ValueKey('promote-premium-verified-button')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('promote-comment')),
        findsNWidgets(2));
    expect(h.paths, contains('/api/users/promote-1/posts'));
    expect(h.paths, contains('/api/promoted'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Promote profile: promoted entries in user posts '
      'win, fallback duplicates do not repeat',
      (tester) async {
    final h = Harness()
      ..userPostsBody = {
        'posts': [
          {
            'id': 'mercy-orig',
            'text': mercyText,
            'image': '',
            'promoted': true,
            'official_promotion': true,
            'likes': 11,
            'comments': 2,
            'shares': 1,
            'author': {
              'id': 'official-1',
              'name': 'MiddleSchools',
              'avatar': '',
              'school': 'MiddleSchools',
              'class_level': 'Admin',
            },
          },
        ],
        'promoted': [premiumPromo()],
      }
      ..promotedBody = [mercyPromo(), premiumPromo()];
    h.install();
    await pumpPromoteProfile(tester);
    expect(find.text('No posts yet.'), findsNothing);
    expect(find.byType(PromotedCard), findsNWidgets(2));
    expect(find.text(mercyText), findsOneWidget);
    expect(find.text(premiumText), findsOneWidget);
    expect(find.text('11 likes'), findsOneWidget);
    expect(find.text('Get Verified'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Promote profile: Premium viewer sees disabled '
      'Verified, never Get Verified', (tester) async {
    final h = Harness()
      ..promotedBody = [mercyPromo(), premiumPromo()];
    h.install(premiumViewer: true);
    await pumpPromoteProfile(tester);
    expect(find.byType(PromotedCard), findsNWidgets(2));
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('Get Verified'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Promote profile header tap does not push another '
      'Promote profile', (tester) async {
    final h = Harness()..promotedBody = [mercyPromo()];
    h.install();
    await pumpPromoteProfile(tester);
    await tester.tap(
        find.byKey(const ValueKey('promote-profile-header')).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(UserProfileScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('version v0.3.49+52 and workflow includes this test', () {
    String read(String p) => File(p).readAsStringSync();
    expect(read('pubspec.yaml'), contains('version: 0.3.49+52'));
    expect(read('lib/host/app.dart'), contains('v0.3.49'));
    final workflow = read('.github/workflows/build.yml');
    expect(workflow, contains('test/promote_profile_posts_test.dart'));
    expect(workflow, contains('v0.3.49'));
    expect(workflow, contains('--no-tree-shake-icons'));
    expect(read('lib/features/profile/profile_screen.dart'),
        isNot(contains('\u2014')));
    expect(read('lib/features/feed/feed_screen.dart'),
        isNot(contains('\u2014')));
  });
}
