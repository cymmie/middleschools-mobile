// Correction 7 held batch: mobile Settings School
// verification matches the PWA section exactly. No network:
// fake shared client.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/settings/settings_screen.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/theme.dart';

http.Response jsonRes(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json'});

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    notificationsUnread.value = 0;
    shellTab.value = 0;
    ApiClient.instance.user = {
      'id': 'me',
      'name': 'Test Student',
      'school': 'Baptist High School, Saki',
      'class_level': 'SS2',
    };
    ApiClient.instance.cookie = 'ms_session=test';
  });
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester
        .pumpWidget(const MaterialApp(home: SchoolVerificationScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  test('Settings has School verification entry opening the screen', () {
    final source =
        File('lib/features/settings/settings_screen.dart').readAsStringSync();
    expect(source, contains("'School verification'"));
    expect(source, contains('const SchoolVerificationScreen()'));
    expect(source, contains("getJson('/api/school-verify/pending')"));
    expect(source, contains("postJson('/api/school-verify/request', {})"));
    // Placed after Privacy, before Notifications.
    expect(source.indexOf("'Privacy'"),
        lessThan(source.indexOf("'School verification'")));
    expect(source.indexOf("'School verification'"),
        lessThan(source.indexOf("'Notifications'")));
  });

  testWidgets('pending state text at 390x844', (tester) async {
    ApiClient.instance.debugSetClient(MockClient((req) async {
      expect(req.url.path, '/api/school-verify/pending');
      return jsonRes(
          {'pending': [], 'myStatus': 'pending', 'canVerify': false});
    }));
    await pumpScreen(tester);
    expect(
        find.text('Your school verification is pending - a teacher or '
            'class rep of your school will confirm you.'),
        findsOneWidget);
    expect(find.text('Request school verification'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('verified state text', (tester) async {
    ApiClient.instance.debugSetClient(MockClient((req) async =>
        jsonRes({'pending': [], 'myStatus': 'verified', 'canVerify': false})));
    await pumpScreen(tester);
    expect(find.text('School verified. Your school has confirmed you.'),
        findsOneWidget);
    expect(find.text('Request school verification'), findsNothing);
  });

  testWidgets('none state request posts, toasts and shows pending',
      (tester) async {
    final requests = <String>[];
    var status = 'none';
    ApiClient.instance.debugSetClient(MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      if (req.url.path == '/api/school-verify/request') {
        expect(jsonDecode(req.body), {});
        status = 'pending';
        return jsonRes({'ok': true});
      }
      return jsonRes({'pending': [], 'myStatus': status, 'canVerify': false});
    }));
    await pumpScreen(tester);
    expect(
        find.text('Confirm you truly belong to your school.'), findsOneWidget);
    await tester.tap(find.text('Request school verification'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(requests, contains('POST /api/school-verify/request'));
    expect(
        find.text('Verification requested. A teacher or class rep of your '
            'school will confirm you.'),
        findsOneWidget);
    expect(
        find.text('Your school verification is pending - a teacher or '
            'class rep of your school will confirm you.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('awaiting list renders, buttons hidden without canVerify',
      (tester) async {
    ApiClient.instance.debugSetClient(MockClient((req) async => jsonRes({
          'pending': [
            {
              'id': 'v1',
              'userId': 'u1',
              'name': 'Awaiting Student',
              'classLevel': 'SS1',
              'school': 'Baptist High School, Saki',
              'avatar': null,
            },
            {
              'id': 'v2',
              'userId': 'u2',
              'name': 'Zenas Ayansipe',
              'classLevel': 'SS3',
              'school': 'Baptist Medical Centre Secondary School, Saki',
              'avatar': null,
            },
          ],
          'myStatus': 'verified',
          'canVerify': false,
        })));
    await pumpScreen(tester);
    expect(find.text('Students awaiting verification'), findsOneWidget);
    expect(find.text('Awaiting Student'), findsOneWidget);
    expect(find.text('SS1 · Baptist High School'), findsOneWidget);
    expect(find.text('Admin · MiddleSchools'), findsOneWidget);
    expect(find.text('Verify'), findsNothing);
    expect(find.text('Reject'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Verify and Reject work when canVerify', (tester) async {
    final requests = <String>[];
    var pending = <Map<String, dynamic>>[
      {
        'id': 'v1',
        'userId': 'u1',
        'name': 'First Student',
        'classLevel': 'SS1',
        'school': 'Baptist High School, Saki',
        'avatar': null,
      },
      {
        'id': 'v2',
        'userId': 'u2',
        'name': 'Second Student',
        'classLevel': 'JSS3',
        'school': 'Holiness Foundation College, Saki',
        'avatar': null,
      },
    ];
    ApiClient.instance.debugSetClient(MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      if (req.url.path.startsWith('/api/school-verify/v')) {
        expect(jsonDecode(req.body), {});
        final id = req.url.pathSegments[2];
        pending = pending.where((p) => p['id'] != id).toList();
        return jsonRes({'ok': true});
      }
      return jsonRes(
          {'pending': pending, 'myStatus': 'verified', 'canVerify': true});
    }));
    await pumpScreen(tester);
    expect(find.text('Verify'), findsNWidgets(2));
    expect(find.text('Reject'), findsNWidgets(2));

    await tester.tap(find.text('Verify').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(requests, contains('POST /api/school-verify/v1/approve'));
    expect(find.text('Student verified.'), findsOneWidget);
    expect(find.text('First Student'), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.text('Reject'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 1));
    expect(requests, contains('POST /api/school-verify/v2/reject'));
    expect(find.text('Request rejected.'), findsOneWidget);
    expect(find.text('Students awaiting verification'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('load failure shows error with retry, never empty state',
      (tester) async {
    var fail = true;
    ApiClient.instance.debugSetClient(MockClient((req) async {
      if (fail) return jsonRes({'error': 'Network unavailable'}, 503);
      return jsonRes(
          {'pending': [], 'myStatus': 'pending', 'canVerify': false});
    }));
    await pumpScreen(tester);
    expect(find.textContaining('Network unavailable'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Confirm you truly belong to your school.'), findsNothing);
    fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
        find.text('Your school verification is pending - a teacher or '
            'class rep of your school will confirm you.'),
        findsOneWidget);
  });
}
