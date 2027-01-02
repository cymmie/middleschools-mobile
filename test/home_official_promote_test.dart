// Build153 / v0.3.42 Home official Promote visibility.
// Zenas could not see the official Promote promotion in Home:
// the Mercy creator promotion and the MiddleSchools Premium
// promotion were suppressed because their pinned originals are
// also in the feed. Official house promotions now stay eligible
// (once, in separated Promote slots); since build159 student
// promotions display the same way. The Premium
// promoted card carries the gold Get Verified button for basic
// students and disabled Verified for Premium viewers, with
// Like / Share only. No network: fake ApiClient client.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/host/api_client.dart';

const mercyText =
    'Meet the Creator. @ogunyinka.mercy - Mercy Ogunyinka, '
    'one of the creators of MiddleSchools.';
const premiumText =
    'Announcement: Why be basic when you can be PREMIUM? '
    'Tap Get Verified and shine different!';

Map<String, dynamic> post(String id, String name, String text) => {
      'id': id,
      'text': text,
      'image': '',
      'pinned': true,
      'likes': 3,
      'comments': 0,
      'shares': 0,
      'myReaction': null,
      'author': {
        'id': 'u-$id',
        'name': name,
        'avatar': '',
        'school': 'MiddleSchools',
        'class_level': 'Admin',
      },
    };

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  final shown = [
    post('mercy-orig', 'MiddleSchools', mercyText),
    post('premium-post', 'MiddleSchools Premium', premiumText),
    post('student-post', 'Nathan Test',
        'Debate practice today was intense for our whole team.'),
  ];

  test('official Mercy + Premium eligible with pinned originals', () {
    final eligible = msEligiblePromoted([
      {
        'promo_id': 'mercy-repromote-1',
        'kind': 'internal',
        'post_id': 'mercy-orig',
        'name': 'MiddleSchools',
        'official_promotion': true,
        'text': mercyText,
      },
      {
        'promo_id': 'seed-promote-premium',
        'kind': 'internal',
        'post_id': 'premium-post',
        'name': 'MiddleSchools Premium',
        'official_promotion': true,
        'premium_promotion': true,
        'text': premiumText,
      },
      {
        'promo_id': 'student-promo',
        'kind': 'internal',
        'post_id': 'student-post',
        'name': 'Nathan Test',
        'official_promotion': false,
        'text': 'Debate practice today was intense for our whole team.',
      },
    ], shown);
    expect(eligible.map((e) => (e as Map)['promo_id']).toList(),
        ['mercy-repromote-1', 'seed-promote-premium', 'student-promo']);
  });

  test('official fallback by author name / seed id, once only', () {
    final eligible = msEligiblePromoted([
      {
        'promo_id': 'mercy-repromote-1',
        'kind': 'internal',
        'post_id': 'mercy-orig',
        'name': 'MiddleSchools',
        'text': mercyText,
      },
      {
        'promo_id': 'mercy-repromote-1',
        'kind': 'internal',
        'post_id': 'mercy-orig',
        'name': 'MiddleSchools',
        'text': mercyText,
      },
      {
        'promo_id': 'seed-promote-premium',
        'kind': 'internal',
        'post_id': 'premium-post',
        'name': 'MiddleSchools Premium',
        'text': premiumText,
      },
    ], shown);
    expect(eligible.length, 2);
    expect(msIsOfficialPromotion({'official_promotion': true}), isTrue);
    expect(
        msIsOfficialPromotion(
            {'promo_id': 'x', 'name': 'Nathan Test'}),
        isFalse);
  });

  Future<void> pumpPremiumCard(WidgetTester tester,
      {required bool premiumViewer}) async {
    ApiClient.instance.user = {
      'id': 'me-1',
      'name': 'Me Test',
      if (premiumViewer) 'premium': true,
    };
    ApiClient.instance.debugSetClient(MockClient((req) async {
      return http.Response(jsonEncode({'ok': true}), 200,
          headers: {'content-type': 'application/json'});
    }));
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListView(padding: const EdgeInsets.all(12), children: [
      PromotedCard(promo: {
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
        'likes': 6,
        'comments': 0,
        'shares': 0,
        'myReaction': null,
      }),
    ]))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('Premium promotion: basic Get Verified, Like/Share only',
      (tester) async {
    await pumpPremiumCard(tester, premiumViewer: false);
    expect(find.text('Promote'), findsOneWidget);
    expect(find.text('Get Verified'), findsOneWidget);
    expect(
        find.byKey(
            const ValueKey('promote-premium-verified-button')),
        findsOneWidget);
    expect(find.text('6 likes'), findsOneWidget);
    expect(find.text('0 shares'), findsOneWidget);
    expect(find.text('0 comments'), findsNothing);
    expect(find.byKey(const ValueKey('promote-like')), findsOneWidget);
    expect(find.byKey(const ValueKey('promote-share')), findsOneWidget);
    expect(find.byKey(const ValueKey('promote-comment')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Premium promotion: Premium viewer disabled Verified',
      (tester) async {
    await pumpPremiumCard(tester, premiumViewer: true);
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('Get Verified'), findsNothing);
    final semantics = tester.getSemantics(find.byKey(
        const ValueKey('promote-premium-verified-button')));
    expect(semantics.label, contains('Verified'));
    expect(tester.takeException(), isNull);
  });

  test('version v0.3.59+62 and workflow includes this test', () {
    String read(String p) => File(p).readAsStringSync();
    expect(read('pubspec.yaml'), contains('version: 0.3.59+62'));
    final workflow = read('.github/workflows/build.yml');
    expect(workflow, contains('test/home_official_promote_test.dart'));
    expect(workflow, contains('--no-tree-shake-icons'));
    expect(read('lib/features/feed/feed_screen.dart'),
        isNot(contains('\u2014')));
  });
}
