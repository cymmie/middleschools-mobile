// Profile rectification: official buttons (Follow / Get Verified /
// Promote, never Add Friend), student Add Friend, friend Message +
// Block (Block / Block and Report), three-dots Copy profile link,
// current avatar everywhere via MsAvatar (video support, no stale
// initials while a real avatar loads, cache-bust by avatar URL).
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/profile/profile_screen.dart';
import 'package:middleschools/host/expo_icons.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/widgets.dart';
import 'package:middleschools/host/cached_image.dart';

// FilledButton.icon is a FilledButton subclass, so byType
// exact-type matching misses it; match by predicate.
Finder filledWithText(String text) => find.ancestor(
    of: find.text(text),
    matching: find.byWidgetPredicate((w) => w is FilledButton));
Finder outlinedWithText(String text) => find.ancestor(
    of: find.text(text),
    matching: find.byWidgetPredicate((w) => w is OutlinedButton));

Widget profile(Map<String, dynamic> u) => MaterialApp(
    home: UserProfileScreen(user: u, userId: '${u['id']}', name: '${u['name']}'));

void main() {
  // Profile load chains several API calls; answer them all
  // instantly with 404 so the screen settles on its known
  // user data instead of waiting on the test HttpClient.
  void mockApi() {
    ApiClient.instance.debugSetClient(MockClient((req) async =>
        http.Response(jsonEncode({'error': 'not found'}), 404,
            headers: {'content-type': 'application/json'})));
  }
  group('official actions', () {
    test('labels exactly like PWA, students have none', () {
      expect(msOfficialActionLabel('MiddleSchools'), 'Follow');
      expect(msOfficialActionLabel('MiddleSchools Premium'), 'Get Verified');
      expect(msOfficialActionLabel('Promote'), 'Promote');
      expect(msOfficialActionLabel('Nathan Adeyemi'), isNull);
      expect(isOfficialAccount('MiddleSchools'), isTrue);
      expect(isOfficialAccount('Zenas Ayansipe'), isFalse);
    });
    test('profile link is PWA /u/@first.last', () {
      expect(msProfileLink('Zenas Ayansipe'),
          'https://middleschools.pages.dev/u/@zenas.ayansipe');
      expect(msProfileLink('MiddleSchools Premium'),
          'https://middleschools.pages.dev/u/@middleschools.premium');
    });
  });

  group('avatar canonical URL (item 12)', () {
    test('one canonical URL everywhere, no variant parameters', () {
      // A replaced avatar arrives under a new storage key, so
      // no cache-bust parameter is needed; variant wishes only
      // made the same photo download again per surface.
      expect(
          msCacheBustedMediaUrl(
              'https://middleschools.pages.dev/media/avatar/u1-a.jpg?msw=96&msq=55&v=avatar'),
          'https://middleschools.pages.dev/media/avatar/u1-a.jpg');
      expect(
          msCacheBustedMediaUrl(
              'https://middleschools.pages.dev/media/avatar/u1-a.jpg'),
          'https://middleschools.pages.dev/media/avatar/u1-a.jpg');
    });
    test('external and signed URLs untouched', () {
      expect(msCacheBustedMediaUrl('https://cdn.example.com/x.jpg'),
          'https://cdn.example.com/x.jpg');
      const signed =
          'https://middleschools.pages.dev/media/a.jpg?signature=abc';
      expect(msCacheBustedMediaUrl(signed), signed);
      expect(msCacheBustedMediaUrl(''), '');
    });
    test('video avatar URLs stay video after cache-bust', () {
      final url = msCacheBustedMediaUrl(
          'https://middleschools.pages.dev/media/avatar/u1.mp4');
      expect(isVideoMediaUrl(url), isTrue);
    });
  });

  testWidgets('MsAvatar shows no initials while a real avatar loads',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      MsAvatar(name: 'Nathan Adeyemi',
          imageUrl: '/media/avatar/u1.jpg', radius: 24))));
    // First frame: picture not decoded yet, initials must not show.
    expect(find.text('NA'), findsNothing);
    expect(find.byType(MsCachedImage), findsOneWidget);
  });

  testWidgets('MsAvatar without avatar shows initials', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      MsAvatar(name: 'Nathan Adeyemi', imageUrl: '', radius: 24))));
    expect(find.text('NA'), findsOneWidget);
  });

  testWidgets('official MiddleSchools profile: Follow, never Add Friend',
      (tester) async {
    mockApi();
    await tester.pumpWidget(profile(
        {'id': 'off1', 'name': 'MiddleSchools', 'avatar': '', 'cover': ''}));
    for (var i = 0; i < 20; i++) { await tester.pump(const Duration(milliseconds: 10)); }
    expect(filledWithText('Follow'), findsOneWidget);
    expect(find.text('Add Friend'), findsNothing);
  });

  testWidgets('official Premium profile: Get Verified, never Add Friend',
      (tester) async {
    mockApi();
    await tester.pumpWidget(profile({'id': 'off2',
      'name': 'MiddleSchools Premium', 'avatar': '', 'cover': ''}));
    for (var i = 0; i < 20; i++) { await tester.pump(const Duration(milliseconds: 10)); }
    expect(filledWithText('Get Verified'), findsOneWidget);
    expect(find.text('Add Friend'), findsNothing);
  });

  testWidgets('official Promote profile: Promote, never Add Friend',
      (tester) async {
    mockApi();
    await tester.pumpWidget(profile(
        {'id': 'off3', 'name': 'Promote', 'avatar': '', 'cover': ''}));
    for (var i = 0; i < 20; i++) { await tester.pump(const Duration(milliseconds: 10)); }
    expect(filledWithText('Promote'), findsOneWidget);
    expect(find.text('Add Friend'), findsNothing);
  });

  testWidgets('student nonfriend profile: Add Friend', (tester) async {
    mockApi();
    await tester.pumpWidget(profile({'id': 'u7', 'name': 'Nathan Adeyemi',
      'avatar': '', 'cover': '', 'friendStatus': 'none'}));
    for (var i = 0; i < 20; i++) { await tester.pump(const Duration(milliseconds: 10)); }
    expect(filledWithText('Add Friend'), findsOneWidget);
  });

  testWidgets('friend profile: Message + Block, Block opens '
      'Block / Block and Report, three dots Copy profile link',
      (tester) async {
    mockApi();
    await tester.pumpWidget(profile({'id': 'u8', 'name': 'Mercy Ogunyinka',
      'avatar': '', 'cover': '', 'friendStatus': 'friends'}));
    for (var i = 0; i < 20; i++) { await tester.pump(const Duration(milliseconds: 10)); }
    expect(filledWithText('Message'), findsOneWidget);
    expect(outlinedWithText('Block'), findsOneWidget);
    expect(find.text('Add Friend'), findsNothing);

    await tester.tap(outlinedWithText('Block'));
    await tester.pumpAndSettle();
    expect(find.text('Block and Report'), findsOneWidget);
    // Sheet Block row plus the profile Block button behind it.
    expect(find.text('Block'), findsWidgets);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(ExpoIcons.more_horiz_rounded).last);
    await tester.pumpAndSettle();
    expect(find.text('Copy profile link'), findsOneWidget);
    // View/edit picture items are own-profile only.
    expect(find.text('Edit profile picture'), findsNothing);
    expect(find.text('View profile picture'), findsNothing);
  });

  group('profile media resolution', () {
    test('null avatar from a later endpoint never blanks a real one',
        () {
      final merged = mergeProfileUser(
        {'name': 'Zenas Ayansipe', 'avatar': '/media/a.mp4',
         'cover': '/media/c.jpg'},
        {'name': 'Zenas Ayansipe', 'avatar': null, 'cover': ''});
      expect(merged['avatar'], '/media/a.mp4');
      expect(merged['cover'], '/media/c.jpg');
      final replaced = mergeProfileUser(
        {'avatar': '/media/old.jpg'}, {'avatar': '/media/new.jpg'});
      expect(replaced['avatar'], '/media/new.jpg');
    });
    test('userMedia falls through empty avatar to avatar_key', () {
      final api = ApiClient.instance;
      expect(api.userMedia({'avatar': '', 'avatar_key': 'up/a.mp4'},
          'avatar'), '${ApiClient.base}/media/up/a.mp4');
      expect(api.userMedia({'avatar': null, 'cover_key': 'up/c.jpg'},
          'cover'), '${ApiClient.base}/media/up/c.jpg');
      expect(api.userMedia({'avatar': '/media/x.jpg'}, 'avatar'),
          '${ApiClient.base}/media/x.jpg');
      expect(api.userMedia({}, 'avatar'), '');
    });
  });
}
