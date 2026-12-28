import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/feed/feed_screen.dart';

void main() {
  test('delta merge: new front after pinned, update, deleted', () {
    final visible = [
      {'id': 'pin', 'pinned': true},
      {'id': 'a', 'likes': 1, 'author': {'avatar': 'x'}},
      {'id': 'gone'},
    ];
    final merged = mergeDeltaFeed(visible, {
      'posts': [{'id': 'new'}],
      'updates': [{'id': 'a', 'likes': 5, 'comments': 2, 'text': 't'}],
      'deletedIds': ['gone'],
    });
    expect(merged.map((e) => (e as Map)['id']).join(','), 'pin,new,a');
    expect((merged[2] as Map)['likes'], 5);
  });
}
