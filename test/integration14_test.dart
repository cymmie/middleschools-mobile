// Integration finish (14 corrections): one shared realtime
// WebSocket while foreground, low200/still/poster companions
// in the same upload, owner backfill guards, version markers.
// No network: fake socket connector, MockClient uploads.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/lite_media.dart';
import 'package:middleschools/host/realtime.dart';

class _FakeSocket implements RealtimeSocket {
  final controller = StreamController<dynamic>();
  final sent = <String>[];
  bool closed = false;
  @override
  Stream<dynamic> get stream => controller.stream;
  @override
  void add(String message) => sent.add(message);
  @override
  Future<void> close() async {
    closed = true;
    await controller.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('realtime protocol pure', () {
    test('domain to push-equivalent kind', () {
      expect(realtimeKindForDomain('chats'), 'message');
      expect(realtimeKindForDomain('posts'), 'post');
      expect(realtimeKindForDomain('notifications'), 'notification');
      expect(realtimeEventForDomain('chats')['source'], 'realtime');
    });

    test('feed only refreshes on feed domains', () {
      expect(realtimeDomainRefreshesFeed('posts'), isTrue);
      expect(realtimeDomainRefreshesFeed('engage'), isTrue);
      expect(realtimeDomainRefreshesFeed('chats'), isFalse);
      expect(realtimeDomainRefreshesFeed('notifications'), isFalse);
      expect(realtimeDomainRefreshesFeed('friends'), isFalse);
    });

    test('backoff: bye retry fast, failures exponential capped', () {
      expect(realtimeBackoffMs(0, retryMs: 250), 250);
      expect(realtimeBackoffMs(0), 1000);
      expect(realtimeBackoffMs(1), 2000);
      expect(realtimeBackoffMs(3), 8000);
      expect(realtimeBackoffMs(9), 30000);
      expect(realtimeBackoffMs(1, jitterMs: 999), 2250);
    });

    test('parse, cursor and changed filtering', () {
      expect(parseRealtimeMessage('not json'), isNull);
      expect(parseRealtimeMessage('[1]'), isNull);
      final msg = parseRealtimeMessage(jsonEncode({
        'type': 'changed',
        'changed': ['chats', 'bogus', 'posts'],
        'cursor': {'chats': '3', 'posts': '9'},
      }))!;
      expect(realtimeChangedDomains(msg), ['chats', 'posts']);
      expect(realtimeCursorOf(msg), {'chats': '3', 'posts': '9'});
    });
  });

  group('one shared socket', () {
    late List<_FakeSocket> sockets;
    late List<Uri> uris;
    late List<Map<String, dynamic>> emitted;

    setUp(() {
      sockets = [];
      uris = [];
      emitted = [];
      ApiClient.instance.cookie = 'ms_session=test';
      ApiClient.instance.user = {'id': 'me1', 'name': 'Test Student'};
      MsRealtime.instance.debugReset();
      MsRealtime.instance.jitterMs = () => 0;
      MsRealtime.instance.emit = emitted.add;
      MsRealtime.instance.connector = (uri, headers) async {
        uris.add(uri);
        expect(headers['Cookie'], 'ms_session=test');
        final socket = _FakeSocket();
        sockets.add(socket);
        return socket;
      };
    });

    tearDown(() {
      MsRealtime.instance.stop();
      MsRealtime.instance.debugReset();
    });

    test('hello carries cursor, changed emits per domain',
        () async {
      MsRealtime.instance.start();
      MsRealtime.instance.start(); // idempotent: one socket
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sockets.length, 1);
      expect(uris.single.scheme, 'wss');
      expect(uris.single.path, '/api/realtime');
      final hello = jsonDecode(sockets.single.sent.first) as Map;
      expect(hello['type'], 'hello');

      sockets.single.controller.add(jsonEncode({
        'type': 'hello',
        'protocol': 1,
        'cursor': {'chats': '1', 'posts': '2'},
      }));
      sockets.single.controller.add(jsonEncode({
        'type': 'changed',
        'changed': ['chats', 'posts', 'notifications'],
        'cursor': {'chats': '2', 'posts': '3', 'notifications': '1'},
      }));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(emitted.map((e) => e['domain']).join(','),
          'chats,posts,notifications');
      expect(emitted.first['kind'], 'message');
      expect(MsRealtime.instance.cursor?['chats'], '2');
    });

    test('bye reconnects with cursor after retryMs', () async {
      MsRealtime.instance.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      sockets.single.controller.add(jsonEncode({
        'type': 'hello',
        'cursor': {'chats': '5'},
      }));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      sockets.single.controller.add(jsonEncode({
        'type': 'bye',
        'reason': 'max-duration',
        'retryMs': 250,
        'cursor': {'chats': '6'},
      }));
      await Future<void>.delayed(const Duration(milliseconds: 450));
      expect(sockets.length, 2);
      final cursor =
          jsonDecode(uris[1].queryParameters['cursor']!) as Map;
      expect(cursor['chats'], '6');
      final hello = jsonDecode(sockets[1].sent.first) as Map;
      expect((hello['cursor'] as Map)['chats'], '6');
    });

    test('stop closes socket and cancels reconnect', () async {
      MsRealtime.instance.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      MsRealtime.instance.stop();
      expect(sockets.single.closed, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(sockets.length, 1);
    });
  });

  group('low200 companions pure', () {
    test('168 plus 32 is the 200kbps contract', () {
      expect(kLow200VideoBitsPerSecond, 168000);
      expect(kLow200AudioBitsPerSecond, 32000);
      expect(kLow200TotalBitsPerSecond, 200000);
    });

    test('measured rate proves or honestly falls to legacy', () {
      // 250KB over 10s is 200kbps.
      expect(measuredBitrate(250000, 10), 200000);
      expect(provesLow200(250000, 10), isTrue);
      expect(lowCompanionField(250000, 10), 'low200');
      // 1MB over 10s is 800kbps: legacy, never relabelled.
      expect(provesLow200(1000000, 10), isFalse);
      expect(lowCompanionField(1000000, 10), 'low');
      // Unknown duration proves nothing.
      expect(measuredBitrate(250000, 0), 0);
      expect(lowCompanionField(250000, 0), 'low');
    });

    test('media key parsing and backfill ownership', () {
      ApiClient.instance.user = {'id': 'me1', 'name': 'Test Student'};
      expect(
          liteMediaKeyFromUrl(
              'https://middleschools.pages.dev/media/uploads/me1/post-1.mp4?v=low'),
          'uploads/me1/post-1.mp4');
      expect(liteMediaKeyFromUrl('https://example.com/x.mp4'), '');
      expect(
          liteMediaKeyFromUrl('/media/uploads/me1/a.mp4.lite-low200.mp4'),
          '');
      expect(canBackfillKey('uploads/me1/post-1.mp4'), isTrue);
      expect(canBackfillKey('uploads/other/post-1.mp4'), isFalse);
      ApiClient.instance.user = {'id': 'admin1', 'name': 'MiddleSchools'};
      expect(canBackfillKey('uploads/other/post-1.mp4'), isTrue);
      ApiClient.instance.user = {'id': 'me1', 'name': 'Test Student'};
    });

    test('missing companions only when needsBackfill', () {
      expect(liteMissingCompanions(null), isEmpty);
      expect(
          liteMissingCompanions(
              {'needsBackfill': false, 'missing': ['low200']}),
          isEmpty);
      expect(
          liteMissingCompanions(
              {'needsBackfill': true, 'missing': ['low200', 'poster']}),
          ['low200', 'poster']);
    });
  });

  group('companions ride in the same upload request', () {
    late Directory tmp;
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('ms-lite-test');
    });
    tearDown(() async {
      ApiClient.instance.debugSetClient(http.Client());
      await tmp.delete(recursive: true);
    });

    test('uploadMedia sends file, poster, low200 and meta together',
        () async {
      final main = File('${tmp.path}/main.mp4')
        ..writeAsBytesSync(List.filled(1000, 1));
      final low = File('${tmp.path}/low.mp4')
        ..writeAsBytesSync(List.filled(250, 2));
      final poster = File('${tmp.path}/poster.jpg')
        ..writeAsBytesSync(List.filled(100, 3));
      var requests = 0;
      String? body;
      ApiClient.instance.debugSetClient(MockClient((req) async {
        requests++;
        body = req.body;
        return http.Response(
            jsonEncode({
              'key': 'uploads/me1/post-1.mp4',
              'url': '/media/uploads/me1/post-1.mp4',
              'posterKey':
                  'uploads/me1/post-1.mp4.lite-poster.jpg',
            }),
            201,
            headers: {'content-type': 'application/json'});
      }));
      ApiClient.instance.cookie = 'ms_session=test';
      final up = await ApiClient.instance.uploadMedia(
        main.path,
        'post',
        'video/mp4',
        fields: const {
          'meta_duration': '10.000',
          'low200_bitrate': '200000',
        },
        companions: [
          (field: 'low200', path: low.path, mime: 'video/mp4'),
          (field: 'poster', path: poster.path, mime: 'image/jpeg'),
        ],
      );
      expect(requests, 1);
      expect(up['posterKey'], contains('lite-poster'));
      expect(body, contains('name="file"'));
      expect(body, contains('name="low200"'));
      expect(body, contains('name="poster"'));
      expect(body, contains('name="meta_duration"'));
      expect(body, contains('name="low200_bitrate"'));
    });

    test('backfill companions post to lite-companions with key',
        () async {
      final still = File('${tmp.path}/still.jpg')
        ..writeAsBytesSync(List.filled(100, 4));
      Uri? seen;
      String? body;
      ApiClient.instance.debugSetClient(MockClient((req) async {
        seen = req.url;
        body = req.body;
        return http.Response(jsonEncode({'key': 'uploads/me1/a.gif'}),
            201,
            headers: {'content-type': 'application/json'});
      }));
      await ApiClient.instance.uploadLiteCompanions(
        'uploads/me1/a.gif',
        fields: const {'animated': '1', 'meta_bytes': '5000'},
        companions: [
          (field: 'still', path: still.path, mime: 'image/jpeg'),
        ],
      );
      expect(seen?.path, '/api/upload/lite-companions');
      expect(body, contains('name="key"'));
      expect(body, contains('uploads/me1/a.gif'));
      expect(body, contains('name="still"'));
    });
  });
}
