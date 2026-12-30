// Correction 5 held batch: mobile Settings Privacy carries
// the full PWA Privacy contents plus Blocked students with
// unblock. No network: fake shared client.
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
      'name': 'Zenas Ayansipe',
      'school': 'Holiness Foundation College, Saki',
      'class_level': 'SS2',
    };
    ApiClient.instance.cookie = 'ms_session=test';
  });
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  test('Settings Privacy opens PrivacyScreen, Safety stays separate', () {
    final source =
        File('lib/features/settings/settings_screen.dart').readAsStringSync();
    expect(source, contains("'Privacy'"));
    expect(source, contains('Control who can find you and reach you'));
    expect(source, contains('const PrivacyScreen()'));
    expect(source, contains("'Safety Centre'"));
    expect(source, contains('Report, block & safety tools'));
    expect(source, contains('class PrivacyScreen extends StatefulWidget'));
    expect(source, contains("getJson('/api/settings/privacy')"));
    expect(source, contains("postJson('/api/settings/privacy', next)"));
    expect(source, contains("getJson('/api/blocks')"));
    expect(source, contains("deleteJson('/api/block/\$id')"));
  });

  testWidgets('full PWA privacy contents and blocked unblock flow',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final requests = <String>[];
    final bodies = <Map<String, dynamic>>[];
    var privacy = <String, dynamic>{
      'discoverable': true,
      'friendRequests': false,
      'profilePublic': true,
      'typing': true,
      'friendsVisibility': 'friends',
    };
    ApiClient.instance.debugSetClient(MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      switch (req.url.path) {
        case '/api/settings/privacy':
          if (req.method == 'POST') {
            privacy = Map<String, dynamic>.from(jsonDecode(req.body) as Map);
            bodies.add(privacy);
          }
          return jsonRes({'privacy': privacy});
        case '/api/blocks':
          return jsonRes({
            'blocked': [
              {
                'id': 'u-blocked',
                'name': 'Blocked Student',
                'classLevel': 'SS1',
                'school': 'Baptist High School, Saki',
                'avatar': null,
              }
            ]
          });
        case '/api/block/u-blocked':
          expect(req.method, 'DELETE');
          return jsonRes({'blocked': false});
        default:
          return jsonRes({'error': 'not found'}, 404);
      }
    }));

    await tester.pumpWidget(const MaterialApp(home: PrivacyScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Blocked students'), findsOneWidget);
    expect(find.text('Blocked Student'), findsOneWidget);
    expect(find.text('SS1 · Baptist High School'), findsOneWidget);
    expect(find.text('Unblock'), findsOneWidget);
    expect(find.text('Privacy'), findsWidgets);
    expect(
        find.text('Control who can find you and reach you. '
            'More privacy controls are coming.'),
        findsOneWidget);
    expect(find.text('Appear in suggested friends'), findsOneWidget);
    expect(find.text('Students from other schools can discover you in Friends'),
        findsOneWidget);
    expect(find.text('Allow friend requests'), findsOneWidget);
    expect(find.text('Other students can send you friend requests'),
        findsOneWidget);
    expect(find.text('Public profile'), findsOneWidget);
    expect(
        find.text('Anyone can view your profile and timeline'), findsOneWidget);
    expect(find.text('Typing indicators'), findsOneWidget);
    expect(find.text('Show when you are typing in chats'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Who can see my friends'), 250);
    expect(find.text('Who can see my friends'), findsOneWidget);
    expect(find.text('Choose who can view your friend list on your profile'),
        findsOneWidget);
    expect(find.text('Everybody'), findsOneWidget);
    expect(find.text('Friends only'), findsOneWidget);
    expect(find.text('Only me'), findsOneWidget);
    expect(requests, contains('GET /api/settings/privacy'));
    expect(requests, contains('GET /api/blocks'));

    // Exact gold switch from Zenas's PWA screenshot: 50x29
    // gold gradient pill below the label, white thumb right
    // when on; off switch is plain #cbd5e1, thumb left. No
    // green Material Switch remains in Privacy.
    expect(find.byType(Switch), findsNothing);
    final onSwitch = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('privacy-switch-typing')));
    expect(tester.getSize(find.byKey(const ValueKey('privacy-switch-typing'))),
        const Size(50, 29));
    final onDecoration = onSwitch.decoration! as BoxDecoration;
    final gradient = onDecoration.gradient! as LinearGradient;
    expect(gradient.colors, const [
      Color(0xFFA87400),
      Color(0xFFF6C453),
      Color(0xFFD4A017),
    ]);
    expect(gradient.stops, const [0.0, 0.55, 1.0]);
    expect(
        tester
            .getTopLeft(find.byKey(const ValueKey('privacy-switch-typing')))
            .dy,
        greaterThan(tester.getBottomLeft(find.text('Typing indicators')).dy));
    final offSwitch = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('privacy-switch-friendRequests')));
    final offDecoration = offSwitch.decoration! as BoxDecoration;
    expect(offDecoration.gradient, isNull);
    expect(offDecoration.color, const Color(0xFFCBD5E1));

    // Toggle typing off: the whole privacy object posts, so
    // the other PWA settings are never wiped by one switch.
    await tester
        .ensureVisible(find.byKey(const ValueKey('privacy-switch-typing')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('privacy-switch-typing')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(bodies.last['typing'], isFalse);
    expect(bodies.last['friendRequests'], isFalse);
    expect(bodies.last['friendsVisibility'], 'friends');
    expect(find.text('Privacy updated.'), findsOneWidget);

    // Friends visibility posts its exact PWA value.
    await tester.scrollUntilVisible(find.text('Only me'), 250);
    await tester.tap(find.text('Only me'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(bodies.last['friendsVisibility'], 'onlyme');
    expect(find.text('Friends visibility saved.'), findsOneWidget);

    // Unblock asks the PWA confirmation first, then deletes
    // and the student leaves the blocked list.
    await tester.pump(const Duration(seconds: 5));
    await tester.scrollUntilVisible(find.text('Blocked Student'), -400);
    await tester.pump();
    await tester.tap(find.text('Unblock'));
    await tester.pumpAndSettle();
    expect(find.text('Unblock this student?'), findsOneWidget);
    expect(
        find.text('They will be able to see your profile and send you a '
            'friend request again.'),
        findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Unblock'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(requests, contains('DELETE /api/block/u-blocked'));
    expect(find.text('Blocked Student'), findsNothing);
    expect(
        find.text('You have not blocked anyone. Block a friend from their '
            'profile if you need distance.'),
        findsOneWidget);
    expect(find.text('Unblocked.'), findsOneWidget);
  });

  testWidgets('empty blocked list and load failure are not confused',
      (tester) async {
    ApiClient.instance.debugSetClient(MockClient((req) async {
      if (req.url.path == '/api/blocks') {
        return jsonRes({'error': 'Network unavailable'}, 503);
      }
      return jsonRes({
        'privacy': {
          'discoverable': true,
          'friendRequests': true,
          'profilePublic': true,
          'typing': true,
          'friendsVisibility': 'everybody',
        }
      });
    }));
    await tester.pumpWidget(const MaterialApp(home: PrivacyScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Network unavailable'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.textContaining('You have not blocked anyone'), findsNothing);
    expect(find.text('Appear in suggested friends'), findsOneWidget);
  });
}
