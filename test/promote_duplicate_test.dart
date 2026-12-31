import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/feed/feed_screen.dart';

// Correction 4 Promote duplicate: the Mercy Meet Creator poster
// appeared 3x on Home - Promote sponsored card (inner
// MiddleSchools original), pinned Promote copy "Promoted:
// Meet...", pinned MiddleSchools original. Correct: original
// pinned once, sponsored card promotes the original, no
// separate Promote copy, same promoted/original content never
// repeated anywhere in the same feed page. Display dedupe
// only; no post data is deleted.
void main() {
  const text =
      'Meet the creator: Mercy Ogunyinka, co-creator of MiddleSchools.';
  Map<String, dynamic> post(String id, String name, String body,
          {bool pinned = false, String? image = '/media/mercy-poster.jpg'}) =>
      {
        'id': id,
        'text': body,
        'image': image,
        'pinned': pinned,
        'author': {'id': 'u-$id', 'name': name},
      };
  final original = post('orig', 'MiddleSchools', text, pinned: true);
  final copy = post('copy', 'Promote', 'Promoted: $text', pinned: true);
  final student = post('s1', 'Kemi Ade', 'Debate practice today was intense!',
      image: null);
  List<dynamic> ids(List<dynamic> rows) =>
      rows.map((e) => (e as Map)['id']).toList();

  group('feed dedupe', () {
    test('exact Mercy pair: only pinned original survives', () {
      expect(ids(msDedupePosts([copy, original, student])), ['orig', 's1']);
    });
    test('copy dropped even when original outside the page', () {
      expect(ids(msDedupePosts([copy, student])), ['s1']);
    });
    test('Promote copy without prefix, same long text, dropped', () {
      expect(
          ids(msDedupePosts(
              [post('c2', 'Promote', text, image: '/media/other.jpg'), original])),
          ['orig']);
    });
    test('official exact duplicate keeps pinned MiddleSchools', () {
      expect(
          ids(msDedupePosts(
              [post('prem', 'MiddleSchools Premium', text), original])),
          ['orig']);
    });
    test('legit Promote announcement and student duplicates kept', () {
      final announce = post('pa', 'Promote',
          'Promote your post inside MiddleSchools today.',
          image: null);
      expect(ids(msDedupePosts([announce, student])), ['pa', 's1']);
      final twin = post('s2', 'Kemi Ade', 'Debate practice today was intense!',
          image: null);
      expect(ids(msDedupePosts([student, twin])), ['s1', 's2']);
    });
    test('same id twice collapses, cached copy removed on merge', () {
      expect(ids(msDedupePosts([student, student])), ['s1']);
      expect(ids(mergeFeedOrder([copy, original], [original, student])),
          ['orig', 's1']);
    });
  });

  group('promoted eligibility and slots', () {
    final shown = [original, student];
    test('official Mercy card visible with pinned original', () {
      final eligible = msEligiblePromoted([
        {
          'promo_id': 'p1',
          'kind': 'internal',
          'post_id': 'orig',
          'name': 'MiddleSchools',
          'official_promotion': true,
          'text': text,
          'image': '/media/mercy-poster.jpg',
        },
      ], shown);
      expect(eligible.length, 1);
    });
    test('student sponsored card visible when original on page', () {
      final eligible = msEligiblePromoted([
        {
          'promo_id': 'p-student',
          'kind': 'internal',
          'post_id': 's1',
          'name': 'Kemi Ade',
          'text': 'Debate practice today was intense!',
          'image': null,
        },
      ], shown);
      expect(eligible.length, 1);
    });
    test('copy-content promotion visible once, external kept once', () {
      final eligible = msEligiblePromoted([
        {
          'promo_id': 'p1',
          'kind': 'internal',
          'post_id': 'elsewhere',
          'text': 'Promoted: $text',
          'image': '/media/mercy-poster.jpg',
        },
        {
          'promo_id': 'p2',
          'kind': 'external',
          'promo_text': 'Books for SSS students',
          'creative': '/media/books.jpg',
        },
        {
          'promo_id': 'p2',
          'kind': 'external',
          'promo_text': 'Books for SSS students',
          'creative': '/media/books.jpg',
        },
      ], shown);
      expect(eligible.map((e) => (e as Map)['promo_id']).toList(),
          ['p1', 'p2']);
    });
    test('eligible on a page without the original', () {
      final eligible = msEligiblePromoted([
        {'promo_id': 'p1', 'kind': 'internal', 'post_id': 'orig', 'text': text},
      ], [student]);
      expect(eligible.length, 1);
    });
    test('slot sequence never cycles within a page', () {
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
}
