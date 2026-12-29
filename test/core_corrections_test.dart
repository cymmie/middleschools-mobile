// Core corrections: lazy tabs, one shared connection with
// coalesced GETs, ?since= delta chat, communities cache,
// notification mark-read guard, TrafficStats meter and the
// Data Saver default. No network: a fake shared client counts
// requests, SharedPreferences is mocked.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/chats/chats_screen.dart';
import 'package:middleschools/features/home/home_screen.dart';
import 'package:middleschools/features/notifications/notifications_screen.dart';
import 'package:middleschools/features/profile/profile_screen.dart';
import 'package:middleschools/features/school/school_screen.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/app.dart';
import 'package:middleschools/host/lite_data.dart';
import 'package:middleschools/host/push_calls.dart';
import 'package:middleschools/host/theme.dart';

void main() {
  group('delta chat', () {
    test('cursor is newest server time minus 1ms, temps ignored', () {
      expect(chatSinceCursor([]), 0);
      expect(
          chatSinceCursor([
            {'id': 'a', 'createdAt': 1000},
            {'id': 'tmp-x', 'createdAt': 9999},
            {'id': 'b', 'createdAt': 2000},
          ]),
          1999);
    });

    test('merge updates in place, appends new, drops deleted', () {
      final visible = <Map<String, dynamic>>[
        {'id': 'a', 'createdAt': 1, 'plain': 'old', 'status': 'sent'},
        {'id': 'b', 'createdAt': 2, 'plain': 'keep'},
        {'id': 'gone', 'createdAt': 3, 'plain': 'x'},
      ];
      final merged = mergeChatDelta(visible, [
        {'id': 'a', 'createdAt': 1, 'status': 'read'},
        {'id': 'c', 'createdAt': 4, 'plain': 'new'},
      ], deletedIds: ['gone']);
      expect(merged.map((m) => m['id']).join(','), 'a,b,c');
      expect(merged[0]['status'], 'read');
      // Locally decrypted plain survives a delta row without one.
      expect(merged[0]['plain'], 'old');
    });

    test('read receipt only on first load or new incoming', () {
      expect(
          chatReadReceiptNeeded(
              firstLoad: true, lastReceiptCursor: 0, deltaRows: []),
          isTrue);
      expect(
          chatReadReceiptNeeded(
              firstLoad: false, lastReceiptCursor: 2000, deltaRows: []),
          isFalse);
      expect(
          chatReadReceiptNeeded(
              firstLoad: false,
              lastReceiptCursor: 2000,
              deltaRows: [
                {'id': 'a', 'createdAt': 3000, 'fromMe': true}
              ]),
          isFalse);
      expect(
          chatReadReceiptNeeded(
              firstLoad: false,
              lastReceiptCursor: 2000,
              deltaRows: [
                {'id': 'a', 'createdAt': 3000, 'fromMe': false}
              ]),
          isTrue);
    });

    test('only chat push kinds reload chat surfaces', () {
      expect(isChatPushKind('message'), isTrue);
      expect(isChatPushKind('group_message'), isTrue);
      expect(isChatPushKind(''), isTrue);
      expect(isChatPushKind('like'), isFalse);
      expect(isChatPushKind('friend_request'), isFalse);
    });
  });

  group('one shared connection', () {
    late int requests;
    setUp(() {
      requests = 0;
      ApiClient.instance.debugSetClient(MockClient((req) async {
        requests++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return http.Response(
            jsonEncode({'path': req.url.path, 'rows': [1]}), 200,
            headers: {'content-type': 'application/json'});
      }));
    });

    tearDown(() => ApiClient.instance.debugSetClient(http.Client()));

    test('concurrent identical GETs coalesce into one request',
        () async {
      final results = await Future.wait([
        ApiClient.instance.getJson('/api/chats/list'),
        ApiClient.instance.getJson('/api/chats/list'),
        ApiClient.instance.getJson('/api/chats/list'),
      ]);
      expect(requests, 1);
      // Each caller owns its copy: mutating one touches no other.
      (results[0]['rows'] as List).add(2);
      expect((results[1]['rows'] as List).length, 1);
    });

    test('different paths still fetch separately', () async {
      await Future.wait([
        ApiClient.instance.getJson('/api/friends'),
        ApiClient.instance.getJson('/api/discover'),
      ]);
      expect(requests, 2);
    });

    test('communities is cached and shared, force refetches',
        () async {
      await ApiClient.instance.communities();
      await ApiClient.instance.communities();
      expect(requests, 1);
      await ApiClient.instance.communities(force: true);
      expect(requests, 2);
    });
  });

  test('mark-read guard: empty and all-read send nothing', () {
    expect(hasUnreadNotifications([]), isFalse);
    expect(
        hasUnreadNotifications([
          {'id': '1', 'read': true}
        ]),
        isFalse);
    expect(
        hasUnreadNotifications([
          {'id': '1', 'read': true},
          {'id': '2', 'read': false}
        ]),
        isTrue);
  });

  test('incoming fallback poll only when push is unhealthy', () {
    expect(
        incomingFallbackPollNeeded(premium: true, pushHealthy: true),
        isFalse);
    expect(
        incomingFallbackPollNeeded(premium: true, pushHealthy: false),
        isTrue);
    expect(
        incomingFallbackPollNeeded(premium: false, pushHealthy: false),
        isFalse);
  });

  group('TrafficStats meter', () {
    test('session bytes handle reset and unsupported counters', () {
      expect(trafficSessionBytes(1000, 3500), 2500);
      expect(trafficSessionBytes(5000, 300), 300); // reboot reset
      expect(trafficSessionBytes(-1, 300), 0); // unsupported
      expect(trafficSessionBytes(100, -1), 0);
    });

    test('native total wins over category floor', () {
      final meter = MsDataMeter.instance..debugReset();
      meter.record('api', down: 100, up: 10);
      expect(meter.totalBytes, 110);
      meter.debugSeedNative(1000, 500, 1000 + 2048, 500 + 512);
      expect(meter.hasNativeTraffic, isTrue);
      expect(meter.totalDown, 2048);
      expect(meter.totalUp, 512);
      expect(meter.totalBytes, 2560);
      meter.debugReset();
    });
  });

  group('Data Saver default', () {
    test('unset means ON, explicit choice is kept', () async {
      SharedPreferences.setMockInitialValues({});
      await AppSettings.instance.restore();
      expect(AppSettings.instance.dataSaver, isTrue);
      SharedPreferences.setMockInitialValues({'data_saver': false});
      await AppSettings.instance.restore();
      expect(AppSettings.instance.dataSaver, isFalse);
      SharedPreferences.setMockInitialValues({'data_saver': true});
      await AppSettings.instance.restore();
      expect(AppSettings.instance.dataSaver, isTrue);
    });
  });

  testWidgets('lazy tabs: only Home built until a tab is tapped',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    shellTab.value = 0;
    await tester.pumpWidget(MaterialApp(
        home: HostShell(onSignedOut: () {})));
    await tester.pump();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(SchoolScreen), findsNothing);
    expect(find.byType(ChatsScreen), findsNothing);
    expect(find.byType(ProfileScreen), findsNothing);
    await tester.tap(find.text('Chats'));
    await tester.pump();
    expect(find.byType(ChatsScreen), findsOneWidget);
    expect(find.byType(ProfileScreen), findsNothing);
    await tester.tap(find.text('Profile'));
    await tester.pump();
    expect(find.byType(ProfileScreen), findsOneWidget);
  });
}
