import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/lite_data.dart';

void main() {
  group('exact image variant URLs', () {
    test('static own media gets bucketed width and quality', () {
      final url = msImageVariantUrl(
          'https://middleschools.pages.dev/media/uploads/a/photo.jpg',
          width: 500);
      expect(url, contains('msw=540'));
      expect(url, contains('msq=72'));
      expect(url, contains('msf=webp'));
    });

    test('Data Saver lowers quality, avatar width buckets small', () {
      final url = msImageVariantUrl(
          'https://middleschools.pages.dev/media/uploads/a/photo.png',
          width: 132, dataSaver: true);
      expect(url, contains('msw=192'));
      expect(url, contains('msq=55'));
    });

    test('animated and external media are never resized', () {
      const gif = 'https://middleschools.pages.dev/media/a/loop.gif';
      const webp = 'https://middleschools.pages.dev/media/a/loop.webp';
      const ext = 'https://example.com/photo.jpg';
      expect(msImageVariantUrl(gif, width: 96), gif);
      expect(msImageVariantUrl(webp, width: 96), webp);
      expect(msImageVariantUrl(ext, width: 96), ext);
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
    expect(read('pubspec.yaml'), contains('version: 0.3.33+36'));
  });
}
