import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/media_cache.dart';
import 'package:middleschools/host/video_playback.dart';

void main() {
  group('Data Saver OFF autoplays unmuted, ON poster plus tap', () {
    test('legacy no-poster video autoplays', () {
      expect(videoAutoplayAllowed(posterUrl: '', dataSaver: false),
          isTrue);
    });
    test('new Lite video with poster autoplays', () {
      expect(
          videoAutoplayAllowed(
              posterUrl: '/media/poster.jpg', dataSaver: false),
          isTrue);
    });
    test('Data Saver ON is poster plus tap, never autoplay', () {
      expect(
          videoAutoplayAllowed(
              posterUrl: '/media/poster.jpg', dataSaver: true),
          isFalse);
      expect(videoAutoplayAllowed(posterUrl: '', dataSaver: true),
          isFalse);
      expect(videoTapToPlayRequired(dataSaver: true), isTrue);
      expect(videoTapToPlayRequired(dataSaver: false), isFalse);
    });
    test('visible-only: 60 percent or half the viewport', () {
      expect(shouldAutoplayVideo(0), isFalse);
      expect(shouldAutoplayVideo(0.59), isFalse);
      expect(shouldAutoplayVideo(0.6), isTrue);
      expect(shouldAutoplayVideo(0.2, 0.5), isTrue);
      expect(shouldPlayLoopingVideo(0.49), isFalse);
      expect(shouldPlayLoopingVideo(0.5), isTrue);
      const viewport = Rect.fromLTWH(0, 100, 400, 600);
      expect(
          visibleFractionOf(
              const Rect.fromLTWH(0, 900, 400, 300), viewport),
          0);
    });
  });

  group('one audible video at a time', () {
    test('claim pauses previous, stale release keeps new owner',
        () {
      MsAudibleArbiter.debugReset();
      var pausedA = 0;
      final a = Object();
      final b = Object();
      MsAudibleArbiter.claim(a, () => pausedA++);
      MsAudibleArbiter.claim(b, () {});
      expect(pausedA, 1);
      expect(MsAudibleArbiter.isOwner(b), isTrue);
      MsAudibleArbiter.release(a);
      expect(MsAudibleArbiter.isOwner(b), isTrue);
      MsAudibleArbiter.release(b);
      expect(MsAudibleArbiter.isOwner(b), isFalse);
    });
  });

  group('cache once, validated, Lite caps', () {
    test('cache key ignores cache-bust query, keeps extension', () {
      expect(mediaCacheKey('https://x/media/a/b.mp4?v=abc'),
          mediaCacheKey('https://x/media/a/b.mp4'));
      expect(mediaCacheKey('https://x/media/a/b.webm'),
          endsWith('.webm'));
      expect(mediaCacheKey('https://x/media/a/b.mp4'),
          isNot(mediaCacheKey('https://x/media/a/c.mp4')));
    });
    test('container magic: mp4/mov ftyp and webm EBML only', () {
      expect(
          looksLikeVideoBytes(
              [0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, 0x69, 0x73]),
          isTrue);
      expect(looksLikeVideoBytes([0x1a, 0x45, 0xdf, 0xa3, 0, 0]),
          isTrue);
      // 401 HTML page must never poison the cache.
      expect(looksLikeVideoBytes('<html>Log in'.codeUnits), isFalse);
      expect(looksLikeVideoBytes(const []), isFalse);
    });
    test('content type and size caps', () {
      expect(videoContentTypeOk('video/mp4'), isTrue);
      expect(videoContentTypeOk('video/quicktime; codecs=x'),
          isTrue);
      expect(videoContentTypeOk('text/html'), isFalse);
      expect(videoContentTypeOk(null), isTrue);
      expect(loopingVideoCacheable(kLoopingVideoCacheCapBytes),
          isTrue);
      expect(
          loopingVideoCacheable(kLoopingVideoCacheCapBytes + 1),
          isFalse);
      expect(videoCacheableSize(null, 10), isTrue);
    });
  });

  group('media URL normalisation', () {
    final api = ApiClient.instance;
    test('every relative form lands on one /media URL', () {
      const want =
          'https://middleschools.pages.dev/media/uploads/u1/post-1.mp4';
      expect(api.mediaUrl('/media/uploads/u1/post-1.mp4'), want);
      expect(api.mediaUrl('media/uploads/u1/post-1.mp4'), want);
      expect(api.mediaUrl('uploads/u1/post-1.mp4'), want);
      expect(api.mediaUrl('//middleschools.pages.dev/media/'
          'uploads/u1/post-1.mp4'), want);
    });
    test('site assets and empty stay correct', () {
      expect(api.mediaUrl('/promote-avatar.jpg'),
          'https://middleschools.pages.dev/promote-avatar.jpg');
      expect(api.mediaUrl(''), '');
      expect(api.mediaUrl(null), '');
      expect(api.mediaUrl('null'), '');
    });
    test('no cookie header when signed out or foreign host', () {
      expect(api.mediaHeadersFor(
          'https://middleschools.pages.dev/media/x.mp4'), isNull);
      expect(
          api.mediaHeadersFor('https://example.com/media/x.mp4'),
          isNull);
    });
  });

  group('source gates', () {
    String read(String path) => File(path).readAsStringSync();
    test('tap-to-play only as the Data Saver poster gate', () {
      final lib = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .map((f) => f.readAsStringSync())
          .join('\n');
      expect(lib, contains('Tap to play'));
      expect(lib, contains('_awaitingTap'));
      expect(lib, isNot(contains('_tapLoaded')));
      expect(lib, isNot(contains('saves data')));
    });
    test('every audible surface claims arbiter at volume 1', () {
      for (final path in [
        'lib/features/post/post_card.dart',
        'lib/features/stories/stories_screen.dart',
        'lib/features/chats/chats_screen.dart',
        'lib/host/widgets.dart',
      ]) {
        final src = read(path);
        expect(src, contains('MsAudibleArbiter.claim'),
            reason: path);
        expect(src, contains('MsVideoVisibility'), reason: path);
      }
      expect(read('lib/features/stories/stories_screen.dart'),
          contains('setVolume(1)'));
      expect(read('lib/features/chats/chats_screen.dart'),
          contains('setVolume(1)'));
    });
    test('offscreen dispose and cache-once wired', () {
      final post = read('lib/features/post/post_card.dart');
      expect(post, contains('fraction==0 || !vpSurfaceVisible'));
      expect(post, contains('MsMediaCache.videoFile'));
      final cache = read('lib/host/media_cache.dart');
      // Oversize aborts, never drains the whole clip.
      expect(cache, isNot(contains('.drain')));
      expect(cache, contains('cachedOnly'));
      final app = read('lib/host/app.dart');
      expect(app, contains('TickerMode(enabled:index==i'));
      expect(app, contains('v0.3.49'));
      expect(read('pubspec.yaml'), contains('version: 0.3.49+52'));
    });
  });
}
