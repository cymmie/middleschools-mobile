// Correction 6 (build151 batch): every MiddleSchools Premium
// post carries the PWA gold button in the counts row instead of
// the comments count. Basic student: active "Get Verified"
// opening the Premium screen. Premium/admin/official viewer:
// disabled "Verified". Ordinary posts keep their comment count.
// No network: ApiClient runs on a fake shared client.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:middleschools/features/menu/menu_screens.dart';
import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/expo_icons.dart';

Map<String, dynamic> post(String id, String authorName) => {
      'id': id,
      'type': 'Announcement',
      'text': 'Why be basic when you can be PREMIUM?',
      'createdAt': DateTime.now().millisecondsSinceEpoch - 3600000,
      'likes': 6,
      'comments': 4,
      'shares': 0,
      'author': {
        'id': 'author-$id',
        'name': authorName,
        'school': 'MiddleSchools',
        'class_level': 'Admin',
        'avatar': '',
      },
    };

void install(Map<String, dynamic> user) {
  ApiClient.instance.user = user;
  ApiClient.instance.debugSetClient(MockClient((req) async =>
      http.Response(jsonEncode({'user': ApiClient.instance.user, 'ok': true}),
          200,
          headers: {'content-type': 'application/json'})));
}

Future<void> pumpCards(WidgetTester tester, List<Widget> children) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: ListView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
              children: children))));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

InkWell button(WidgetTester tester) => tester.widget<InkWell>(
    find.byKey(const ValueKey('premium-post-verified-button')));

void main() {
  group('premium official post detection', () {
    test('only MiddleSchools Premium author matches', () {
      expect(msIsPremiumOfficialPost(post('a', 'MiddleSchools Premium')),
          isTrue);
      expect(msIsPremiumOfficialPost(post('b', 'MiddleSchools')), isFalse);
      expect(msIsPremiumOfficialPost(post('c', 'Promote')), isFalse);
      expect(msIsPremiumOfficialPost(post('d', 'Nathan')), isFalse);
      expect(
          msIsPremiumOfficialPost({'name': 'MiddleSchools Premium'}), isTrue);
    });
    test('label follows viewer premium state', () {
      expect(msPremiumPostButtonLabel(false), 'Get Verified');
      expect(msPremiumPostButtonLabel(true), 'Verified');
    });
  });

  testWidgets('basic student: active Get Verified on Premium post '
      'in Home, School and Class, no comment count there; '
      'ordinary post keeps comment count', (tester) async {
    install({'id': 'basic-1', 'name': 'Basic Student'});
    await pumpCards(tester, [
      PostCard(post: post('prem-home', 'MiddleSchools Premium')),
      const SizedBox(height: 12),
      PostCard(
          post: post('prem-school', 'MiddleSchools Premium'),
          scope: 'school'),
      const SizedBox(height: 12),
      PostCard(
          post: post('prem-class', 'MiddleSchools Premium'),
          scope: 'class'),
      const SizedBox(height: 12),
      PostCard(post: post('ordinary', 'Nathan')),
    ]);
    expect(tester.takeException(), isNull);
    expect(find.text('Get Verified'), findsNWidgets(3));
    expect(find.text('Verified'), findsNothing);
    expect(find.byIcon(ExpoIcons.shield_outlined), findsNWidgets(3));
    // Only the ordinary post shows a comment count/action.
    expect(find.byIcon(ExpoIcons.mode_comment_outlined), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    for (final element in find
        .byKey(const ValueKey('premium-post-verified-button'))
        .evaluate()) {
      expect((element.widget as InkWell).onTap, isNotNull);
    }
  });

  testWidgets('basic tap opens the Premium screen', (tester) async {
    install({'id': 'basic-1', 'name': 'Basic Student'});
    await pumpCards(tester, [
      PostCard(post: post('prem-tap', 'MiddleSchools Premium')),
    ]);
    await tester.tap(find.text('Get Verified'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PremiumScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paid Premium viewer: disabled Verified, no Get Verified',
      (tester) async {
    install({
      'id': 'paid-1',
      'name': 'Nathan',
      'verified_until':
          DateTime.now().add(const Duration(days: 12)).millisecondsSinceEpoch,
    });
    await pumpCards(tester, [
      PostCard(post: post('prem-paid', 'MiddleSchools Premium')),
      const SizedBox(height: 12),
      PostCard(
          post: post('prem-paid-school', 'MiddleSchools Premium'),
          scope: 'school'),
    ]);
    expect(tester.takeException(), isNull);
    expect(find.text('Verified'), findsNWidgets(2));
    expect(find.text('Get Verified'), findsNothing);
    for (final element in find
        .byKey(const ValueKey('premium-post-verified-button'))
        .evaluate()) {
      expect((element.widget as InkWell).onTap, isNull);
    }
    // Tapping the disabled button goes nowhere.
    await tester.tap(find.text('Verified').first);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(PremiumScreen), findsNothing);
  });

  testWidgets('admin viewer: disabled Verified like the PWA',
      (tester) async {
    install({'id': 'zenas-1', 'name': 'Zenas Ayansipe', 'isAdmin': true});
    await pumpCards(tester, [
      PostCard(post: post('prem-admin', 'MiddleSchools Premium')),
    ]);
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('Get Verified'), findsNothing);
    expect(button(tester).onTap, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expired Premium is basic again: active Get Verified',
      (tester) async {
    install({
      'id': 'expired-1',
      'name': 'Expired Student',
      'verified_until': DateTime.now()
          .subtract(const Duration(days: 1))
          .millisecondsSinceEpoch,
    });
    await pumpCards(tester, [
      PostCard(post: post('prem-expired', 'MiddleSchools Premium')),
    ]);
    expect(find.text('Get Verified'), findsOneWidget);
    expect(button(tester).onTap, isNotNull);
    expect(tester.takeException(), isNull);
  });
}
