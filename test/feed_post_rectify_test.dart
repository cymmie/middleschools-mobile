import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/create_post/create_post_screen.dart';
import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/features/post/post_card.dart';

void main() {
  group('video autoplay visibility', () {
    const viewport = Rect.fromLTWH(0, 100, 400, 600);
    test('fully visible is 1, half off the bottom is 0.5', () {
      expect(visibleFractionOf(
          const Rect.fromLTWH(0, 100, 400, 300), viewport), 1);
      expect(visibleFractionOf(
          const Rect.fromLTWH(0, 550, 400, 300), viewport), 0.5);
      expect(visibleFractionOf(
          const Rect.fromLTWH(0, 900, 400, 300), viewport), 0);
    });
    test('autoplays only at 60 percent or more', () {
      expect(shouldAutoplayVideo(0.59), isFalse);
      expect(shouldAutoplayVideo(0.6), isTrue);
      expect(shouldAutoplayVideo(1), isTrue);
      // 60 percent of a 300 tall video inside the viewport.
      final f = visibleFractionOf(
          const Rect.fromLTWH(0, 520, 400, 300), viewport);
      expect(f, closeTo(0.6, 0.001));
      expect(shouldAutoplayVideo(f), isTrue);
    });
  });

  group('feed epoch rotation adoption', () {
    test('silent sync merges only within the same epoch', () {
      expect(shouldAdoptFeedOrder(silent: true, hasPosts: true,
          visibleEpoch: 10, incomingEpoch: 10), isFalse);
      // Epoch rolled over: the new per-user sequence must land.
      expect(shouldAdoptFeedOrder(silent: true, hasPosts: true,
          visibleEpoch: 10, incomingEpoch: 11), isTrue);
      // Explicit load / pull-to-refresh always adopts.
      expect(shouldAdoptFeedOrder(silent: false, hasPosts: true,
          visibleEpoch: 10, incomingEpoch: 10), isTrue);
      // School/Class send no epoch: keep merging, never reshuffle.
      expect(shouldAdoptFeedOrder(silent: true, hasPosts: true,
          visibleEpoch: null, incomingEpoch: null), isFalse);
      expect(shouldAdoptFeedOrder(silent: true, hasPosts: false,
          visibleEpoch: null, incomingEpoch: 11), isTrue);
    });
    test('tall portrait video autoplays by viewport share', () {
      const viewport = Rect.fromLTWH(0, 100, 400, 600);
      // 400x1200 video over a 600 tall viewport: at most half of
      // itself can ever be visible, under the 60 percent rule,
      // but it covers the whole screen.
      const tall = Rect.fromLTWH(0, -100, 400, 1200);
      final f = visibleFractionOf(tall, viewport);
      final vf = viewportFractionOf(tall, viewport);
      expect(f, lessThan(0.6));
      expect(vf, greaterThan(0.5));
      expect(shouldAutoplayVideo(f, vf), isTrue);
      // A sliver at the edge still does not autoplay.
      const sliver = Rect.fromLTWH(0, 640, 400, 900);
      expect(shouldAutoplayVideo(visibleFractionOf(sliver, viewport),
          viewportFractionOf(sliver, viewport)), isFalse);
    });
  });

  group('server feed order and silent merge', () {
    Map<String, dynamic> p(String id, [int likes = 0]) =>
        {'id': id, 'likes': likes};
    List<String> ids(List<dynamic> l) =>
        [for (final e in l) '${(e as Map)['id']}'];

    test('visible order never reshuffles on silent sync', () {
      final visible = [p('a'), p('b'), p('c')];
      // Server re-ranked completely and refreshed counts.
      final incoming = [p('c', 9), p('b', 8), p('a', 7)];
      final merged = mergeFeedOrder(visible, incoming);
      expect(ids(merged), ['a', 'b', 'c']);
      expect((merged.first as Map)['likes'], 7);
    });
    test('new post inserts at its server-relative place', () {
      final visible = [p('a'), p('c')];
      final incoming = [p('a'), p('b'), p('c')];
      expect(ids(mergeFeedOrder(visible, incoming)), ['a', 'b', 'c']);
      // New top-ranked post lands first without moving the rest.
      expect(ids(mergeFeedOrder(visible, [p('z'), p('a'), p('c')])),
          ['z', 'a', 'c']);
      // New last post appends.
      expect(ids(mergeFeedOrder(visible, [p('a'), p('c'), p('z')])),
          ['a', 'c', 'z']);
    });
    test('deleted posts drop out, others keep order', () {
      expect(ids(mergeFeedOrder([p('a'), p('b'), p('c')], [p('c'), p('a')])),
          ['a', 'c']);
    });
  });

  group('promote and advertisement slots', () {
    test('promote and advertisement in separate slots', () {
      // One card slot every 4 posts, alternating, never the
      // same slot and never back to back.
      expect([for (var i = 0; i < 14; i++) if (promoteSlotAfter(i)) i],
          [1, 5, 9, 13]);
      expect([for (var i = 0; i < 14; i++) if (sponsoredSlotAfter(i)) i],
          [3, 7, 11]);
      expect([for (var i = 0; i < 10; i++) if (feedSlotAfter(i)) i],
          [1, 5, 9]);
    });
    test('sequence is preserved and never repeats in one page', () {
      // Correction 4: slot 2 used to wrap back to p1, repeating
      // the same promoted card in the same feed page.
      final promoted = [
        {'promo_id': 'p1'},
        {'promo_id': 'p2'},
      ];
      expect(promotedForSlot(promoted, 0)!['promo_id'], 'p1');
      expect(promotedForSlot(promoted, 1)!['promo_id'], 'p2');
      expect(promotedForSlot(promoted, 2), isNull);
      expect(promotedForSlot(const [], 0), isNull);
    });
  });

  group('exact composer types', () {
    test('school types and prefixes', () {
      expect(schoolComposerTypes.map((t) => t.$2).toList(),
          ['Announcement', 'News updates', 'Event', 'Activity']);
      expect(schoolComposerTypes.map((t) => t.$3).toList(), [
        'Announcement: ',
        'School news: ',
        'Upcoming event: ',
        'School activity: ',
      ]);
    });
    test('class types and prefixes', () {
      expect(classComposerTypes.map((t) => t.$2).toList(),
          ['Announcement', 'Assignment', 'Lesson update', 'Study material']);
      expect(classComposerTypes.map((t) => t.$3).toList(), [
        'Class announcement: ',
        'Assignment: ',
        'Lesson update: ',
        'Study material: ',
      ]);
    });
    test('switching type replaces prefix, never stacks', () {
      expect(applyPostTypePrefix('Announcement: hello', 'School news: '),
          'School news: hello');
      expect(applyPostTypePrefix('hello', 'Assignment: '),
          'Assignment: hello');
    });
  });

  group('timetable', () {
    test('Mon-Fri only, day rows in server order', () {
      expect(timetableDays,
          ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday']);
      final tt = [
        {'day': 'Monday', 'period': '1', 'subject': 'Maths'},
        {'day': 'Tuesday', 'period': '1', 'subject': 'English'},
        {'day': 'Monday', 'period': '2', 'subject': 'Biology'},
      ];
      expect(timetableForDay(tt, 'Monday').map((e) => e['subject']).toList(),
          ['Maths', 'Biology']);
      expect(timetableForDay(tt, 'Friday'), isEmpty);
    });
  });

  group('post options menu', () {
    test('own post exact list', () {
      expect(postMenuLabels(own: true, pinned: false, saved: false),
          ['Promote', 'Edit', 'Share', 'Save', 'Pin', 'Delete']);
      expect(postMenuLabels(own: true, pinned: true, saved: true),
          ['Promote', 'Edit', 'Share', 'Saved', 'Unpin', 'Delete']);
    });
    test('another student post', () {
      expect(postMenuLabels(own: false, pinned: false, saved: false),
          ['Share', 'Save', 'Report']);
    });
  });

  group('forward preview payload', () {
    test('exact worker format kind post', () {
      final payload = postSharePayload({
        'id': 'post1',
        'text': 'Hello class',
        'image': '/media/x.jpg',
        'type': 'Assignment',
        'author': {'id': 'u1', 'name': 'Ada', 'avatar': '/media/a.jpg'},
      });
      expect(payload, {
        'kind': 'post',
        'postId': 'post1',
        'title': 'Hello class',
        'author': {'id': 'u1', 'name': 'Ada', 'avatar': '/media/a.jpg'},
        'authorName': 'Ada',
        'media': '/media/x.jpg',
        'thumb': '/media/x.jpg',
        'forwarded': 1,
      });
    });
    test('video has no thumb, title capped at 200, keys become media paths', () {
      final payload = postSharePayload({
        'id': 'p', 'text': 'x' * 400, 'image_key': 'up/v.mp4',
        'avatar_key': 'up/a.jpg', 'uid': 'u2', 'name': 'Bola',
      });
      expect((payload['title'] as String).length, 200);
      expect(payload['media'], '/media/up/v.mp4');
      expect(payload['thumb'], isNull);
      expect((payload['author'] as Map)['avatar'], '/media/up/a.jpg');
    });
  });
}
