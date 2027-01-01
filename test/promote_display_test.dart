// v0.3.54 Promote display: a promotion just made must show.
// Before: house promotions held first slots, organic
// suppression hid student sponsored cards, Promote profile
// sorted official first, and promoted lists never refreshed
// on realtime signals. No network.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/host/realtime.dart';

String read(String path) => File(path).readAsStringSync();

void main() {
  test('own/newest sponsored card eligible with original on page', () {
    final shown = [
      {'id': 'my-post', 'text': 'My announcement for Saki students.'},
      {'id': 'mercy-orig', 'text': 'Meet the Creator.'},
    ];
    final eligible = msEligiblePromoted([
      {
        'promo_id': 'own-promo', 'kind': 'internal',
        'post_id': 'my-post', 'is_mine': true, 'starts_at': 3000,
        'text': 'My announcement for Saki students.',
      },
      {
        'promo_id': 'mercy-repromote-1', 'kind': 'internal',
        'post_id': 'mercy-orig', 'official_promotion': true,
        'starts_at': 2000, 'text': 'Meet the Creator.',
      },
      {
        'promo_id': 'own-promo', 'kind': 'internal',
        'post_id': 'my-post', 'text': 'My announcement for Saki students.',
      },
    ], shown);
    expect(eligible.map((e) => (e as Map)['promo_id']).toList(),
        ['own-promo', 'mercy-repromote-1']);
    expect(promotedForSlot(eligible, 0)!['promo_id'], 'own-promo');
  });

  test('normalize keeps starts_at and is_mine', () {
    final out = msNormalizePromotedEntry({
      'promo_id': 'own-promo', 'kind': 'internal',
      'post_id': 'my-post', 'name': 'Me Test',
      'text': 'My announcement.', 'starts_at': 3000,
      'is_mine': true, 'promote_account_id': 'promote-1',
    });
    expect(out!['starts_at'], 3000);
    expect(out['is_mine'], isTrue);
  });

  test('promotions realtime domain refreshes feed', () {
    expect(kRealtimeDomains, contains('promotions'));
    expect(realtimeDomainRefreshesFeed('promotions'), isTrue);
    expect(realtimeDomainRefreshesFeed('chats'), isFalse);
  });

  test('feed refresh wiring: signal, stale tab, pending at top', () {
    final feed = read('lib/features/feed/feed_screen.dart');
    expect(feed, contains("refreshPromoted:domain=='promotions'"));
    expect(feed, contains('load(silent:true, refreshPromoted:true)'));
    expect(feed, contains('_pendingPromoted'));
    expect(feed, contains('refreshPromoted && offset<=0.5'));
    expect(feed, isNot(contains('stay suppressed')));
  });

  test('version markers v0.3.54', () {
    expect(read('pubspec.yaml'), contains('version: 0.3.54+57'));
    expect(read('lib/host/app.dart'), contains("Text('v0.3.54'"));
    expect(read('lib/features/settings/settings_screen.dart'),
        contains('Version 0.3.54'));
  });
}
