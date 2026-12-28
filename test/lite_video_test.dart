import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/post/post_card.dart';

void main() {
  test('legacy no-poster video never autoplays/downloads', () {
    expect(videoAutoplayAllowed(posterUrl: '', dataSaver: false),
        isFalse);
  });
  test('new Lite video with poster autoplays', () {
    expect(
        videoAutoplayAllowed(
            posterUrl: '/media/poster.jpg', dataSaver: false),
        isTrue);
  });
  test('Data Saver blocks autoplay even with poster', () {
    expect(
        videoAutoplayAllowed(
            posterUrl: '/media/poster.jpg', dataSaver: true),
        isFalse);
  });
}
