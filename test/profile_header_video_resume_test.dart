import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/profile/profile_screen.dart';
import 'package:middleschools/host/video_playback.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Correction 2 profile header lines', () {
    testWidgets(
        'name, school, class, city/state each on its own line',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(18),
            child: MsProfileHeaderLines(
              name: 'Nathan',
              badge: true,
              school: 'Holiness Foundation College, Saki',
              klass: 'SSS 2',
            ),
          ),
        ),
      ));
      final name = tester.getTopLeft(find.text('Nathan')).dy;
      final school = tester
          .getTopLeft(find.text('Holiness Foundation College, Saki'))
          .dy;
      final klass = tester.getTopLeft(find.text('SSS 2')).dy;
      final city = tester.getTopLeft(find.text('Saki, Oyo State')).dy;
      expect(name < school, isTrue);
      expect(school < klass, isTrue);
      expect(klass < city, isTrue);
      // The old combined school-and-class line is gone.
      expect(find.textContaining('\u2022'), findsNothing);
      expect(find.textContaining('SSS 2', findRichText: true),
          findsOneWidget);
    });

    testWidgets('long school name gets the full line, no overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(18),
            child: MsProfileHeaderLines(
              name: 'Zenas Ayansipe',
              badge: true,
              pink: true,
              admin: true,
              school:
                  'A Very Long Secondary School Name That Needs '
                  'The Whole Line To Itself, Saki',
              klass: 'SSS 3',
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      // Badge and Admin pill survive beside the name.
      expect(find.text('Admin'), findsOneWidget);
      final schoolDy = tester
          .getTopLeft(find.textContaining('A Very Long'))
          .dy;
      final klassDy = tester.getTopLeft(find.text('SSS 3')).dy;
      expect(schoolDy < klassDy, isTrue);
    });

    testWidgets('empty school and class drop only their lines',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: MsProfileHeaderLines(name: 'MiddleSchools'),
        ),
      ));
      expect(find.text('MiddleSchools'), findsOneWidget);
      expect(find.text('Saki, Oyo State'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('both profile surfaces use the shared header lines', () {
      final src = File('lib/features/profile/profile_screen.dart')
          .readAsStringSync();
      expect('MsProfileHeaderLines('.allMatches(src).length,
          greaterThanOrEqualTo(3)); // definition plus two uses
      expect(src.contains("school:'\${u['school'] ?? ''}'"), isTrue);
      expect(src.contains('klass:klass'), isTrue);
      // Crown, stats and buttons untouched by the split.
      expect(src.contains('profile-premium-crown.png'), isTrue);
      expect(src.contains("'Friends'"), isTrue);
      expect(src.contains("'Edit Bio'"), isTrue);
    });
  });

  group('Correction 4 video resume identity and rules', () {
    test('explicit post identity wins, url canonicalised otherwise',
        () {
      expect(
          msVideoResumeIdentity(
              resumeId: 'post:42',
              url: 'https://middleschools.pages.dev/media/a.mp4'),
          'post:42');
      final a = msVideoResumeIdentity(
          url: 'https://middleschools.pages.dev/media/a.mp4'
              '?v=low&msv=360');
      final b = msVideoResumeIdentity(
          url: 'https://middleschools.pages.dev/media/a.mp4'
              '?msv=720');
      expect(a, b);
      expect(a, contains('/media/a.mp4'));
      expect(msVideoResumeIdentity(url: ''), '');
    });

    test('key is per account and empty when signed out', () {
      final a = msVideoResumeKey(
          accountId: 'student-a', identity: 'post:42');
      final b = msVideoResumeKey(
          accountId: 'student-b', identity: 'post:42');
      expect(a, isNotEmpty);
      expect(a, isNot(b));
      expect(
          msVideoResumeKey(accountId: '', identity: 'post:42'), '');
      expect(
          msVideoResumeKey(accountId: 'student-a', identity: ''), '');
      // No raw account id or identity in the stored key.
      expect(a.contains('student-a'), isFalse);
      expect(a.contains('post:42'), isFalse);
    });

    test('resume target: mid resumes, start and end restart', () {
      const dur = Duration(minutes: 2);
      expect(
          msVideoResumeTarget(
              saved: const Duration(seconds: 45), duration: dur),
          const Duration(seconds: 45));
      expect(
          msVideoResumeTarget(
              saved: const Duration(seconds: 1), duration: dur),
          isNull);
      expect(
          msVideoResumeTarget(
              saved: const Duration(seconds: 118), duration: dur),
          isNull);
      expect(
          msVideoResumeTarget(
              saved: const Duration(seconds: 130), duration: dur),
          isNull);
      // 95 percent of a long video counts as finished.
      expect(
          msVideoResumeTarget(
              saved: const Duration(minutes: 19),
              duration: const Duration(minutes: 20)),
          isNull);
      expect(
          msVideoResumeNearEnd(
              const Duration(seconds: 10), Duration.zero),
          isFalse);
    });
  });

  group('Correction 4 resume store', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      MsVideoResumeStore.debugResetThrottle();
    });

    test('saves and restores for the same student only', () async {
      await MsVideoResumeStore.remember(
          accountId: 'student-a',
          identity: 'post:42',
          position: const Duration(seconds: 45),
          duration: const Duration(minutes: 2),
          force: true);
      expect(
          await MsVideoResumeStore.restore(
              accountId: 'student-a',
              identity: 'post:42',
              duration: const Duration(minutes: 2)),
          const Duration(seconds: 45));
      // Another student on the same phone sees nothing.
      expect(
          await MsVideoResumeStore.restore(
              accountId: 'student-b',
              identity: 'post:42',
              duration: const Duration(minutes: 2)),
          isNull);
      // Signed out: nothing saved, nothing restored.
      await MsVideoResumeStore.remember(
          accountId: '',
          identity: 'post:42',
          position: const Duration(seconds: 50),
          duration: const Duration(minutes: 2),
          force: true);
      expect(
          await MsVideoResumeStore.restore(
              accountId: '',
              identity: 'post:42',
              duration: const Duration(minutes: 2)),
          isNull);
    });

    test('near the end clears the saved place', () async {
      await MsVideoResumeStore.remember(
          accountId: 'student-a',
          identity: 'post:42',
          position: const Duration(seconds: 45),
          duration: const Duration(minutes: 2),
          force: true);
      await MsVideoResumeStore.remember(
          accountId: 'student-a',
          identity: 'post:42',
          position: const Duration(seconds: 119),
          duration: const Duration(minutes: 2),
          force: true);
      expect(
          await MsVideoResumeStore.restore(
              accountId: 'student-a',
              identity: 'post:42',
              duration: const Duration(minutes: 2)),
          isNull);
    });

    test('tick saves are throttled, forced saves are not', () async {
      await MsVideoResumeStore.remember(
          accountId: 'student-a',
          identity: 'post:42',
          position: const Duration(seconds: 10),
          duration: const Duration(minutes: 2));
      await MsVideoResumeStore.remember(
          accountId: 'student-a',
          identity: 'post:42',
          position: const Duration(seconds: 11),
          duration: const Duration(minutes: 2));
      expect(
          await MsVideoResumeStore.restore(
              accountId: 'student-a',
              identity: 'post:42',
              duration: const Duration(minutes: 2)),
          const Duration(seconds: 10));
      await MsVideoResumeStore.remember(
          accountId: 'student-a',
          identity: 'post:42',
          position: const Duration(seconds: 11),
          duration: const Duration(minutes: 2),
          force: true);
      expect(
          await MsVideoResumeStore.restore(
              accountId: 'student-a',
              identity: 'post:42',
              duration: const Duration(minutes: 2)),
          const Duration(seconds: 11));
    });

    test('saved places per student are capped', () async {
      for (var i = 0; i < kVideoResumeMaxEntriesPerAccount + 5; i++) {
        await MsVideoResumeStore.remember(
            accountId: 'student-a',
            identity: 'post:$i',
            position: const Duration(seconds: 30),
            duration: const Duration(minutes: 2),
            force: true);
      }
      final prefs = await SharedPreferences.getInstance();
      final mine = prefs
          .getKeys()
          .where((k) => k.startsWith('ms_video_resume_v1:'))
          .length;
      expect(mine, kVideoResumeMaxEntriesPerAccount);
    });
  });

  group('Correction 4 surface wiring', () {
    String read(String path) => File(path).readAsStringSync();

    test('post, fullscreen player and chat all resume', () {
      final post = read('lib/features/post/post_card.dart');
      final widgets = read('lib/host/widgets.dart');
      final chats = read('lib/features/chats/chats_screen.dart');
      for (final src in [post, widgets, chats]) {
        expect(src.contains('MsVideoResumeStore.restore'), isTrue);
        expect(src.contains('MsVideoResumeStore.remember'), isTrue);
        expect(src.contains('seekTo(resumeAt)'), isTrue);
        // Account captured at load, never read at dispose.
        expect(src.contains('_resumeAccount=ApiClient.instance.myId'),
            isTrue);
      }
      // Post identity, club post identity, chat media key.
      expect(post.contains("resumeId:id.isEmpty?'':'post:\$id'"),
          isTrue);
      expect(read('lib/features/menu/menu_screens.dart')
          .contains("resumeId: 'club-post:\$id'"), isTrue);
      expect(chats.contains("'chat-media:\${widget.payload.mediaKey}'"),
          isTrue);
      // Fullscreen carries the same identity both ways.
      expect(post.contains('resumeId:_identity'), isTrue);
      expect(widgets.contains('resumeId:_identity'), isTrue);
      expect(widgets.contains('resumeId:resumeId'), isTrue);
    });

    test('Data Saver poster/tap and autoplay rules untouched', () {
      final post = read('lib/features/post/post_card.dart');
      final widgets = read('lib/host/widgets.dart');
      // Load still waits for the tap under Data Saver, so
      // restore only runs after the tap.
      expect(post.contains('if(_awaitingTap) return;'), isTrue);
      expect(widgets.contains('if(_awaitingTap) return;'), isTrue);
      expect(post.contains("'Tap to play'"), isTrue);
      // Offscreen pause/dispose still in place.
      expect(post.contains('shouldAutoplayVideo(vpFraction'), isTrue);
      // Advert videos opt out of resume.
      expect(post.contains('widget.advert ?'), isTrue);
    });
  });
}
