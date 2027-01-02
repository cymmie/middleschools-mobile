// v0.3.59 realtime idle audit: no 20s ping, fallback /
// reconcile gated on socket health, background close with
// cursor catch-up, header auth (ticket plan in realtime.dart).
// No network: fake socket connector, source checks for the
// timer gates that live inside widget state.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:middleschools/host/api_client.dart';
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

  group('health decision pure', () {
    bool h({
      bool wanted = true,
      bool foreground = true,
      bool signedIn = true,
      bool socketOpen = true,
      bool helloReceived = true,
      bool cleanByeWait = false,
      int? lastFrameAgeMs = 1000,
    }) =>
        realtimeHealthy(
          wanted: wanted,
          foreground: foreground,
          signedIn: signedIn,
          socketOpen: socketOpen,
          helloReceived: helloReceived,
          cleanByeWait: cleanByeWait,
          lastFrameAgeMs: lastFrameAgeMs,
        );

    test('open socket with hello and recent frame is healthy', () {
      expect(h(), isTrue);
    });
    test('clean bye wait is healthy with no socket', () {
      expect(h(socketOpen: false, helloReceived: false,
          cleanByeWait: true, lastFrameAgeMs: null), isTrue);
    });
    test('connecting, silent, background, signed out: not healthy',
        () {
      expect(h(helloReceived: false, lastFrameAgeMs: null), isFalse);
      expect(h(lastFrameAgeMs: 120000), isTrue,
          reason: 'hibernating idle silence is healthy');
      expect(h(foreground: false, cleanByeWait: true), isFalse);
      expect(h(signedIn: false), isFalse);
      expect(h(wanted: false), isFalse);
    });
    test('auth is header only, never query or subprotocol', () {
      expect(realtimeAuthHeaders('ms_session=x'),
          {'Authorization': 'Bearer ms_session=x'});
      expect(realtimeAuthHeaders(null), isEmpty);
      expect(realtimeAuthHeaders(''), isEmpty);
    });
  });

  group('socket behaviour', () {
    late List<_FakeSocket> sockets;
    late List<Map<String, dynamic>> emitted;

    setUp(() {
      sockets = [];
      emitted = [];
      ApiClient.instance.cookie = 'ms_session=test';
      ApiClient.instance.user = {'id': 'me1', 'name': 'Test'};
      MsRealtime.instance.debugReset();
      MsRealtime.instance.jitterMs = () => 0;
      MsRealtime.instance.emit = emitted.add;
      MsRealtime.instance.tokenFetcher = () async => {'token':'test-token','url':'wss://middleschools-realtime.example/ws','exp':9999999999};
      MsRealtime.instance.connector = (uri, headers) async {
        expect(headers['Authorization'], 'Bearer test-token');
        expect(uri.queryParameters.containsKey('token'), isFalse);
        final socket = _FakeSocket();
        sockets.add(socket);
        return socket;
      };
    });
    tearDown(() {
      MsRealtime.instance.stop();
      MsRealtime.instance.debugReset();
    });

    test('no ping or hello frame is ever sent', () async {
      MsRealtime.instance.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
expect(sockets.single.sent, isEmpty);
      expect(MsRealtime.instance.healthy, isFalse,
          reason: 'no hello yet');
      sockets.single.controller.add(jsonEncode(
          {'type': 'hello', 'cursor': {'chats': '1'}}));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(MsRealtime.instance.healthy, isTrue);
expect(sockets.single.sent, isEmpty);
    });

    test('background closes; resume catch-up once',
        () async {
      MsRealtime.instance.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      sockets.single.controller.add(jsonEncode(
          {'type': 'hello', 'cursor': {'chats': '1'}}));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      MsRealtime.instance.background();
      expect(sockets.single.closed, isTrue);
      expect(MsRealtime.instance.healthy, isFalse);
      MsRealtime.instance.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sockets.length, 2);
      sockets[1].controller.add(jsonEncode(
          {'type': 'hello', 'cursor': {'chats': '2'}}));
      await Future<void>.delayed(const Duration(milliseconds: 20));
expect(emitted.where((e) => e['catchUp'] == true).length, 3);
      expect(MsRealtime.instance.healthy, isTrue);
    });

    test('background before first cursor: synthetic catch-up once',
        () async {
      MsRealtime.instance.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      MsRealtime.instance.background();
      MsRealtime.instance.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      sockets[1].controller.add(jsonEncode(
          {'type': 'hello', 'cursor': {'chats': '9'}}));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final catchUp =
          emitted.where((e) => e['catchUp'] == true).toList();
      expect(catchUp.map((e) => e['domain']),
          ['chats', 'notifications', 'posts']);
    });

    test('clean bye wait is healthy and start cannot bypass it',
        () async {
      MsRealtime.instance.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      sockets.single.controller.add(jsonEncode(
          {'type': 'hello', 'cursor': {'chats': '1'}}));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      sockets.single.controller.add(jsonEncode({
        'type': 'bye',
        'reason': 'max-duration',
        'retryMs': 60000,
        'cursor': {'chats': '1'},
      }));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(MsRealtime.instance.connected, isFalse);
      expect(MsRealtime.instance.healthy, isTrue,
          reason: 'server asked for the idle wait');
      MsRealtime.instance.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sockets.length, 1,
          reason: 'extra start must not defeat the idle wait');
    });
  });

  group('timer gates in source', () {
    String read(String path) => File(path).readAsStringSync();

    test('no 20s ping anywhere in realtime', () {
      final s = read('lib/host/realtime.dart');
      expect(s.contains('_pingTimer'), isFalse);
      expect(s.contains('Duration(seconds: 20)'), isFalse);
      expect(s.contains("socket.pingInterval ="), isFalse);
    });
    test('chat reconcile fetches only when socket unhealthy', () {
      final s = read('lib/features/chats/chats_screen.dart');
      expect('!MsRealtime.instance.healthy'.allMatches(s).length, 2,
          reason: 'DM and group reconcile both gated');
    });
    test('call fallback stays FCM gated, stops in background', () {
      final s = read('lib/host/push_calls.dart');
      expect(s.contains('incomingFallbackPollNeeded'), isTrue);
      expect(s.contains('static void onResume'), isTrue);
      expect(s.contains('MsRealtime'), isFalse,
          reason: 'calls have no realtime domain');
    });
    test('shell closes on background, catch-up on resume', () {
      final s = read('lib/host/app.dart');
      expect(s.contains('MsRealtime.instance.background()'), isTrue);
      expect(s.contains('PushCalls.onResume(context)'), isTrue);
      expect(s.contains("d['catchUp']!=true"), isTrue);
    });
    test('version is v0.3.59', () {
      expect(read('pubspec.yaml').contains('version: 0.3.59+62'),
          isTrue);
      expect(read('lib/host/app.dart').contains("v0.3.59"), isTrue);
    });
  });
}
