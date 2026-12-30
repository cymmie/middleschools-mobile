// Correction 6: mobile post views matching the PWA.
// Owner-only eye + bold count + exact text after shares,
// nothing extra on other students' posts, and one view
// POST per post per app session when the card is at least
// half visible (seed skipped, own post recorded, failures
// silent, displayed count never locally incremented).
// No network: ApiClient runs on a fake shared client.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/expo_icons.dart';

Map<String, dynamic> post(String id, String authorId,
        {Object? views, bool includeViews = true}) =>
    {
      'id': id,
      'type': 'Post',
      'text': 'hello $id',
      'createdAt': DateTime.now().millisecondsSinceEpoch - 3600000,
      'likes': 3,
      'comments': 2,
      'shares': 1,
      if (includeViews) 'views': views,
      'author': {
        'id': authorId,
        'name': authorId == 'me-test' ? 'Me Test' : 'Other Test',
        'school': 'Saki School',
        'class_level': 'SSS 1',
        'avatar': '',
      },
    };

class Harness {
  final posts = <String>[];
  void install() {
    ApiClient.instance.user = {'id': 'me-test', 'name': 'Me Test'};
    ApiClient.instance.debugSetClient(MockClient((req) async {
      if (req.method == 'POST') posts.add(req.url.path);
      return http.Response(jsonEncode({'ok': true}), 200,
          headers: {'content-type': 'application/json'});
    }));
  }
}

Future<void> pumpCards(WidgetTester tester, List<Widget> children,
    {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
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

void main() {
  setUp(() => msSessionViewedPostIds.clear());

  group('views parsing (owner-only payload)', () {
    test('int, zero and numeric string parse', () {
      expect(msPostViews({'views': 12}), 12);
      expect(msPostViews({'views': 0}), 0);
      expect(msPostViews({'views': '7'}), 7);
    });
    test('null, absent and garbage stay null', () {
      expect(msPostViews({'views': null}), isNull);
      expect(msPostViews({}), isNull);
      expect(msPostViews({'views': 'many'}), isNull);
    });
  });

  group('visibility rule', () {
    test('half the card, or half the viewport for tall cards', () {
      expect(msPostViewEligible(0.5), isTrue);
      expect(msPostViewEligible(0.49), isFalse);
      expect(msPostViewEligible(0.2, 0.5), isTrue);
      expect(msPostViewEligible(0.2, 0.49), isFalse);
      expect(msPostViewEligible(0), isFalse);
    });
  });

  group('record once per post per session', () {
    test('first visibility posts, second does not', () async {
      final sent = <String>[];
      Future<dynamic> poster(String path) async => sent.add(path);
      expect(
          msRecordPostViewOnce('p1', viewerId: 'me-test', poster: poster),
          isTrue);
      expect(
          msRecordPostViewOnce('p1', viewerId: 'me-test', poster: poster),
          isFalse);
      expect(sent, ['/api/posts/p1/view']);
    });
    test('seed and empty ids never post', () {
      final sent = <String>[];
      Future<dynamic> poster(String path) async => sent.add(path);
      expect(msRecordPostViewOnce('seed-1',
          viewerId: 'me-test', poster: poster), isFalse);
      expect(msRecordPostViewOnce('',
          viewerId: 'me-test', poster: poster), isFalse);
      expect(sent, isEmpty);
    });
    test('a different signed-in student records afresh', () {
      final sent = <String>[];
      Future<dynamic> poster(String path) async => sent.add(path);
      msRecordPostViewOnce('p1', viewerId: 'me-test', poster: poster);
      expect(
          msRecordPostViewOnce('p1',
              viewerId: 'other-test', poster: poster),
          isTrue);
      expect(sent.length, 2);
    });
    test('failure is silent and never retried', () async {
      var calls = 0;
      Future<dynamic> poster(String path) async {
        calls++;
        throw Exception('offline');
      }

      expect(
          msRecordPostViewOnce('p9', viewerId: 'me-test', poster: poster),
          isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(
          msRecordPostViewOnce('p9', viewerId: 'me-test', poster: poster),
          isFalse);
      expect(calls, 1);
    });
  });

  group('post card display and recording at 390x844', () {
    testWidgets('own post shows eye, bold count, exact text; '
        'other post shows nothing extra; each view posts once',
        (tester) async {
      final h = Harness()..install();
      await pumpCards(tester, [
        PostCard(post: post('p-own', 'me-test', views: 12)),
        const SizedBox(height: 12),
        PostCard(post: post('p-other', 'other-test', views: null)),
      ]);
      expect(tester.takeException(), isNull);
      expect(find.byIcon(ExpoIcons.visibility_outlined), findsOneWidget);
      final viewsText = tester.widget<Text>(
          find.byKey(const ValueKey('post-views')));
      expect(viewsText.textSpan!.toPlainText(),
          '12 views \u00b7 only you can see this');
      // Count span is bold, like the PWA <b>N</b>.
      final firstSpan =
          ((viewsText.textSpan! as TextSpan).children!.first as TextSpan);
      expect(firstSpan.text, '12');
      expect(firstSpan.style!.fontWeight, FontWeight.w800);
      // Both cards were half visible: one POST each, own included.
      expect(h.posts,
          ['/api/posts/p-own/view', '/api/posts/p-other/view']);
      // Displayed count is not locally incremented after recording.
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('post-views')))
              .textSpan!
              .toPlainText(),
          startsWith('12 views'));
      // Rebuild / revisit in the same session: no second POST.
      await pumpCards(tester, [
        PostCard(post: post('p-own', 'me-test', views: 12)),
        const SizedBox(height: 12),
        PostCard(post: post('p-other', 'other-test', views: null)),
      ]);
      expect(h.posts.length, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('own post with zero views still shows the line',
        (tester) async {
      Harness().install();
      await pumpCards(tester, [
        PostCard(post: post('p-zero', 'me-test', views: 0)),
      ]);
      expect(find.byKey(const ValueKey('post-views')), findsOneWidget);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('post-views')))
              .textSpan!
              .toPlainText(),
          '0 views \u00b7 only you can see this');
      expect(tester.takeException(), isNull);
    });

    testWidgets('school scope own post shows views, no overflow',
        (tester) async {
      Harness().install();
      await pumpCards(tester, [
        PostCard(
            post: post('p-school', 'me-test', views: 1234),
            scope: 'school'),
        const SizedBox(height: 12),
        PostCard(
            post: post('p-class', 'other-test', includeViews: false),
            scope: 'class'),
      ]);
      expect(find.byKey(const ValueKey('post-views')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('below-fold post records only once scrolled into view',
        (tester) async {
      final h = Harness()..install();
      await pumpCards(tester, [
        const SizedBox(height: 1200),
        PostCard(post: post('p-deep', 'other-test', views: null)),
        const SizedBox(height: 400),
      ]);
      expect(h.posts, isEmpty);
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(h.posts, ['/api/posts/p-deep/view']);
      // Scroll away and back: still one POST this session.
      await tester.drag(find.byType(ListView), const Offset(0, 900));
      await tester.pump();
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(h.posts, ['/api/posts/p-deep/view']);
      expect(tester.takeException(), isNull);
    });
  });
}
