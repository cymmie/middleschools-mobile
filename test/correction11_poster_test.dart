import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/cached_image.dart';
import 'package:middleschools/host/lite_data.dart';
import 'package:middleschools/host/media_cache.dart';
import 'package:middleschools/host/theme.dart';

// Correction 11 exact: Data Saver ON shows the picture
// preview plus tap-to-play, the tap saves the compressed
// clip to disk, and rewatching uses zero data. Regression
// covered here: the disk cache validated every download as
// a video, so image/jpeg posters were rejected and the
// preview stayed a plain black box; legacy/chat/story/
// advert payloads also carried no poster at all.
const _png1x1 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=';
const _video =
    'https://middleschools.pages.dev/media/uploads/u1/clip-1.mp4';

void main() {
  group('poster picture preview derivation', () {
    test('empty payload poster derives the backend companion', () {
      expect(msVideoPosterUrl(_video), '$_video?v=poster');
      expect(msVideoPosterUrl('/media/uploads/u1/clip-1.mp4'),
          '$_video?v=poster');
      expect(msVideoPosterCandidates(_video), ['$_video?v=poster']);
    });
    test('explicit poster wins, derived stays as fallback', () {
      expect(
          msVideoPosterCandidates(_video,
              posterUrl: '/media/uploads/u1/poster.jpg'),
          [
            'https://middleschools.pages.dev/media/uploads/u1/poster.jpg',
            '$_video?v=poster',
          ]);
    });
    test('external video derives nothing', () {
      expect(msVideoPosterUrl('https://example.com/clip.mp4'), '');
      expect(msVideoPosterUrl('https://example.com/photo.jpg'), '');
    });
    test('canonical photo URL keeps the poster companion', () {
      expect(msCanonicalPhotoUrl('$_video?v=poster'),
          '$_video?v=poster');
      expect(
          msCanonicalPhotoUrl(
              'https://middleschools.pages.dev/media/uploads/u/photo.jpg?v=avatar&w=96'),
          'https://middleschools.pages.dev/media/uploads/u/photo.jpg');
    });
    test('poster cache entry never collides with the clip', () {
      expect(mediaCacheKey('$_video?v=poster'),
          isNot(mediaCacheKey(_video)));
      expect(mediaCacheKey('$_video?v=poster'), endsWith('.jpg'));
      expect(mediaCacheKey('$_video?v=abc'), mediaCacheKey(_video));
    });
    test('cache content type is checked per kind', () {
      expect(msCacheContentTypeOk(MsCacheKind.photo, 'image/jpeg'),
          isTrue);
      expect(msCacheContentTypeOk(MsCacheKind.video, 'image/jpeg'),
          isFalse);
      final cache =
          File('lib/host/media_cache.dart').readAsStringSync();
      expect(cache,
          contains("msCacheContentTypeOk(kind, res.headers['content-type'])"));
      expect(cache,
          isNot(contains("!videoContentTypeOk(res.headers")));
    });
  });

  group('poster and clip download once, rewatch zero data', () {
    late Directory tmp;
    var requests = <String>[];
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('ms-c11-test');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => tmp.path,
      );
      requests = <String>[];
      ApiClient.instance.debugSetClient(MockClient((req) async {
        requests.add(req.url.toString());
        if (req.url.queryParameters['v'] == 'poster') {
          return http.Response.bytes(base64Decode(_png1x1), 200,
              headers: {'content-type': 'image/jpeg'});
        }
        // Minimal MP4 ftyp head, labelled video.
        final bytes = <int>[
          0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, 0x69, 0x73,
          ...List.filled(64, 0),
        ];
        return http.Response.bytes(bytes, 200,
            headers: {'content-type': 'video/mp4'});
      }));
    });
    tearDown(() async {
      ApiClient.instance.debugSetClient(http.Client());
      AppSettings.instance.dataSaver = true;
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('poster jpeg caches once, second ask is disk only',
        () async {
      final poster = msVideoPosterUrl(_video);
      final first = await MsMediaCache.photoFile(poster);
      expect(first, isNotNull);
      expect(requests, [poster]);
      final second = await MsMediaCache.photoFile(poster);
      expect(second?.path, first?.path);
      expect(requests, hasLength(1),
          reason: 'rewatch preview must use zero data');
    });

    test('tap clip saves compressed to disk, rewatch zero data',
        () async {
      final first = await MsMediaCache.videoFile(_video,
          downloadUrl: msVideoVariantUrl(_video, dataSaver: true));
      expect(first, isNotNull);
      expect(requests.single, contains('v=low'));
      expect(requests.single, contains('msv=360'));
      final again =
          await MsMediaCache.videoFile(_video, cachedOnly: true);
      expect(again?.path, first?.path);
      expect(requests, hasLength(1),
          reason: 'disk rewatch must use zero data');
    });

    testWidgets('Data Saver preview picture actually renders',
        (tester) async {
      AppSettings.instance.dataSaver = true;
      await tester.runAsync(() async {
        await tester.pumpWidget(const MaterialApp(
          home: SizedBox(
            width: 320,
            height: 180,
            child: MsVideoPoster(videoUrl: _video),
          ),
        ));
        await Future<void>.delayed(
            const Duration(milliseconds: 500));
        await tester.pump();
      });
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(requests, ['$_video?v=poster']);
    });
  });

  group('every audible surface shows the preview', () {
    String read(String path) => File(path).readAsStringSync();
    test('post, chat, story, player and looping still wired', () {
      for (final path in [
        'lib/features/post/post_card.dart',
        'lib/features/chats/chats_screen.dart',
        'lib/features/stories/stories_screen.dart',
        'lib/host/widgets.dart',
      ]) {
        final src = read(path);
        expect(src, contains('MsVideoPoster'), reason: path);
        expect(src, contains('Tap to play'), reason: path);
        expect(src, contains('_awaitingTap'), reason: path);
      }
      // Advert videos ride PostVideo, so they inherit it.
      expect(read('lib/features/feed/feed_screen.dart'),
          contains('PostVideo(url:media,advert:true)'));
    });
    test('chat and assistant uploads generate a poster', () {
      final chats = read('lib/features/chats/chats_screen.dart');
      expect(chats, isNot(contains('poster:false')));
      expect(chats, contains("uploadLiteMedia(m.path,'chat',m.mime)"));
    });
    test('release version bumped', () {
      expect(read('pubspec.yaml'), contains('version: 0.3.35+38'));
      expect(read('lib/host/app.dart'), contains('v0.3.35'));
    });
  });
}
