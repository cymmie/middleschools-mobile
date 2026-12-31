import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/host/cached_image.dart';

String read(String path) => File(path).readAsStringSync();

void main() {
  group('Home post loop exact Mercy Promote duplicate', () {
    final posts = [
      {'id': 'mercy-poster'},
      {'id': 'kemi-post'},
    ];

    test('internal promotion already organic is suppressed', () {
      final eligible = msEligiblePromoted([
        {
          'promo_id': 'promo-mercy',
          'kind': 'internal',
          'post_id': 'mercy-poster',
        },
      ], posts);
      expect(eligible, isEmpty);
      expect(promotedForSlot(eligible, 0), isNull);
    });

    test('next eligible promotion fills the slot instead', () {
      final eligible = msEligiblePromoted([
        {
          'promo_id': 'promo-mercy',
          'kind': 'internal',
          'post_id': 'mercy-poster',
        },
        {
          'promo_id': 'promo-other',
          'kind': 'internal',
          'post_id': 'other-post',
        },
        {
          'promo_id': 'promo-external',
          'kind': 'external',
          'post_id': 'mercy-poster',
        },
      ], posts);
      expect(
        eligible.map((e) => (e as Map)['promo_id']).toList(),
        ['promo-other', 'promo-external'],
      );
      expect(promotedForSlot(eligible, 0)!['promo_id'], 'promo-other');
    });

    test('duplicate promotion rows collapse by promo id', () {
      final eligible = msEligiblePromoted([
        {'promo_id': 'p1', 'kind': 'external'},
        {'promo_id': 'p1', 'kind': 'external'},
        {'promo_id': 'p2', 'kind': 'external'},
      ], posts);
      expect(eligible.length, 2);
    });
  });

  group('scroll bounce guards', () {
    test('silent order is held anywhere below the exact top', () {
      expect(
        msShouldDeferFeedUpdate(silent: true, scrollOffset: 20),
        isTrue,
      );
      expect(
        msShouldDeferFeedUpdate(silent: true, scrollOffset: 60),
        isTrue,
      );
      expect(
        msShouldDeferFeedUpdate(silent: true, scrollOffset: 800),
        isTrue,
      );
    });

    test('silent order applies only settled at the exact top', () {
      expect(
        msShouldDeferFeedUpdate(silent: true, scrollOffset: 0),
        isFalse,
      );
      expect(
        msShouldDeferFeedUpdate(
          silent: true,
          scrollOffset: 0,
          isScrolling: true,
        ),
        isTrue,
      );
      expect(
        msShouldDeferFeedUpdate(silent: false, scrollOffset: 800),
        isFalse,
      );
    });

    test('source keeps slot keys unique and pending order settled', () {
      final feed = read('lib/features/feed/feed_screen.dart');
      expect(feed, contains("ValueKey('promo-slot-\$i-"));
      expect(feed, contains("ValueKey('sponsored-slot-\$i')"));
      expect(feed, contains('visiblePromoted=msEligiblePromoted'));
      expect(feed, contains('if(!_promotedFrozen || pullRefresh || !hadPostsAtStart)'));
      expect(feed, contains('n is ScrollEndNotification'));
      expect(feed, contains('_scroll.offset<=0.5'));
      expect(feed, isNot(contains('_scroll.offset<=60')));
      expect(
        feed,
        contains('if(pullRefresh && _scroll.hasClients'),
      );
    });

    test('no fixed tall placeholder collapses on scroll-back', () {
      // Regression v0.3.39: every photo reserved 4/5 while
      // loading, then collapsed to its real aspect when the
      // recreated card loaded from disk, looping anywhere.
      final feed = read('lib/features/feed/feed_screen.dart');
      final post = read('lib/features/post/post_card.dart');
      final cached = read('lib/host/cached_image.dart');
      expect(post, isNot(contains('aspectRatio:4/5')));
      expect(feed, isNot(contains('aspectRatio:4/5')));
      expect(post, contains('reserveAspect:true'));
      expect(feed, contains('reserveAspect:true'));
      expect(cached, contains('msKnownImageAspect(_canonical) ?? 4 / 5'));
      expect(cached, contains('msRememberImageAspect('));
      // Video poster frame uses the remembered aspect too.
      expect(post, contains('_knownAspects[widget.url]'));
      expect(post, contains('aspectRatio:_frameAspect'));
    });

    test('remembered aspect registry round-trips per picture', () {
      msRememberImageAspect('https://x/media/a.jpg?v=feed', 16 / 9);
      expect(msKnownImageAspect('https://x/media/a.jpg?v=thumb'),
          closeTo(16 / 9, 0.001));
      msRememberImageAspect('https://x/media/b.jpg', 0.8);
      expect(msKnownImageAspect('https://x/media/b.jpg'), 0.8);
      msRememberImageAspect('https://x/media/c.jpg', 99);
      expect(msKnownImageAspect('https://x/media/c.jpg'), isNull);
    });
  });

  test('version prepared v0.3.43+46 everywhere', () {
    expect(read('pubspec.yaml'), contains('version: 0.3.43+46'));
    expect(read('lib/host/app.dart'), contains('v0.3.43'));
    expect(
      read('lib/features/settings/settings_screen.dart'),
      contains('Version 0.3.43'),
    );
    final workflow = read('.github/workflows/build.yml');
    expect(workflow, contains('v0.3.43'));
    expect(workflow, contains('UI-evidence-v0.3.43.zip'));
    expect(workflow, contains('test/home_post_loop_test.dart'));
    expect(workflow, contains('--no-tree-shake-icons'));
  });
}
