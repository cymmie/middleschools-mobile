import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/lite_data.dart';

void main() {
  group('one canonical photo URL everywhere', () {
    test('variant and cache-bust parameters are stripped', () {
      const base =
          'https://middleschools.pages.dev/media/uploads/a/photo.jpg';
      expect(msCanonicalPhotoUrl('$base?v=avatar&w=96&msw=96&msq=55&msf=webp'),
          base);
      expect(msCanonicalPhotoUrl('$base?v=feed&msw=720&msq=72'), base);
      expect(msCanonicalPhotoUrl('$base?v=abc123'), base);
      expect(msCanonicalPhotoUrl(base), base);
    });

    test('animated, external and signed URLs stay valid', () {
      const gif = 'https://middleschools.pages.dev/media/a/loop.gif';
      const ext = 'https://example.com/photo.jpg?v=1';
      const signed =
          'https://middleschools.pages.dev/media/a/photo.jpg?token=x&v=1';
      expect(msCanonicalPhotoUrl(gif), gif);
      expect(msCanonicalPhotoUrl(ext), ext);
      expect(msCanonicalPhotoUrl(signed), signed);
    });

    test('animated shrink caps and voice bitrate are Lite', () {
      expect(kAnimatedAvatarDecodeWidth, lessThanOrEqualTo(192));
      expect(kAnimatedBannerDecodeWidth, lessThanOrEqualTo(360));
      expect(kAnimatedAdvertDecodeWidth, lessThanOrEqualTo(360));
      expect(kVoiceNoteBitRate, 24000);
      expect(kVoiceNoteChannels, 1);
    });
  });

  group('lowest video rendition', () {
    const video = 'https://middleschools.pages.dev/media/a/clip.mp4';
    test('mobile autoplay asks 480, Data Saver 360', () {
      expect(msVideoVariantUrl(video), contains('msv=480'));
      expect(msVideoVariantUrl(video, dataSaver: true),
          contains('msv=360'));
    });
    test('fullscreen asks 720 unless Data Saver', () {
      expect(msVideoVariantUrl(video, fullscreen: true),
          contains('msv=720'));
      expect(
          msVideoVariantUrl(video, fullscreen: true, dataSaver: true),
          contains('msv=360'));
    });
  });

  group('MB per 10 minutes meter', () {
    test('rate math', () {
      expect(mbPer10MinutesFor(1024 * 1024, 600), closeTo(1, 1e-9));
      expect(mbPer10MinutesFor(5 * 1024 * 1024, 300), closeTo(10, 1e-9));
      expect(mbPer10MinutesFor(1024, 0), 0);
    });
    test('categories accumulate', () {
      final meter = MsDataMeter.instance..debugReset();
      meter.record('api', down: 100);
      meter.record('advert', down: 50);
      meter.record('upload', up: 25);
      expect(meter.totalBytes, 175);
      expect(meter.downByCategory['advert'], 50);
      meter.debugReset();
    });
  });

  test('zero background polling and bounded caches are wired', () {
    String read(String p) => File(p).readAsStringSync();
    expect(read('lib/host/push_calls.dart'),
        contains('AppLifecycleState.resumed'));
    expect(read('lib/features/calls/call_screen.dart'),
        contains('AppLifecycleState.resumed'));
    expect(read('lib/host/cache_sync.dart'), contains('maxTotalBytes'));
    expect(read('lib/host/api_client.dart'),
        contains("'Accept-Encoding':'gzip'"));
    expect(read('lib/host/api_client.dart'), contains('If-None-Match'));
    expect(read('pubspec.yaml'), contains('version: 0.3.45+48'));
  });
}
