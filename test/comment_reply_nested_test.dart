// Nested comment replies (held batch): threading, reply bar
// with Cancel, parentId on text and sticker replies, and
// reply-to-a-reply attaching to the top comment. No network:
// ApiClient runs on a fake shared client.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/host/api_client.dart';

Map<String, dynamic> comment(String id, String? parentId, int at,
        String name, String text,
        {int likes = 0}) =>
    {
      'id': id,
      'parentId': parentId,
      'createdAt': at,
      'text': text,
      'likes': likes,
      'author': {'id': 'u-$id', 'name': name, 'avatar': ''},
    };

void main() {
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  List<Map<String, dynamic>> fixture() => [
        comment('c2', null, nowMs - 1000, 'Top Two', 'second top'),
        comment('r2', 'r1', nowMs - 3000, 'Peer Test', 'reply to reply'),
        comment('c1', null, nowMs - 5000, 'Top One', 'first top'),
        comment('r1', 'c1', nowMs - 4000, 'Peer Test', 'first reply'),
        comment('o1', 'gone', nowMs - 2000, 'Orphan Test', 'orphan'),
      ];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  group('threading helpers', () {
    test('reply-to-a-reply nests under top, orphan stays visible', () {
      final threaded = threadedComments(fixture());
      expect(
          threaded.map((e) => e.comment['id']).join(','),
          'c2,c1,r1,r2,o1');
      expect(threaded.map((e) => e.isReply).join(','),
          'false,false,true,true,false');
      expect(threaded[3].rootId, 'c1');
    });

    test('reply parent is always the top comment', () {
      final comments = fixture();
      final byId = {for (final c in comments) c['id'] as String: c};
      expect(commentReplyParentId(comments, byId['c1']!), 'c1');
      expect(commentReplyParentId(comments, byId['r1']!), 'c1');
      expect(commentReplyParentId(comments, byId['r2']!), 'c1');
      expect(commentParentIdOf({'parent_id': 'c1'}), 'c1');
      expect(commentParentIdOf({'parentId': null}), isNull);
    });

    test('sort orders tops only, replies stay in thread', () {
      final comments = [
        comment('quiet-new', null, nowMs - 1000, 'A', 'new'),
        comment('busy-old', null, nowMs - 9000, 'B', 'old'),
        comment('busy-reply', 'busy-old', nowMs - 500, 'C', 'reply'),
      ];
      // Most relevant: the old top with a reply outranks the
      // quiet new top, and the reply never becomes a top.
      expect(
          sortComments(comments, 'Most relevant')
              .map((e) => (e as Map)['id'])
              .join(','),
          'busy-old,quiet-new,busy-reply');
      expect(
          sortComments(comments, 'Most recent')
              .map((e) => (e as Map)['id'])
              .join(','),
          'quiet-new,busy-old,busy-reply');
      expect(
          sortComments(comments, 'Oldest')
              .map((e) => (e as Map)['id'])
              .join(','),
          'busy-old,quiet-new,busy-reply');
    });
  });

  testWidgets(
      'reply bar, cancel, text and sticker replies send parentId',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final posts = <Map<String, dynamic>>[];
    ApiClient.instance.user = {'name': 'Me Test', 'premium': true};
    ApiClient.instance.debugSetClient(MockClient((req) async {
      if (req.method == 'POST') {
        posts.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response(jsonEncode({'id': 'new1'}), 201,
            headers: {'content-type': 'application/json'});
      }
      return http.Response(
          jsonEncode({'comments': fixture()}), 200,
          headers: {'content-type': 'application/json'});
    }));

    await tester.pumpWidget(
        const MaterialApp(home: CommentsScreen(postId: 'p1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Replies render indented under their top comment.
    final topX = tester.getTopLeft(find.text('first top')).dx;
    final replyX = tester.getTopLeft(find.text('first reply')).dx;
    expect(replyX, greaterThan(topX + 20));
    expect(find.text('orphan'), findsOneWidget);

    // Reply shows the bar; Cancel clears it without sending.
    await tester.tap(find.byKey(const ValueKey('comment-reply-c1')));
    await tester.pump();
    expect(find.text('Replying to Top One'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('comment-reply-cancel')));
    await tester.pump();
    expect(find.textContaining('Replying to'), findsNothing);
    expect(posts, isEmpty);

    // Replying to a reply names that student but sends the
    // top comment as parentId, with no @name stuffed in text.
    await tester.tap(find.byKey(const ValueKey('comment-reply-r1')));
    await tester.pump();
    expect(find.text('Replying to Peer Test'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Well said');
    await tester.tap(find.byTooltip('Send comment'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(posts.length, 1);
    expect(posts.single['text'], 'Well said');
    expect(posts.single['parentId'], 'c1');
    expect(find.textContaining('Replying to'), findsNothing);

    // Sticker reply carries the same parentId.
    await tester.tap(find.byKey(const ValueKey('comment-reply-r2')));
    await tester.pump();
    expect(find.text('Replying to Peer Test'), findsOneWidget);
    await tester.tap(find.byTooltip('Emoji and premium stickers'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('comment-sticker-books')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(posts.length, 2);
    expect(posts.last['text'], 'MS_STICKER:books');
    expect(posts.last['parentId'], 'c1');
    expect(find.textContaining('Replying to'), findsNothing);
  });
}
