// Correction 2: private club invitation Accept/Decline.
// Notification shows Accept/Decline (never only View),
// accepting opens the exact club; invited club detail shows
// Accept invitation/Decline, never Requested/private error.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/menu/menu_screens.dart';
import 'package:middleschools/features/notifications/notifications_screen.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/theme.dart';

http.Response jsonRes(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json'});

void main() {
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  var status = 'invited';
  final requests = <String>[];
  final bodies = <String>[];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    notificationsUnread.value = 0;
    shellTab.value = 0;
    status = 'invited';
    requests.clear();
    bodies.clear();
    ApiClient.instance.user = {
      'id': 'me',
      'name': 'Zenas Ayansipe',
      'school': 'Holiness Foundation College, Saki',
      'class_level': 'SS2',
      'premium': true,
    };
    ApiClient.instance.cookie = 'ms_session=test';
    ApiClient.instance.debugSetClient(MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      if (req.method == 'POST') bodies.add(req.body);
      switch (req.url.path) {
        case '/api/notifications':
          return jsonRes({
            'notifications': [
              {
                'id': 'n1',
                'kind': 'club_invite',
                'text': 'Nathan invited you to Volley Club',
                'clubId': 'volley',
                'clubInvite': true,
                'clubInviteStatus': status,
                'clubInviteActionable': status == 'invited',
                'read': false,
                'createdAt': nowMs,
                'actor': {'id': 'u-nathan', 'name': 'Nathan'},
              }
            ]
          });
        case '/api/notifications/read':
          return jsonRes({'ok': true});
        case '/api/clubs/volley':
          return jsonRes({
            'club': {
              'id': 'volley',
              'name': 'Volley Club',
              'description': 'only you know what you want',
              'visibility': 'private',
              'creator_id': 'u-nathan',
            },
            'posts': [],
            'members': [],
            'memberCount': 1,
            'myStatus': status,
            'myRole': 'member',
            'invited': status == 'invited',
          });
        case '/api/clubs/volley/invite/respond':
          final accept = req.body.contains('"accept":true');
          status = accept ? 'approved' : 'declined';
          return jsonRes({'ok': true, 'status': status});
        default:
          return jsonRes({'error': 'not found'}, 404);
      }
    }));
  });
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  test('club invite notification helpers', () {
    expect(notificationClubId({'clubId': 'volley'}), 'volley');
    expect(
        isClubInviteNotification({
          'kind': 'club_invite',
          'clubId': 'volley',
          'clubInviteActionable': true,
        }),
        isTrue);
    expect(
        isClubInviteNotification({
          'kind': 'club_invite',
          'clubId': 'volley',
          'clubInviteStatus': 'approved',
          'clubInviteActionable': false,
        }),
        isFalse);
    expect(
        msClubInviteState('u1', [
          {'user_id': 'u1', 'status': 'invited'}
        ]),
        'invited');
  });

  testWidgets('notification Accept opens exact private club', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: NotificationsScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Nathan invited you to Volley Club'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);
    expect(find.text('View'), findsNothing);

    await tester.tap(find.text('Accept'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(requests, contains('POST /api/clubs/volley/invite/respond'));
    expect(bodies.join(), contains('"accept":true'));
    expect(find.text('Volley Club'), findsWidgets);
    expect(find.text('Accept invitation'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('invited detail Decline leaves, never Requested', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => Scaffold(
                body: Center(
                    child: FilledButton(
                        onPressed: () => Navigator.push(
                            c,
                            MaterialPageRoute(
                                builder: (_) =>
                                    const ClubDetailScreen(clubId: 'volley'))),
                        child: const Text('open')))))));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Volley Club'), findsWidgets);
    expect(find.text('Accept invitation'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);
    expect(find.text('Requested'), findsNothing);
    expect(find.textContaining('private club. Members only'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('club-decline-invitation')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(bodies.join(), contains('"accept":false'));
    expect(find.text('open'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
