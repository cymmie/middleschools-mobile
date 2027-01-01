import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/lite_data.dart';
import 'package:middleschools/host/media_cache.dart';

// Official MiddleSchools profile picture, cover and post
// pictures not loading (2026-12-29 screenshots): the phone
// downloaded the huge originals (cover 363KB, post 349KB)
// because canonical URLs stripped every variant, one slow
// failure was then permanent (no retry), and v0.3.34 cache
// validation rejected image downloads. Server variants
// exist and are tiny (avatar 2.2KB, cover feed 25KB).
const _base = 'https://middleschools.pages.dev/media/uploads/official';
void main() {
  group('server-shrunk variant URLs', () {
    test('official avatar asks for the 96px avatar variant', () {
      expect(
          msPhotoVariantUrl('$_base/avatar-1.png', decodeWidth: 108),
          '$_base/avatar-1.png?v=avatar');
      expect(
          msPhotoVariantUrl('$_base/avatar-1.png', decodeWidth: 252),
          '$_base/avatar-1.png?v=thumb');
    });
    test('cover and post picture ask for feed, saver steps down', () {
      expect(msPhotoVariantUrl('$_base/post-1.jpg', decodeWidth: 720),
          '$_base/post-1.jpg?v=feed');
      expect(
          msPhotoVariantUrl('$_base/post-1.jpg',
              decodeWidth: 720, dataSaver: true),
          '$_base/post-1.jpg?v=thumb&mss=1');
      expect(msPhotoVariantUrl('$_base/cover-1.jpg', decodeWidth: 1080),
          '$_base/cover-1.jpg?v=full');
    });
    test('animated profile/cover: compressed anim OFF, still ON', () {
      expect(
          msPhotoVariantUrl('$_base/cover-1.webp',
              decodeWidth: 720,
              shrinkAnimated: true,
              stillWhenDataSaver: true),
          '$_base/cover-1.webp?v=anim');
      expect(
          msPhotoVariantUrl('$_base/cover-1.gif',
              decodeWidth: 720,
              dataSaver: true,
              shrinkAnimated: true,
              stillWhenDataSaver: true),
          '$_base/cover-1.gif?v=still&mss=1');
      expect(
          msPhotoVariantUrl('$_base/avatar-1.gif',
              decodeWidth: 108,
              shrinkAnimated: true,
              stillWhenDataSaver: true),
          '$_base/avatar-1.gif?v=anim');
    });
    test('ordinary animated, poster, external and asset untouched', () {
      expect(msPhotoVariantUrl('$_base/sticker.webp', decodeWidth: 200),
          '$_base/sticker.webp');
      expect(
          msPhotoVariantUrl('$_base/clip-1.mp4?v=poster',
              decodeWidth: 720),
          '$_base/clip-1.mp4?v=poster');
      expect(
          msPhotoVariantUrl('https://example.com/photo.jpg',
              decodeWidth: 720),
          'https://example.com/photo.jpg');
      expect(
          msPhotoVariantUrl(
              'https://middleschools.pages.dev/promote-avatar.jpg',
              decodeWidth: 108),
          'https://middleschools.pages.dev/promote-avatar.jpg');
    });
    test('variant cache entries never collide', () {
      final keys = {
        mediaCacheKey('$_base/cover-1.webp?v=anim'),
        mediaCacheKey('$_base/cover-1.webp?v=still'),
        mediaCacheKey('$_base/cover-1.webp?v=feed'),
        mediaCacheKey('$_base/cover-1.webp?v=avatar'),
        mediaCacheKey('$_base/cover-1.webp'),
      };
      expect(keys.length, 5);
    });
  });
  group('wiring and retry', () {
    String read(String p) => File(p).readAsStringSync();
    test('cached image downloads variant and retries failures', () {
      final src = read('lib/host/cached_image.dart');
      expect(src, contains('msPhotoVariantUrl(_canonical'));
      expect(src, contains('maxAttempts = 4'));
      expect(src, contains('_retryTimer = Timer(delay'));
      expect(src, contains('A failed picture is never permanent'));
    });
    test('post picture shrinks animated, still on saver', () {
      final src = read('lib/features/post/post_card.dart');
      expect(src, contains('shrinkAnimated:true,stillWhenDataSaver:true'));
    });
    test('image downloads pass per-kind cache validation', () {
      expect(msCacheContentTypeOk(MsCacheKind.photo, 'image/png'), isTrue);
      expect(
          msCacheContentTypeOk(MsCacheKind.photo, 'image/webp'), isTrue);
      expect(msCacheBytesOk(MsCacheKind.photo, [0x89, 0x50, 0x4e, 0x47]),
          isTrue);
    });
    test('version stays prepared v0.3.55', () {
      expect(read('pubspec.yaml'), contains('version: 0.3.55+58'));
    });
  });
}
