import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/post/post_card.dart';

void main() {
  test('comment reactions match PWA six', () {
    expect(commentReactions.map((r) => r.id).join(','),
        'like,love,haha,wow,sad,angry');
    expect(commentReactionMeta('wow')?.label, 'Wow');
    expect(commentReactionMeta('nope'), isNull);
  });

  testWidgets('long-press picker shows all and returns tapped reaction',
      (tester) async {
    String? picked;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => InkWell(
        key: const ValueKey('comment-like-test'),
        onTap: () {},
        onLongPress: () async {
          picked = await showCommentReactionPicker(context, current: 'love');
        },
        child: const Text('Like'),
      ),
    ))));
    await tester.longPress(find.byKey(const ValueKey('comment-like-test')));
    await tester.pumpAndSettle();
    for (final label in ['Like', 'Love', 'Haha', 'Wow', 'Sad', 'Angry']) {
      expect(find.text(label), findsWidgets);
    }
    await tester.tap(find.byKey(const ValueKey('comment-reaction-wow')));
    await tester.pumpAndSettle();
    expect(picked, 'wow');
  });
}
