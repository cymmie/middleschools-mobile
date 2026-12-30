// Correction 5: animated comment stickers are Premium only
// on mobile too. A free/basic student tapping a comment
// sticker gets the Premium screen and nothing is posted;
// Premium, admin and official accounts pass the same
// isPremium gate sendSticker checks. The worker refuses a
// free sticker comment as well (see the PWA/worker test).
// No network: ApiClient runs on a fake shared client.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/menu/menu_screens.dart';
import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/host/api_client.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  test('premium gate: free and expired out, premium/admin/'
      'official in', () {
    final now = DateTime.now();
    expect(msIsPremiumUser({'name': 'Free Test'}), isFalse);
    expect(
        msIsPremiumUser({
          'name': 'Expired Test',
          'verifiedUntil':
              now.subtract(const Duration(days: 1))
                  .millisecondsSinceEpoch,
        }),
        isFalse);
    expect(msIsPremiumUser({'name': 'Prem Test', 'premium': true}),
        isTrue);
    expect(
        msIsPremiumUser({
          'name': 'Prem Test',
          'verifiedUntil':
              now.add(const Duration(days: 20))
                  .millisecondsSinceEpoch,
        }),
        isTrue);
    expect(
        msIsPremiumUser({'name': 'Zenas Ayansipe', 'isAdmin': true}),
        isTrue);
    expect(msIsPremiumUser({'name': 'MiddleSchools'}), isTrue);
    expect(msIsPremiumUser({'name': 'Ogunyinka Mercy'}), isTrue);
  });

  test('sendSticker itself is gated, not only the sheet', () {
    final src =
        File('lib/features/post/post_card.dart').readAsStringSync();
    final send = src.substring(src.indexOf('Future<void> sendSticker'));
    expect(send, contains('if(!ApiClient.instance.isPremium)'));
    expect(send.indexOf('isPremium'),
        lessThan(send.indexOf('postJson')));
  });

  testWidgets('free student tapping a comment sticker gets '
      'Premium, posts nothing', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final posts = <Map<String, dynamic>>[];
    final freeUser = {'id': 'free-test', 'name': 'Free Test'};
    ApiClient.instance.user = freeUser;
    ApiClient.instance.debugSetClient(MockClient((req) async {
      if (req.method == 'POST') {
        posts.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response(jsonEncode({'id': 'new1'}), 201,
            headers: {'content-type': 'application/json'});
      }
      if (req.url.path == '/api/me') {
        return http.Response(jsonEncode({'user': freeUser}), 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response(jsonEncode({'comments': []}), 200,
          headers: {'content-type': 'application/json'});
    }));

    await tester.pumpWidget(
        const MaterialApp(home: CommentsScreen(postId: 'p1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byTooltip('Emoji and premium stickers'));
    await tester.pumpAndSettle();
    expect(find.text('Premium stickers'), findsOneWidget);
    expect(
        find.text('Get Premium for stickers - ₦1,000 / 30 days'),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('comment-sticker-books')));
    await tester.pumpAndSettle();
    expect(find.byType(PremiumScreen), findsOneWidget);
    expect(posts, isEmpty);
  });
}
