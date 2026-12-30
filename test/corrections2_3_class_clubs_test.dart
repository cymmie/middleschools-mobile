// Correction 2: Class section is different from My Classes.
// Class is the community feed, My Classes is your class plus
// the whole week's timetable. Correction 3: Clubs open to
// posts and members, create, back, correct artwork, truthful
// join, leave and withdraw. No network: fake shared client.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/class/timetable.dart';
import 'package:middleschools/features/menu/menu_screens.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/expo_icons.dart';
import 'package:middleschools/host/theme.dart';

String read(String path) => File(path).readAsStringSync();

http.Response jsonRes(Object body, [int status = 200]) => http.Response(
    jsonEncode(body), status,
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

  group('correction 2 timetable helpers', () {
    test('Lagos today, weekend has no timetable day', () {
      // 2026-12-29 23:30 UTC is 2026-12-30 00:30 in Lagos,
      // a Wednesday.
      expect(msLagosTimetableToday(DateTime.utc(2026, 12, 29, 23, 30)),
          'Wednesday');
      // 2026-12-26 is a Saturday in Lagos.
      expect(msLagosTimetableToday(DateTime.utc(2026, 12, 26, 10)),
          isNull);
      expect(timetableDays,
          ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday']);
    });

    test('Class feed carries no timetable, My Classes owns it', () {
      final feed = read('lib/features/feed/feed_screen.dart');
      expect(feed, isNot(contains('timetableCard')));
      expect(feed, isNot(contains('/api/class/timetable')));
      expect(feed, isNot(contains('editTimetableDay')));
      final menu = read('lib/features/menu/menu_screens.dart');
      expect(menu, contains('MsTimetableWeek'));
      expect(menu, contains('Open my class community'));
      expect(menu, contains("getJson('/api/class/timetable')"));
      final klass = read('lib/features/class/class_screen.dart');
      expect(klass, contains('different from'));
      expect(klass, contains('My Classes'));
    });
  });

  testWidgets('correction 2 My Classes whole week, not community rows',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final requests = <String>[];
    ApiClient.instance.debugSetClient(MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      if (req.url.path == '/api/communities') {
        return jsonRes({
          'school': {'name': 'Holiness Foundation College, Saki', 'memberCount': 300},
          'class': {
            'name': 'SS2',
            'memberCount': 42,
            'rep': {'id': 'me', 'name': 'Zenas Ayansipe'}
          },
        });
      }
      if (req.url.path == '/api/class/timetable') {
        return jsonRes({
          'timetable': [
            {'day': 'Monday', 'period': '1', 'subject': 'Mathematics', 'teacher': 'Mr A'},
            {'day': 'Monday', 'period': '2', 'subject': 'English', 'teacher': 'Mrs B'},
            {'day': 'Wednesday', 'period': '1', 'subject': 'Biology', 'teacher': 'Mr C'},
            {'day': 'Friday', 'period': '1', 'subject': 'Physics', 'teacher': 'Mr D'},
          ]
        });
      }
      return jsonRes({'error': 'not found'}, 404);
    }));
    await tester.pumpWidget(const MaterialApp(home: MyClassesScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('My Classes'), findsOneWidget);
    expect(find.textContaining('You are in SS2 at'), findsOneWidget);
    expect(find.textContaining('Class rep: Zenas Ayansipe'), findsOneWidget);
    expect(find.text('Your class'), findsOneWidget);
    expect(find.text('Classmates'), findsOneWidget);
    expect(find.text('Lessons / week'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('Monday'), findsOneWidget);
    expect(find.text('Mathematics'), findsOneWidget);
    // Rep sees Add/Edit; empty Tuesday gets Add.
    expect(find.text('Edit'), findsWidgets);
    expect(find.text('Add'), findsWidgets);
    // Not the old mixed-up community rows, not the Class feed.
    expect(find.text('School community'), findsNothing);
    expect(find.text('Class community'), findsNothing);
    expect(find.text('Class Posts'), findsNothing);
    await tester.scrollUntilVisible(find.text('Friday'), 300);
    await tester.pump();
    expect(find.text('Friday'), findsOneWidget);
    expect(find.text('Physics'), findsOneWidget);
    await tester.scrollUntilVisible(
        find.text('Open my class community'), 300);
    expect(find.text('Open my class community'), findsOneWidget);
    expect(requests, contains('GET /api/communities'));
    expect(requests, contains('GET /api/class/timetable'));
  });

  group('correction 3 club helpers', () {
    test('categories exact for the official clubs', () {
      expect(msClubCategory('Science Club'), 'Academic');
      expect(msClubCategory('Coding Club'), 'Academic');
      expect(msClubCategory('JAMB, WAEC, NECO'), 'Academic');
      expect(msClubCategory('Football Club'), 'Sports');
      expect(msClubCategory('Art Club'), 'Arts');
      expect(msClubCategory('Drama Club'), 'Arts');
      expect(msClubCategory('Music Club'), 'Music');
      expect(msClubCategory('Choir'), 'Music');
    });

    test('no borrowed artwork for coding, art, music, exam club', () {
      expect(msClubLocalArt('Coding Club'), isNull);
      expect(msClubLocalArt('Art Club'), isNull);
      expect(msClubLocalArt('Music Club'), isNull);
      expect(msClubLocalArt('JAMB, WAEC, NECO'), isNull);
      expect(msClubLocalArt('Choir'), 'assets/art/club-choir.png');
      expect(msClubLocalArt('JETS Club'), 'assets/art/club-jets.png');
      expect(msClubLocalArt('Science Club'), 'assets/art/club-science.png');
    });

    test('server artwork wins, join wording is truthful', () {
      expect(
          msClubArtworkUrl({'name': 'Coding Club', 'cover_url': '/clubs/coding.jpg'}),
          'https://middleschools.pages.dev/clubs/coding.jpg');
      expect(msClubArtworkUrl({'name': 'Coding Club'}), '');
      expect(msClubJoinMessage('approved'), 'Welcome to the club!');
      expect(msClubJoinMessage('pending'),
          'Request sent for admin review.');
    });

    test('source wires open, create, back, leave, honest count', () {
      final menu = read('lib/features/menu/menu_screens.dart');
      expect(menu, contains('class ClubDetailScreen'));
      expect(menu, contains('Create club / society'));
      expect(menu, contains('across MiddleSchools'));
      expect(menu, isNot(contains('at your school')));
      expect(menu, contains('/leave'));
      expect(menu, contains('Withdraw'));
      expect(menu, contains('Join requests'));
      expect(menu, contains('/api/club-posts/'));
      final search = read('lib/features/search/search_screen.dart');
      expect(search, contains('ClubDetailScreen('));
    });
  });

  testWidgets('correction 3 clubs list, open, join truthfully, leave',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final requests = <String>[];
    var codingStatus = '';
    var scienceStatus = 'approved';
    List<Map<String, dynamic>> clubRows() => [
          {
            'id': 'c1', 'name': 'Science Club', 'official': 1,
            'description': 'Experiments', 'members': 128,
            'my_status': scienceStatus, 'visibility': 'public',
          },
          {
            'id': 'c2', 'name': 'Coding Club', 'official': 1,
            'description': 'Learn coding', 'members': 40,
            'my_status': codingStatus, 'visibility': 'public',
          },
          {
            'id': 'c3', 'name': 'Art Club', 'official': 1,
            'description': 'Drawing', 'members': 20,
            'my_status': 'pending', 'visibility': 'public',
          },
        ];
    ApiClient.instance.debugSetClient(MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      switch (req.url.path) {
        case '/api/clubs':
          return jsonRes({'clubs': clubRows()});
        case '/api/clubs/c1':
          return jsonRes({
            'club': clubRows()[0],
            'posts': [
              {
                'id': 'p1', 'user_id': 'u1', 'name': 'Nathan',
                'school': 'Holiness Foundation College, Saki',
                'class_level': 'SS2', 'text': 'Science fair on Friday',
                'likes': 3, 'liked': 0, 'comments': 1, 'saved': 0,
                'created_at': DateTime.now().millisecondsSinceEpoch,
              }
            ],
            'members': [
              {
                'user_id': 'me', 'name': 'Zenas Ayansipe',
                'status': 'approved', 'role': 'member',
                'school': 'Holiness Foundation College, Saki',
                'class_level': 'SS2', 'relation': 'You',
              },
              {
                'user_id': 'u1', 'name': 'Nathan',
                'status': 'approved', 'role': 'member',
                'school': 'Holiness Foundation College, Saki',
                'class_level': 'SS2', 'relation': 'Classmate',
              },
            ],
            'memberCount': 128,
            'myStatus': 'approved',
            'myRole': 'member',
          });
        case '/api/clubs/c2/join':
          codingStatus = 'approved';
          return jsonRes({'status': 'approved'});
        case '/api/clubs/c1/leave':
          scienceStatus = '';
          return jsonRes({'ok': true});
        default:
          return jsonRes({'error': 'not found'}, 404);
      }
    }));
    await tester.pumpWidget(const MaterialApp(home: ClubsScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Clubs and Societies'), findsOneWidget);
    expect(find.textContaining('across MiddleSchools'), findsOneWidget);
    expect(find.textContaining('at your school'), findsNothing);
    expect(find.text('Create club / society'), findsOneWidget);
    expect(find.text('Science Club'), findsOneWidget);
    expect(find.text('Coding Club'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Leave'), findsOneWidget);
    expect(find.text('Join'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Withdraw'), findsOneWidget);

    // Tapping the club opens that club: posts and members.
    await tester.tap(find.text('Science Club'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Members (128)'), findsOneWidget);
    expect(find.text('Science fair on Friday'), findsOneWidget);
    expect(find.text('Club posts'), findsOneWidget);
    expect(find.textContaining('Share with Science Club'), findsOneWidget);
    expect(find.text('Leave club'), findsOneWidget);
    expect(requests, contains('GET /api/clubs/c1'));

    // Back returns to the list.
    await tester.tap(find.byIcon(ExpoIcons.arrow_back_ios_new).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Create club / society'), findsOneWidget);

    // Official join approves instantly and says so.
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Join'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Join'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Welcome to the club!'), findsOneWidget);
    expect(requests, contains('POST /api/clubs/c2/join'));
    await tester.pump(const Duration(seconds: 5));

    // Leave asks first, then leaves.
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Leave').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Leave Science Club?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Leave'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(requests, contains('POST /api/clubs/c1/leave'));
    expect(find.textContaining('You left Science Club'), findsOneWidget);
  });

  testWidgets('correction 3 create club, then post inside it',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final requests = <String>[];
    final bodies = <String>[];
    var created = false;
    var posted = false;
    ApiClient.instance.debugSetClient(MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      if (req.method == 'POST') bodies.add(req.body);
      switch (req.url.path) {
        case '/api/clubs':
          if (req.method == 'POST') {
            created = true;
            return jsonRes({'id': 'c9'}, 201);
          }
          return jsonRes({
            'clubs': created
                ? [
                    {
                      'id': 'c9', 'name': 'Chess Club', 'official': 0,
                      'description': 'Boards and brains', 'members': 1,
                      'my_status': 'approved', 'my_role': 'admin',
                      'creator_id': 'me', 'visibility': 'public',
                    }
                  ]
                : []
          });
        case '/api/clubs/c9':
          return jsonRes({
            'club': {
              'id': 'c9', 'name': 'Chess Club', 'official': 0,
              'description': 'Boards and brains',
              'creator_id': 'me', 'visibility': 'public',
            },
            'posts': posted
                ? [
                    {
                      'id': 'p9', 'user_id': 'me',
                      'name': 'Zenas Ayansipe', 'text': 'First chess meet',
                      'likes': 0, 'liked': 0, 'comments': 0, 'saved': 0,
                      'created_at': DateTime.now().millisecondsSinceEpoch,
                    }
                  ]
                : [],
            'members': [
              {
                'user_id': 'me', 'name': 'Zenas Ayansipe',
                'status': 'approved', 'role': 'admin', 'relation': 'You',
              }
            ],
            'memberCount': 1,
            'myStatus': 'approved',
            'myRole': 'admin',
          });
        case '/api/clubs/c9/posts':
          posted = true;
          return jsonRes({'id': 'p9'}, 201);
        default:
          return jsonRes({'error': 'not found'}, 404);
      }
    }));
    await tester.pumpWidget(const MaterialApp(home: ClubsScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Create club / society'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
        find.widgetWithText(TextField, 'Club / society name'), 'Chess Club');
    await tester.enterText(
        find.widgetWithText(TextField, 'Short description'),
        'Boards and brains');
    await tester.tap(find.widgetWithText(FilledButton, 'Create club'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(requests, contains('POST /api/clubs'));
    expect(bodies.join(), contains('Chess Club'));
    expect(bodies.join(), contains('public'));
    // Creator lands inside the new club as admin, no Leave.
    expect(find.text('Members (1)'), findsOneWidget);
    expect(find.text('Leave club'), findsNothing);
    expect(find.textContaining('Share with Chess Club'), findsOneWidget);

    await tester.enterText(
        find.byType(TextField).last, 'First chess meet');
    await tester.tap(find.widgetWithText(FilledButton, 'Post'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(requests, contains('POST /api/clubs/c9/posts'));
    expect(find.text('First chess meet'), findsOneWidget);
  });

  testWidgets('clubs and My Classes fit a 390x844 phone', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ApiClient.instance.debugSetClient(MockClient((req) async {
      switch (req.url.path) {
        case '/api/clubs':
          return jsonRes({
            'clubs': [
              {
                'id': 'c1', 'name': 'Science Club', 'official': 1,
                'description': 'Experiments', 'members': 128,
                'my_status': 'approved', 'visibility': 'public',
              },
              {
                'id': 'c2', 'name': 'JAMB, WAEC, NECO', 'official': 1,
                'description': 'Exam prep', 'members': 40,
                'my_status': '', 'visibility': 'public',
              },
            ]
          });
        case '/api/communities':
          return jsonRes({
            'school': {'name': 'Holiness', 'memberCount': 300},
            'class': {
              'name': 'SS2', 'memberCount': 42,
              'rep': {'id': 'me', 'name': 'Zenas Ayansipe'}
            },
          });
        case '/api/class/timetable':
          return jsonRes({
            'timetable': [
              {
                'day': 'Monday', 'period': '8:00',
                'subject': 'Mathematics', 'teacher': 'Mr Adebayo'
              },
            ]
          });
        default:
          return jsonRes({'error': 'not found'}, 404);
      }
    }));
    await tester.pumpWidget(const MaterialApp(home: ClubsScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('Science Club'), findsOneWidget);
    await tester.pumpWidget(const MaterialApp(home: MyClassesScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
        find.text('Open my class community'), 300);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
