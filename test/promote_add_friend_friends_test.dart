// v0.3.54 Promote Add friend already-friends: an add_friend
// purpose promoted card showed "Add friend" to a viewer who
// was already friends with the author (Zenas screenshot).
// Correct: friends shows Friends (disabled), requested shows
// Request sent, incoming shows Accept friend request wired to
// /api/friends/respond, none shows Add friend. No network.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/host/api_client.dart';

int _seq = 0;

void main() {
  final requests = <({String path, Map body})>[];

  Map<String, dynamic> promo(String status) => {
        'promo_id': 'promo-friend-${++_seq}',
        'kind': 'internal',
        'purpose': 'add_friend',
        'post_id': 'orig-1',
        'author_id': 'author-1',
        'name': 'Nathan Adeyemi',
        'avatar': '',
        'school': 'Saki Secondary School',
        'class_level': 'SS2',
        'text': 'Big news Middleschool features',
        'image': '',
        'promote_account_id': 'promote-1',
        'likes': 6,
        'comments': 0,
        'shares': 0,
        'friendStatus': status,
      };

  Future<void> pumpCard(WidgetTester tester, Map<String, dynamic> p) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListView(padding: const EdgeInsets.all(12), children: [
      PromotedCard(promo: p),
    ]))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests.clear();
    ApiClient.instance.user = {'id': 'me-1', 'name': 'Me Test'};
    ApiClient.instance.debugSetClient(MockClient((req) async {
      Map body = {};
      if (req.body.isNotEmpty) {
        try {
          body = jsonDecode(req.body) as Map;
        } catch (_) {}
      }
      requests.add((path: req.url.path, body: body));
      return http.Response(jsonEncode({'ok': true}), 200,
          headers: {'content-type': 'application/json'});
    }));
  });
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  testWidgets('already friends shows Friends, never Add friend',
      (tester) async {
    await pumpCard(tester, promo('friends'));
    expect(find.text('Friends'), findsOneWidget);
    expect(find.text('Add friend'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('promote-purpose')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
        requests.where((r) => r.path == '/api/friends/request'), isEmpty);
  });

  testWidgets('requested shows Request sent', (tester) async {
    await pumpCard(tester, promo('requested'));
    expect(find.text('Request sent'), findsOneWidget);
    expect(find.text('Add friend'), findsNothing);
  });

  testWidgets('none shows Add friend and sends request', (tester) async {
    await pumpCard(tester, promo('none'));
    expect(find.text('Add friend'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('promote-purpose')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(
        requests.where((r) =>
            r.path == '/api/friends/request' &&
            r.body['userId'] == 'author-1'),
        hasLength(1));
    expect(find.text('Request sent'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('incoming accept becomes Friends via respond',
      (tester) async {
    await pumpCard(tester, promo('incoming'));
    expect(find.text('Accept friend request'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('promote-purpose')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(
        requests.where((r) =>
            r.path == '/api/friends/respond' &&
            r.body['userId'] == 'author-1' &&
            r.body['accept'] == true),
        hasLength(1));
    expect(find.text('Friends'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  test('normalize keeps friendStatus for Promote profile merge', () {
    final out = msNormalizePromotedEntry(promo('friends'));
    expect(out!['friendStatus'], 'friends');
  });

  test('version markers v0.3.54', () {
    expect(File('pubspec.yaml').readAsStringSync(),
        contains('version: 0.3.54+57'));
    expect(File('lib/host/app.dart').readAsStringSync(),
        contains("Text('v0.3.54'"));
  });
}
