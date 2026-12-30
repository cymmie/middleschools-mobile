// Feature 5: delete own comment/reply within 24 hours on
// mobile. Delete sits beside Like/Reply only on own fresh
// comments (server canDelete, local fallback for old
// payloads), confirm first, one delete in flight, top
// comment takes its replies, count updates in place, a
// 410 hides Delete and shows the server message. Club
// comments use the same helper and endpoint shape.
// No network: ApiClient runs on a fake shared client.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/host/api_client.dart';

const hourMs = 3600 * 1000;

Map<String, dynamic> comment(String id, String authorId,
        {String? parentId,
        int? ageMs,
        bool? canDelete,
        String? text,
        String? sticker}) =>
    {
      'id': id,
      'parentId': parentId,
      'createdAt': DateTime.now().millisecondsSinceEpoch -
          (ageMs ?? hourMs),
      'text': text ?? 'text $id',
      if (sticker != null) 'sticker': sticker,
      if (canDelete != null) 'canDelete': canDelete,
      'likes': 0,
      'author': {
        'id': authorId,
        'name': authorId == 'me-test' ? 'Me Test' : 'Other Test',
        'avatar': ''
      },
    };

class Harness {
  final deletes = <String>[];
  Completer<http.Response>? deleteGate;
  int deleteStatus = 200;
  List<Map<String, dynamic>> comments = [
    comment('c-top', 'me-test', canDelete: true, text: 'my top'),
    comment('r1', 'other-test',
        parentId: 'c-top', canDelete: false, text: 'their reply'),
    comment('r-mine', 'me-test',
        parentId: 'c-other', canDelete: true, text: 'my reply'),
    comment('c-other', 'other-test',
        canDelete: false, text: 'their top'),
    comment('c-old', 'me-test',
        ageMs: 25 * hourMs, canDelete: false, text: 'my old one'),
    comment('c-sticker', 'me-test',
        canDelete: true,
        sticker: 'books',
        text: 'MS_STICKER:books'),
  ];

  void install() {
    ApiClient.instance.user = {
      'id': 'me-test',
      'name': 'Me Test',
      'premium': true
    };
    ApiClient.instance.debugSetClient(MockClient((req) async {
      if (req.method == 'DELETE') {
        deletes.add(req.url.path);
        final gate = deleteGate;
        if (gate != null) return gate.future;
        return _deleteResponse(req.url.path);
      }
      return http.Response(
          jsonEncode({'comments': comments}), 200,
          headers: {'content-type': 'application/json'});
    }));
  }

  http.Response _deleteResponse(String path) {
    if (deleteStatus != 200) {
      return http.Response(
          jsonEncode({
            'error': 'Comments can only be deleted within 24 hours.'
          }),
          deleteStatus,
          headers: {'content-type': 'application/json'});
    }
    final id = path.split('/').last;
    final ids = id == 'c-top' ? ['c-top', 'r1'] : [id];
    comments.removeWhere((c) => ids.contains(c['id']));
    return http.Response(
        jsonEncode({
          'ok': true,
          'deleted': ids.length,
          'deletedIds': ids,
          'commentCount': comments.length,
        }),
        200,
        headers: {'content-type': 'application/json'});
  }

  void holdDelete() => deleteGate = Completer<http.Response>();
  void releaseDelete() {
    final gate = deleteGate;
    deleteGate = null;
    gate?.complete(_deleteResponse(deletes.last));
  }
}

Future<void> pumpScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
      const MaterialApp(home: CommentsScreen(postId: 'p1')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));
}

