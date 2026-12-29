import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/cached_image.dart';
import 'package:middleschools/host/lite_data.dart';
import 'package:middleschools/host/media_cache.dart';
import 'package:middleschools/host/stickers.dart';
import 'package:middleschools/host/theme.dart';
import 'package:middleschools/host/video_playback.dart';

// Items 8-12: disk-cache-once photos/stickers/chat files/
// voice, 24kbps voice recording, one-user posts endpoint,
// animated profile/banner/advert shrink + still under Data
// Saver, poster plus tap video saving the compressed clip,
// and one canonical photo URL everywhere.
const _png1x1 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=';
const _gif1x1 = 'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';

void main() {
  group('item 12 one photo URL, decode caps kept', () {
    test('every surface form lands on the same URL', () {
      const base = 'https://middleschools.pages.dev/media/uploads/u/photo.jpg';
      for (final variant in [
        '?v=avatar&w=96&msw=96&msq=55&msf=webp',
        '?v=thumb&msw=360&msq=72',
        '?v=feed&msw=720',
        '?v=full&msw=1080&msq=55',
        '?v=hashvalue',
        '',
      ]) {
        expect(msCanonicalPhotoUrl('$base$variant'), base, reason: variant);
      }
    });
    test('no variant URL builder or network image left in lib', () {
      final lib = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .map((f) => f.readAsStringSync())
          .join('\n');
      expect(lib, isNot(contains('msImageVariantUrl')));
      expect(lib, isNot(contains('Image.network(')));
      expect(lib, isNot(contains('NetworkImage(')));
      expect(lib, contains('MsCachedImage'));
      expect(lib, contains('decodeWidth'));
    });
  });

  group('item 8 disk cache once, validated, bounded', () {
    test('cache key is one entry per canonical media', () {
      // Server now really resizes: each shrunk bucket is its
      // own entry, other query wishes share the canonical one.
      expect(mediaCacheKey('https://x/media/a/photo.jpg?v=avatar&msw=96'),
          isNot(mediaCacheKey('https://x/media/a/photo.jpg')));
      expect(mediaCacheKey('https://x/media/a/photo.jpg?msw=96'),
          mediaCacheKey('https://x/media/a/photo.jpg'));
      expect(mediaCacheKey('https://x/media/a/note.m4a'), endsWith('.m4a'));
      expect(mediaCacheKey('https://x/stickers/books.webp'), endsWith('.webp'));
      expect(mediaCacheKey('https://x/media/a/report.pdf'), endsWith('.pdf'));
    });
    test('photo, sticker and voice bytes are sniffed', () {
      expect(looksLikeImageBytes(base64Decode(_png1x1)), isTrue);
      expect(looksLikeImageBytes(base64Decode(_gif1x1)), isTrue);
      expect(looksLikeImageBytes('<html>Log in'.codeUnits), isFalse);
      expect(
          looksLikeAudioBytes(
              [0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, 0x4d, 0x34, 0x41]),
          isTrue);
      expect(looksLikeAudioBytes('ID3'.codeUnits), isTrue);
      expect(looksLikeAudioBytes('<html>'.codeUnits), isFalse);
      expect(msCacheContentTypeOk(MsCacheKind.photo, 'image/jpeg'), isTrue);
      expect(msCacheContentTypeOk(MsCacheKind.photo, 'text/html'), isFalse);
      expect(msCacheContentTypeOk(MsCacheKind.voice, 'audio/mp4'), isTrue);
      expect(msCacheCapBytes(MsCacheKind.sticker),
          lessThanOrEqualTo(2 * 1024 * 1024));
      expect(kMediaCacheTotalCapBytes, lessThanOrEqualTo(64 * 1024 * 1024));
    });
    test('voice recording is 24kbps mono', () {
      expect(kVoiceNoteBitRate, 24000);
      final chats =
          File('lib/features/chats/chats_screen.dart').readAsStringSync();
      expect(chats, contains('bitRate:kVoiceNoteBitRate'));
      expect(chats, contains('numChannels:kVoiceNoteChannels'));
      expect(chats, isNot(contains('bitRate:64000')));
    });
    test('chat file, voice and encrypted media check disk first', () {
      final chats =
          File('lib/features/chats/chats_screen.dart').readAsStringSync();
      expect(chats, contains('MsMediaCache.chatFile'));
      expect(chats, contains('MsMediaCache.voiceFile'));
      expect(chats, contains('MsMediaCache.cachedFile'));
      expect(chats, contains('MsMediaCache.encryptedFile'));
      expect(chats, contains('openCachedChatFile'));
      final cache = File('lib/host/media_cache.dart').readAsStringSync();
      expect(cache, contains('Check the disk before any download'));
      expect(cache, contains('photoFile'));
      expect(cache, contains('stickerFile'));
    });
  });

  group('item 9 one-user posts endpoint, graceful fallback', () {
    test('parser accepts the convention shapes only', () {
      expect(
          parseUserPosts({
            'posts': [1, 2]
          }),
          [1, 2]);
      expect(parseUserPosts({'items': []}), isEmpty);
      expect(parseUserPosts([3]), [3]);
      expect(parseUserPosts({'user': {}}), isNull);
      expect(parseUserPosts(null), isNull);
      expect(parseUserPosts('nope'), isNull);
    });
    test('profile, visiting profile and Promote use it', () {
      final profile =
          File('lib/features/profile/profile_screen.dart').readAsStringSync();
      expect('userPosts('.allMatches(profile).length, greaterThanOrEqualTo(2));
      // Fallbacks stay: embedded posts and the home filter.
      expect(profile, contains("/api/posts?scope=home"));
      final menu =
          File('lib/features/menu/menu_screens.dart').readAsStringSync();
      expect(menu, contains('userPosts('));
      final api = File('lib/host/api_client.dart').readAsStringSync();
      expect(api, contains('/posts'));
      expect(api, contains('Uri.encodeComponent(id)'));
    });
  });

  group('items 10 and 11 saver rules', () {
    test('saver ON poster plus tap, OFF autoplay unmuted', () {
      expect(videoAutoplayAllowed(posterUrl: 'p', dataSaver: false), isTrue);
      expect(videoAutoplayAllowed(posterUrl: 'p', dataSaver: true), isFalse);
      expect(videoTapToPlayRequired(dataSaver: true), isTrue);
    });
    test('tap saves compressed clip to disk on every surface', () {
      for (final path in [
        'lib/features/post/post_card.dart',
        'lib/features/chats/chats_screen.dart',
        'lib/features/stories/stories_screen.dart',
        'lib/host/widgets.dart',
      ]) {
        final src = File(path).readAsStringSync();
        expect(src, contains('_awaitingTap'), reason: path);
        expect(src, contains('downloadUrl:msVideoVariantUrl'), reason: path);
        expect(src, contains('Tap to play'), reason: path);
      }
    });
    test('animated profile banner advert shrink and still', () {
      final widgets = File('lib/host/widgets.dart').readAsStringSync();
      expect(widgets, contains('stillWhenDataSaver:true'));
      expect(widgets, contains('shrinkAnimated:true'));
      expect(widgets, contains('_stillMode'));
      final profile =
          File('lib/features/profile/profile_screen.dart').readAsStringSync();
      expect(profile, contains('kAnimatedBannerDecodeWidth'));
      final feed =
          File('lib/features/feed/feed_screen.dart').readAsStringSync();
      expect(feed, contains('kAnimatedAdvertDecodeWidth'));
      expect(feed, contains('PostVideo(url:media,advert:true)'));
      final cached = File('lib/host/cached_image.dart').readAsStringSync();
      expect(cached, contains('instantiateImageCodec'));
      expect(cached, contains('targetWidth'));
    });
    test('Premium stickers still animate, cached once', () {
      final stickers = File('lib/host/stickers.dart').readAsStringSync();
      expect(stickers, contains('MsCacheKind.sticker'));
      expect(stickers, isNot(contains('stillWhenDataSaver')));
      expect(stickers, isNot(contains('cacheWidth')));
    });
  });

  group('disk-cache-once widget proof, no network', () {
    late Directory tmp;
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('ms-media-test');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => tmp.path,
      );
    });
    tearDown(() async {
      AppSettings.instance.dataSaver = true;
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    Future<void> seed(String url, MsCacheKind kind, List<int> bytes) async {
      final dir = Directory('${tmp.path}/ms-media-cache');
      await dir.create(recursive: true);
      final key = mediaCacheKey(url,
          fallbackExt: kind == MsCacheKind.sticker
              ? 'webp'
              : kind == MsCacheKind.voice
                  ? 'm4a'
                  : 'jpg');
      await File('${dir.path}/$key').writeAsBytes(bytes);
    }

    // Real file IO (disk cache) needs the real async zone.
    Future<void> pumpReal(WidgetTester tester, Widget w) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(w);
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await tester.pump();
    }

    testWidgets('photo renders from disk, shrunk variant entry',
        (tester) async {
      const url = 'https://middleschools.pages.dev/media/uploads/u/photo.jpg';
      await tester
          .runAsync(() => seed('$url?v=avatar', MsCacheKind.photo, base64Decode(_png1x1)));
      await pumpReal(
          tester,
          const MaterialApp(
            home: MsCachedImage(
              url: '$url?v=avatar&msw=96&msq=55',
              width: 40,
              height: 40,
              decodeWidth: 120,
            ),
          ));
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('animated avatar still under saver, shrunk off',
        (tester) async {
      const url = 'https://middleschools.pages.dev/media/uploads/u/loop.gif';
      await tester.runAsync(() async {
        await seed('$url?v=still', MsCacheKind.photo, base64Decode(_gif1x1));
        await seed('$url?v=anim', MsCacheKind.photo, base64Decode(_gif1x1));
      });
      AppSettings.instance.dataSaver = true;
      await pumpReal(
          tester,
          const MaterialApp(
            home: MsCachedImage(
              url: url,
              width: 40,
              height: 40,
              decodeWidth: 120,
              animatedDecodeWidth: 96,
              shrinkAnimated: true,
              stillWhenDataSaver: true,
            ),
          ));
      expect(find.byType(RawImage), findsOneWidget);

      AppSettings.instance.dataSaver = false;
      await pumpReal(
          tester,
          const MaterialApp(
            home: MsCachedImage(
              url: url,
              width: 40,
              height: 40,
              decodeWidth: 120,
              animatedDecodeWidth: 96,
              shrinkAnimated: true,
              stillWhenDataSaver: true,
            ),
          ));
      expect(find.byType(RawImage), findsOneWidget);
    });

    testWidgets('Premium sticker renders from disk cache', (tester) async {
      await tester.runAsync(() => seed(
          stickerUrl('books'), MsCacheKind.sticker, base64Decode(_gif1x1)));
      await pumpReal(
          tester,
          const MaterialApp(
            home: MsAnimatedSticker(id: 'books', size: 64),
          ));
      expect(find.byType(Image), findsOneWidget);
    });
  });
}
