// Correction 3: comment Reply Send double-tap must not
// duplicate. One shared lock for text comment, text reply
// and sticker comment/reply (same endpoint): a second tap,
// a keyboard submit, or a sticker while a send is in flight
// posts nothing extra. Failure keeps the draft and unlocks
// for another try; success clears the draft and unlocks.
// No network: ApiClient runs on a fake shared client whose
// POST can be held open with a Completer.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/host/api_client.dart';

class Harness {
  final posts = <Map<String, dynamic>>[];
  Completer<http.Response>? postGate;

  void install() {
    ApiClient.instance.user = {'name': 'Me Test', 'premium': true};
    ApiClient.instance.debugSetClient(MockClient((req) async {
      if (req.method == 'POST') {
        posts.add(jsonDecode(req.body) as Map<String, dynamic>);
        final gate = postGate;
        if (gate != null) return gate.future;
        return _ok();
      }
      return http.Response(
          jsonEncode({
            'comments': [
              {
                'id': 'c1',
                'parentId': null,
                'createdAt': DateTime.now().millisecondsSinceEpoch,
                'text': 'first top',
                'likes': 0,
                'author': {'id': 'u-c1', 'name': 'Top One', 'avatar': ''},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'});
    }));
  }

  http.Response _ok() => http.Response(
      jsonEncode({'id': 'new${posts.length}'}), 201,
      headers: {'content-type': 'application/json'});

  void holdNextPost() => postGate = Completer<http.Response>();

  void releasePost({bool fail = false}) {
    final gate = postGate;
    postGate = null;
    gate?.complete(fail
        ? http.Response(jsonEncode({'error': 'No connection'}),
            500,
            headers: {'content-type': 'application/json'})
        : _ok());
  }
}

Future<void> pumpScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
      const MaterialApp(home: CommentsScreen(postId: 'p1')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> settleSend(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));
}

String draft(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

bool sendEnabled(WidgetTester tester) =>
    tester
        .widget<IconButton>(find.byKey(const ValueKey('comment-send')))
        .onPressed !=
    null;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  testWidgets('reply double-tap and keyboard submit post once, '
      'then unlock after success', (tester) async {
    final h = Harness()..install();
    await pumpScreen(tester);

    await tester.tap(find.byKey(const ValueKey('comment-reply-c1')));
    await tester.pump();
    expect(find.text('Replying to Top One'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Well said');

    h.holdNextPost();
    await tester.tap(find.byKey(const ValueKey('comment-send')));
    await tester.pump();
    expect(h.posts.length, 1);
    expect(h.posts.single['text'], 'Well said');
    expect(h.posts.single['parentId'], 'c1');
    // Locked while in flight: button disabled, draft not yet
    // cleared, reply target still shown.
    expect(sendEnabled(tester), isFalse);
    expect(draft(tester), 'Well said');
    expect(find.text('Replying to Top One'), findsOneWidget);

    // Double-tap Send and submit from the keyboard: neither
    // may post a second copy.
    await tester.tap(find.byKey(const ValueKey('comment-send')),
        warnIfMissed: false);
    await tester.tap(find.byType(TextField));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(h.posts.length, 1);

    h.releasePost();
    await settleSend(tester);
    expect(h.posts.length, 1);
    expect(draft(tester), '');
    expect(find.textContaining('Replying to'), findsNothing);
    expect(sendEnabled(tester), isTrue);

    // Unlocked: a new comment sends normally.
    await tester.enterText(find.byType(TextField), 'Another one');
    await tester.tap(find.byKey(const ValueKey('comment-send')));
    await settleSend(tester);
    expect(h.posts.length, 2);
    expect(h.posts.last['text'], 'Another one');
    expect(h.posts.last['parentId'], isNull);
    expect(draft(tester), '');
  });

  testWidgets('failed comment keeps draft, unlocks, retry sends once',
      (tester) async {
    final h = Harness()..install();
    await pumpScreen(tester);

    await tester.enterText(find.byType(TextField), 'Keep my words');
    h.holdNextPost();
    await tester.tap(find.byKey(const ValueKey('comment-send')));
    await tester.pump();
    await tester.tap(find.byType(TextField));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(h.posts.length, 1);
    expect(sendEnabled(tester), isFalse);

    h.releasePost(fail: true);
    await settleSend(tester);
    // Draft preserved exactly, Send usable again.
    expect(draft(tester), 'Keep my words');
    expect(sendEnabled(tester), isTrue);
    expect(h.posts.length, 1);

    // Let the error snack leave before tapping again (stepped
    // pumps: its dismiss timer starts after the entrance
    // animation, so one long pump would not expire it).
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    await tester.tap(find.byKey(const ValueKey('comment-send')));
    await settleSend(tester);
    expect(h.posts.length, 2);
    expect(h.posts.last['text'], 'Keep my words');
    expect(draft(tester), '');
    expect(sendEnabled(tester), isTrue);
  });

  testWidgets('sticker comment shares the lock: second sticker and '
      'text send blocked in flight, draft preserved', (tester) async {
    final h = Harness()..install();
    await pumpScreen(tester);

    await tester.enterText(find.byType(TextField), 'keep me');
    h.holdNextPost();
    await tester.tap(find.byTooltip('Emoji and premium stickers'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('comment-sticker-books')));
    await tester.pumpAndSettle();
    expect(h.posts.length, 1);
    expect(h.posts.single['text'], 'MS_STICKER:books');
    expect(sendEnabled(tester), isFalse);
    expect(draft(tester), 'keep me');

    // A second sticker while the first is still sending.
    await tester.tap(find.byTooltip('Emoji and premium stickers'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('comment-sticker-books')));
    await tester.pumpAndSettle();
    expect(h.posts.length, 1);

    // Text Send (tap and keyboard) while the sticker sends.
    await tester.tap(find.byKey(const ValueKey('comment-send')),
        warnIfMissed: false);
    await tester.tap(find.byType(TextField));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(h.posts.length, 1);
    expect(draft(tester), 'keep me');

    h.releasePost();
    await settleSend(tester);
    expect(h.posts.length, 1);
    expect(draft(tester), 'keep me');
    expect(sendEnabled(tester), isTrue);

    // Unlocked: the preserved draft now sends as its own comment.
    await tester.tap(find.byKey(const ValueKey('comment-send')));
    await settleSend(tester);
    expect(h.posts.length, 2);
    expect(h.posts.last['text'], 'keep me');
    expect(draft(tester), '');
  });
}