Finder deleteBtn(String id) =>
    find.byKey(ValueKey('comment-delete-$id'));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  test('commentCanDelete: flag wins, fallback is author + 24h', () {
    final now = DateTime.now().millisecondsSinceEpoch;
    Map<String, dynamic> m(Map<String, dynamic> over) => {
          'author': {'id': 'me-test'},
          'createdAt': now - hourMs,
          ...over,
        };
    expect(commentCanDelete(m({'canDelete': true}), 'me-test'),
        isTrue);
    expect(
        commentCanDelete(
            m({'canDelete': false, 'createdAt': now}), 'me-test'),
        isFalse);
    expect(commentCanDelete(m({}), 'me-test', nowMs: now), isTrue);
    expect(
        commentCanDelete(m({'createdAt': now - 24 * hourMs}),
            'me-test',
            nowMs: now),
        isTrue);
    expect(
        commentCanDelete(m({'createdAt': now - 24 * hourMs - 1}),
            'me-test',
            nowMs: now),
        isFalse);
    expect(commentCanDelete(m({}), 'other-test', nowMs: now),
        isFalse);
    expect(commentCanDelete(m({}), '', nowMs: now), isFalse);
    // Club shape: user_id + created_at.
    expect(
        commentCanDelete(
            {'user_id': 'me-test', 'created_at': now - hourMs},
            'me-test',
            nowMs: now),
        isTrue);
    expect(
        commentCanDelete(
            {'user_id': 'me-test', 'created_at': now - 25 * hourMs},
            'me-test',
            nowMs: now),
        isFalse);
  });

  test('club sheet wires the same delete endpoint, no em dash', () {
    final menu =
        File('lib/features/menu/menu_screens.dart')
            .readAsStringSync();
    final post =
        File('lib/features/post/post_card.dart').readAsStringSync();
    expect(menu, contains("deleteJson('/api/club-comments/\$id')"));
    expect(menu, contains('club-comment-delete-'));
    expect(menu, contains('commentCanDelete('));
    expect(post, contains("deleteJson('/api/comments/\$id')"));
    expect(menu.contains('\u2014'), isFalse);
    expect(post.contains('\u2014'), isFalse);
  });

  testWidgets(
      'Delete only on own fresh comment, reply and sticker',
      (tester) async {
    final h = Harness()..install();
    await pumpScreen(tester);
    expect(deleteBtn('c-top'), findsOneWidget);
    expect(deleteBtn('r-mine'), findsOneWidget);
    expect(deleteBtn('c-sticker'), findsOneWidget);
    expect(deleteBtn('c-other'), findsNothing);
    expect(deleteBtn('r1'), findsNothing);
    expect(deleteBtn('c-old'), findsNothing);
    expect(find.text('6'), findsWidgets);
    expect(h.deletes, isEmpty);
  });

  testWidgets(
      'cancel sends nothing; confirm deletes top with replies '
      'once, count updates', (tester) async {
    final h = Harness()..install();
    await pumpScreen(tester);

    await tester.tap(deleteBtn('c-top'));
    await settle(tester);
    expect(find.text('Delete comment?'), findsOneWidget);
    expect(find.textContaining('and its replies'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(h.deletes, isEmpty);
    expect(find.text('my top'), findsOneWidget);

    h.holdDelete();
    await tester.tap(deleteBtn('c-top'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pump();
    expect(h.deletes, ['/api/comments/c-top']);
    expect(find.text('Deleting...'), findsOneWidget);
    // Double-tap while in flight sends nothing more.
    await tester.tap(deleteBtn('c-top'), warnIfMissed: false);
    await tester.pump();
    expect(h.deletes.length, 1);

    h.releaseDelete();
    await settle(tester);
    expect(h.deletes.length, 1);
    expect(find.text('my top'), findsNothing);
    expect(find.text('their reply'), findsNothing);
    expect(find.text('their top'), findsOneWidget);
    expect(find.text('4'), findsWidgets);
    expect(find.text('Comment deleted.'), findsOneWidget);
  });

  testWidgets('410 hides Delete, keeps comment, shows message',
      (tester) async {
    final h = Harness()..install();
    h.deleteStatus = 410;
    await pumpScreen(tester);
    await tester.tap(deleteBtn('r-mine'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester);
    expect(h.deletes, ['/api/comments/r-mine']);
    expect(find.text('my reply'), findsOneWidget);
    expect(deleteBtn('r-mine'), findsNothing);
    expect(
        find.text('Comments can only be deleted within 24 hours.'),
        findsOneWidget);
  });
}
