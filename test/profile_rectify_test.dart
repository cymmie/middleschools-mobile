// Profile rectification: official buttons (Follow / Get Verified /
// Promote, never Add Friend), student Add Friend, friend Message +
// Block (Block / Block and Report), three-dots Copy profile link,
// current avatar everywhere via MsAvatar (video support, no stale
// initials while a real avatar loads, cache-bust by avatar URL).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/profile/profile_screen.dart';
import 'package:middleschools/host/expo_icons.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/widgets.dart';

Widget profile(Map<String, dynamic> u) => MaterialApp(
    home: UserProfileScreen(user: u, userId: '${u['id']}', name: '${u['name']}'));

void main() {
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

  group('avatar cache-bust by URL', () {
    test('own media gets a version derived from its URL', () {
      final a = msCacheBustedMediaUrl(
          'https://middleschools.pages.dev/media/avatar/u1-a.jpg');
      final b = msCacheBustedMediaUrl(
          'https://middleschools.pages.dev/media/avatar/u1-b.jpg');
      expect(a, contains('?v='));
      expect(a, isNot(b));
      // Same URL, same version: cache still hits.
      expect(
          msCacheBustedMediaUrl(
              'https://middleschools.pages.dev/media/avatar/u1-a.jpg'),
          a);
    });
    test('external, signed and already-versioned URLs untouched', () {
      expect(msCacheBustedMediaUrl('https://cdn.example.com/x.jpg'),
          'https://cdn.example.com/x.jpg');
      const signed =
          'https://middleschools.pages.dev/media/a.jpg?signature=abc';
      expect(msCacheBustedMediaUrl(signed), signed);
      const versioned = 'https://middleschools.pages.dev/media/a.jpg?v=9';
      expect(msCacheBustedMediaUrl(versioned), versioned);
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
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('MsAvatar without avatar shows initials', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      MsAvatar(name: 'Nathan Adeyemi', imageUrl: '', radius: 24))));
    expect(find.text('NA'), findsOneWidget);
  });

  testWidgets('official MiddleSchools profile: Follow, never Add Friend',
      (tester) async {
    await tester.pumpWidget(profile(
        {'id': 'off1', 'name': 'MiddleSchools', 'avatar': '', 'cover': ''}));
    await tester.pump();
    expect(find.widgetWithText(FilledButton, 'Follow'), findsOneWidget);
    expect(find.text('Add Friend'), findsNothing);
  });

  testWidgets('official Premium profile: Get Verified, never Add Friend',
      (tester) async {
    await tester.pumpWidget(profile({'id': 'off2',
      'name': 'MiddleSchools Premium', 'avatar': '', 'cover': ''}));
    await tester.pump();
    expect(find.widgetWithText(FilledButton, 'Get Verified'), findsOneWidget);
    expect(find.text('Add Friend'), findsNothing);
  });

  testWidgets('official Promote profile: Promote, never Add Friend',
      (tester) async {
    await tester.pumpWidget(profile(
        {'id': 'off3', 'name': 'Promote', 'avatar': '', 'cover': ''}));
    await tester.pump();
    expect(find.widgetWithText(FilledButton, 'Promote'), findsOneWidget);
    expect(find.text('Add Friend'), findsNothing);
  });

  testWidgets('student nonfriend profile: Add Friend', (tester) async {
    await tester.pumpWidget(profile({'id': 'u7', 'name': 'Nathan Adeyemi',
      'avatar': '', 'cover': '', 'friendStatus': 'none'}));
    await tester.pump();
    expect(find.widgetWithText(FilledButton, 'Add Friend'), findsOneWidget);
  });

  testWidgets('friend profile: Message + Block, Block opens '
      'Block / Block and Report, three dots Copy profile link',
      (tester) async {
    await tester.pumpWidget(profile({'id': 'u8', 'name': 'Mercy Ogunyinka',
      'avatar': '', 'cover': '', 'friendStatus': 'friends'}));
    await tester.pump();
    expect(find.widgetWithText(FilledButton, 'Message'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Block'), findsOneWidget);
    expect(find.text('Add Friend'), findsNothing);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Block'));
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
