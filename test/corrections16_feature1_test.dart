// Corrections 1-16 + Feature 1 (v0.3.40): premium profile
// views, notifications mark-read, Premium subscribed state,
// chat latest + jump button, plan label, feed scroll
// stability, invite @username, delete window, chat list
// menu, share count, comment sort, giveaway period,
// friends dedupe, animated sticker comments, shared post.
// No network: ApiClient runs on a fake shared client.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/chats/chats_screen.dart';
import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/features/friends/friends_screen.dart';
import 'package:middleschools/features/giveaway/giveaway_screen.dart';
import 'package:middleschools/features/menu/menu_screens.dart';
import 'package:middleschools/features/notifications/notifications_screen.dart';
import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/features/settings/settings_screen.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/stickers.dart';
import 'package:middleschools/host/theme.dart';

String read(String path) => File(path).readAsStringSync();

void main() {
  final now = DateTime.now();
  final nowMs = now.millisecondsSinceEpoch;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    notificationsUnread.value = 0;
    msSessionSharedPostIds.clear();
  });
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  group('corrections 3 and 5 premium plan logic', () {
    test('admin and official are Premium Plan, never Free', () {
      expect(msPlanLabel({'name': 'Zenas Ayansipe'}),
          'Premium Plan');
      expect(msPlanLabel({'name': 'Student', 'role': 'admin'}),
          'Premium Plan');
      expect(msPlanLabel({'name': 'Student', 'isOfficial': true}),
          'Premium Plan');
      expect(msPlanLabel({'name': 'MiddleSchools'}),
          'Premium Plan');
    });
    test('subscribed by verified_until, expired is free', () {
      final until = nowMs + const Duration(days: 10).inMilliseconds;
      final u = {'name': 'Nathan', 'verified_until': until};
      expect(msIsPremiumUser(u), isTrue);
      expect(msPlanLabel(u), 'Premium Plan');
      expect(msPremiumDaysLeft(u), inInclusiveRange(9, 10));
      expect(msPremiumUntil(u)!.millisecondsSinceEpoch, until);
      final expired = {
        'name': 'Nathan',
        'verified': true,
        'verified_until':
            nowMs - const Duration(days: 1).inMilliseconds,
      };
      expect(msIsPremiumUser(expired), isFalse);
      expect(msPlanLabel(expired), 'Free Plan');
      expect(msPlanLabel({'name': 'Free Student'}), 'Free Plan');
      expect(msPlanLabel(null), 'Free Plan');
    });
    test('seconds and ISO verified_until both parse', () {
      final sec = (nowMs ~/ 1000) + 86400 * 5;
      expect(msIsPremiumUser({'verifiedUntil': sec}), isTrue);
      expect(
          msIsPremiumUser({
            'verified_until':
                now.add(const Duration(days: 3)).toIso8601String()
          }),
          isTrue);
    });
  });

  testWidgets('correction 3 subscribed premium, no pay again',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ApiClient.instance.user = {
      'id': 'me',
      'name': 'Nathan',
      'verified_until':
          nowMs + const Duration(days: 12).inMilliseconds,
    };
    ApiClient.instance.debugSetClient(MockClient((req) async =>
        http.Response(
            jsonEncode({'user': ApiClient.instance.user}), 200,
            headers: {'content-type': 'application/json'})));
    await tester.pumpWidget(
        const MaterialApp(home: PremiumScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Subscribed'), findsOneWidget);
    expect(find.text('Premium active'), findsOneWidget);
    expect(find.textContaining('Valid till'), findsOneWidget);
    expect(find.textContaining('days left'), findsOneWidget);
    expect(find.textContaining('Get Verified'), findsNothing);
    expect(find.textContaining('Subscribe -'), findsNothing);
    expect(find.text('Check payment'), findsNothing);
  });

  testWidgets('correction 3 free student sees subscribe offer',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ApiClient.instance.user = {'id': 'me', 'name': 'Free Student'};
    ApiClient.instance.debugSetClient(MockClient((req) async =>
        http.Response(
            jsonEncode({'user': ApiClient.instance.user}), 200,
            headers: {'content-type': 'application/json'})));
    await tester.pumpWidget(
        const MaterialApp(home: PremiumScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Subscribe'), findsOneWidget);
    expect(find.textContaining('Get Verified'), findsOneWidget);
    expect(find.textContaining('1,000 / 30 days'), findsWidgets);
    expect(find.text('Subscribed'), findsNothing);
  });

  testWidgets('correction 5 settings header Premium Plan for admin',
      (tester) async {
    ApiClient.instance.user = {
      'id': 'me',
      'name': 'Zenas Ayansipe',
      'school': 'MiddleSchools',
      'class_level': 'Admin',
    };
    await tester.pumpWidget(MaterialApp(
        home: SettingsScreen(onSignedOut: () {})));
    await tester.pump();
    expect(find.text('Premium Plan'), findsOneWidget);
    expect(find.text('Free Plan'), findsNothing);
  });

  group('corrections 1 and 2 notifications', () {
    test('profile view destination, body and actor shapes', () {
      expect(
          notificationDestination('profile_view', actorId: 'u2'),
          'profile');
      final n = {
        'type': 'profile_view',
        'viewer': {'id': 'u2', 'name': 'Idowu joy'},
      };
      expect(isProfileViewNotification(n), isTrue);
      expect(notificationActor(n)['name'], 'Idowu joy');
      expect(notificationBodyText(n, 'Idowu joy'),
          'Idowu joy viewed your profile');
    });

    testWidgets('profile view row renders, mark read once, badge clears',
        (tester) async {
      ApiClient.instance.user = {
        'id': 'me',
        'name': 'Nathan',
        'verified_until':
            nowMs + const Duration(days: 5).inMilliseconds,
      };
      var readPosts = 0;
      ApiClient.instance.debugSetClient(MockClient((req) async {
        if (req.url.path == '/api/notifications/read') {
          readPosts++;
          return http.Response('{}', 200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response(
            jsonEncode({
              'notifications': [
                {
                  'id': 'n1',
                  'type': 'profile_view',
                  'read': false,
                  'createdAt': nowMs - 60000,
                  'actor': {
                    'id': 'u2',
                    'name': 'Idowu joy',
                    'avatar': '',
                    'school': 'Baptist High School, Saki',
                  },
                },
              ]
            }),
            200,
            headers: {'content-type': 'application/json'});
      }));
      notificationsUnread.value = 3;
      await tester.pumpWidget(
          const MaterialApp(home: NotificationsScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('viewed your profile'),
          findsOneWidget);
      expect(readPosts, 1);
      expect(notificationsUnread.value, 0);
    });

    testWidgets('all-read list sends no mark-read request',
        (tester) async {
      ApiClient.instance.user = {'id': 'me', 'name': 'Nathan'};
      var readPosts = 0;
      ApiClient.instance.debugSetClient(MockClient((req) async {
        if (req.url.path == '/api/notifications/read') readPosts++;
        return http.Response(
            jsonEncode({
              'notifications': [
                {
                  'id': 'n1',
                  'kind': 'like',
                  'text': 'Segz liked your post',
                  'read': true,
                  'createdAt': nowMs - 60000,
                  'actor': {'id': 'u2', 'name': 'Segz', 'avatar': ''},
                },
              ]
            }),
            200,
            headers: {'content-type': 'application/json'});
      }));
      await tester.pumpWidget(
          const MaterialApp(home: NotificationsScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(readPosts, 0);
      expect(notificationsUnread.value, 0);
    });
  });

  group('correction 4 and Feature 1 chat scroll', () {
    testWidgets('opens at latest, button shows scrolled up, tap returns',
        (tester) async {
      final scroll = ChatScroll();
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Stack(children: [
        ListView(
          controller: scroll.controller,
          children: [
            for (var i = 0; i < 60; i++)
              SizedBox(height: 60, child: Text('message $i')),
          ],
        ),
        Positioned(
            right: 14,
            bottom: 14,
            child: JumpToLatestButton(scroll: scroll)),
      ]))));
      scroll.jumpToBottom();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(scroll.distanceFromBottom, lessThan(2));
      expect(scroll.showJump.value, isFalse);
      // Scroll up to read older messages.
      scroll.controller
          .jumpTo(scroll.controller.position.maxScrollExtent - 900);
      await tester.pump();
      expect(scroll.showJump.value, isTrue);
      await tester.tap(find.byType(JumpToLatestButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 800));
      expect(scroll.distanceFromBottom, lessThan(2));
      expect(scroll.showJump.value, isFalse);
      scroll.dispose();
    });
    test('jump button wired into DM, group and Assistant', () {
      final src = read('lib/features/chats/chats_screen.dart');
      expect('JumpToLatestButton(scroll:scroll)'.allMatches(src).length,
          3);
    });
  });

  group('corrections 6 and 7 feed stability', () {
    Map<String, dynamic> p(String id) => {'id': id, 'text': id};
    test('duplicate post ids collapse to one card', () {
      final out = msDedupePosts([p('a'), p('b'), p('a'), p('c'), p('b')]);
      expect(out.map((e) => (e as Map)['id']).join(','), 'a,b,c');
      final merged = mergeFeedOrder([p('a'), p('a'), p('b')],
          [p('b'), p('a'), p('a')]);
      expect(merged.map((e) => (e as Map)['id']).toSet().length,
          merged.length);
    });
    test('silent update defers while reading, applies at top', () {
      expect(
          msShouldDeferFeedUpdate(silent: true, scrollOffset: 800),
          isTrue);
      expect(
          msShouldDeferFeedUpdate(silent: true, scrollOffset: 0),
          isFalse);
      expect(
          msShouldDeferFeedUpdate(silent: false, scrollOffset: 800),
          isFalse);
    });
    test('visible data refresh keeps exact order', () {
      final visible = [p('a'), p('b'), p('c')];
      final incoming = [
        {'id': 'c', 'likes': 9},
        {'id': 'z', 'likes': 1},
        {'id': 'a', 'likes': 3},
      ];
      final out = msRefreshVisibleFeedData(visible, incoming);
      expect(out.map((e) => (e as Map)['id']).join(','), 'a,b,c');
      expect((out[0] as Map)['likes'], 3);
    });
  });

  group('correction 8 shared post', () {
    test('post payload keeps exact post id', () {
      final payload = parseChatPayload(postPayload(
          postId: 'post-42',
          title: 'Hello',
          authorId: 'u1',
          authorName: 'Segz'));
      expect(payload.kind, 'post');
      expect(payload.postId, 'post-42');
    });
    testWidgets('tap shared post opens that exact post',
        (tester) async {
      final paths = <String>[];
      ApiClient.instance.debugSetClient(MockClient((req) async {
        paths.add(req.url.path);
        if (req.url.path == '/api/posts/post-42') {
          return http.Response(
              jsonEncode({
                'post': {
                  'id': 'post-42',
                  'text': 'Exact shared post',
                  'likes': 1,
                  'comments': 0,
                  'author': {'id': 'u1', 'name': 'Segz', 'avatar': ''},
                }
              }),
              200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response(jsonEncode({'comments': []}), 200,
            headers: {'content-type': 'application/json'});
      }));
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (c) => mediaBubble(
                      c,
                      postPayload(
                          postId: 'post-42',
                          title: 'Exact shared post',
                          authorId: 'u1',
                          authorName: 'Segz'),
                      false)))));
      await tester.tap(find.text('Exact shared post'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(paths, contains('/api/posts/post-42'));
      expect(find.byType(CommentsScreen), findsOneWidget);
      expect(find.text('Exact shared post'), findsWidgets);
    });
  });

  group('correction 9 invite', () {
    test('link uses @username, never the UUID', () {
      expect(
          msInviteLink({'id': 'uuid-123', 'name': 'Zenas Ayansipe'}),
          'https://middleschools.pages.dev/invite/@zenas.ayansipe');
      expect(
          msInviteLink(
              {'id': 'uuid-123', 'username': 'segz', 'name': 'Segz'}),
          'https://middleschools.pages.dev/invite/@segz');
      expect(
          msInviteLink({'id': 'uuid-123', 'name': 'Zenas Ayansipe'},
              serverLink:
                  'https://middleschools.pages.dev/invite/uuid-123'),
          'https://middleschools.pages.dev/invite/@zenas.ayansipe');
      expect(
          msInviteLink({'id': 'uuid-123'},
              serverLink:
                  'https://middleschools.pages.dev/invite/@zenas'),
          'https://middleschools.pages.dev/invite/@zenas');
    });
    test('invited users list parses every key shape', () {
      expect(
          msInvitedUsers({
            'invitedUsers': [
              {'name': 'Idowu joy'}
            ]
          }).length,
          1);
      expect(msInvitedUsers({'invitedCount': 0}), isEmpty);
    });
  });

  group('correction 10 delete window', () {
    test('everyone only own message within 2 days', () {
      final fresh = {
        'fromMe': true,
        'createdAt': nowMs - const Duration(hours: 47).inMilliseconds,
      };
      final old = {
        'fromMe': true,
        'createdAt': nowMs - const Duration(days: 3).inMilliseconds,
      };
      expect(canDeleteForEveryone(fresh), isTrue);
      expect(canDeleteForEveryone(old), isFalse);
      expect(
          canDeleteForEveryone({...fresh, 'fromMe': false}), isFalse);
    });
    testWidgets('old message dialog hides Delete for everyone',
        (tester) async {
      String? result;
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (c) => TextButton(
                      onPressed: () async {
                        result = await showDeleteMessageDialog(c,
                            own: true, canEveryone: false);
                      },
                      child: const Text('open'))))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Delete for me'), findsOneWidget);
      expect(find.text('Delete for everyone'), findsNothing);
      expect(find.textContaining('within 2 days'), findsOneWidget);
      await tester.tap(find.text('Delete for me'));
      await tester.pumpAndSettle();
      expect(result, 'me');
    });
    test('server rejection explains the window', () {
      expect(
          deleteMessageErrorText(
              Exception('Delete for everyone window expired'),
              scope: 'everyone'),
          contains('within 2 days'));
    });
  });

  group('correction 11 chat list menu', () {
    test('exact menu items, no copy name or mark read', () {
      expect(
          chatListMenuLabels(
              group: false, pinned: false, muted: false,
              blocked: false),
          ['Pin chat', 'Mute chat', 'Delete chat', 'Block', 'Report']);
      expect(
          chatListMenuLabels(
              group: false, pinned: true, muted: true, blocked: true),
          [
            'Unpin chat',
            'Unmute chat',
            'Delete chat',
            'Unblock',
            'Report'
          ]);
      expect(
          chatListMenuLabels(
              group: true, pinned: false, muted: false, blocked: false),
          ['Pin chat', 'Mute chat', 'Delete chat']);
      final src = read('lib/features/chats/chats_screen.dart');
      expect(src.contains("'Copy name'"), isFalse);
      expect(src.contains('Mark read'), isFalse);
      expect(src.contains('Mark unread'), isFalse);
      expect(src, contains('/api/chats/pin'));
      expect(src, contains('/api/chats/mute'));
      expect(src, contains('/api/chats/delete'));
      expect(src, contains('/api/chats/report'));
      expect(src, contains('Report only'));
      expect(src, contains('Report + Block'));
    });
    test('pinned chats sort first, order kept', () {
      final rows = [
        {'id': 'a', 'name': 'A'},
        {'id': 'b', 'name': 'B', 'pinned': true},
        {'id': 'c', 'name': 'C'},
        {'id': 'd', 'name': 'D', 'pinned': true},
      ];
      expect(
          sortChatsPinnedFirst(rows)
              .map((e) => (e as Map)['id'])
              .join(','),
          'b,d,a,c');
    });
  });

  group('correction 12 share count', () {
    test('forward adds one only first time', () {
      final post = {'id': 'p1', 'share_count': 4};
      expect(msPostShareCount(post), 4);
      expect(msShareCountAfterForward(post, {}), 5);
      expect(msShareCountAfterForward(post, {'p1'}), 4);
      expect(
          msShareCountAfterForward(
              {'id': 'p1', 'shares': 4, 'sharedByMe': true}, {}),
          4);
    });
    testWidgets('scoped card shows share count beside Share',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: Scaffold(
              body: PostCard(scope: 'school', post: {
        'id': 'p1',
        'text': 'hello',
        'likes': 2,
        'comments': 1,
        'share_count': 7,
        'author': {'id': 'a1', 'name': 'Segz', 'avatar': ''},
      }))));
      expect(find.text('Share'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
    });
  });

  group('correction 13 comment sort', () {
    final comments = [
      {'id': 'old-popular', 'likes': 10, 'createdAt': 1000},
      {'id': 'new-quiet', 'likes': 0, 'createdAt': 9000},
      {'id': 'mid-replies', 'likes': 1, 'reply_count': 4,
       'createdAt': 5000},
    ];
    test('relevant, recent and oldest actually re-sort', () {
      expect(
          sortComments(comments, 'Most relevant')
              .map((e) => (e as Map)['id'])
              .join(','),
          'old-popular,mid-replies,new-quiet');
      expect(
          sortComments(comments, 'Most recent')
              .map((e) => (e as Map)['id'])
              .join(','),
          'new-quiet,mid-replies,old-popular');
      expect(
          sortComments(comments, 'Oldest')
              .map((e) => (e as Map)['id'])
              .join(','),
          'old-popular,mid-replies,new-quiet');
      expect(commentSortParam('Most relevant'), 'relevant');
      expect(commentSortParam('Most recent'), 'recent');
      expect(commentSortParam('Oldest'), 'oldest');
    });
  });

  group('correction 14 giveaway period', () {
    test('period param per dropdown label', () {
      expect(giveawayPath('This week'),
          '/api/giveaway?period=this_week');
      expect(giveawayPath('Last week'),
          '/api/giveaway?period=last_week');
      expect(giveawayPath('All time'),
          '/api/giveaway?period=all_time');
      expect(giveawayEmptyText('Last week'), contains('last week'));
    });
    testWidgets('dropdown reloads with the chosen period',
        (tester) async {
      final paths = <String>[];
      ApiClient.instance.debugSetClient(MockClient((req) async {
        paths.add(req.url.toString());
        return http.Response(
            jsonEncode({'board': [], 'myPoints': 0}), 200,
            headers: {'content-type': 'application/json'});
      }));
      await tester.pumpWidget(
          const MaterialApp(home: GiveawayScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(paths.join(' '), contains('period=this_week'));
      await tester.tap(find.text('This week'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last week').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(paths.join(' '), contains('period=last_week'));
      expect(find.textContaining('last week yet'), findsOneWidget);
    });
  });

  group('correction 15 friends dedupe', () {
    test('Idowu joy thrice becomes one entry', () {
      final out = msDedupePeople([
        {'id': 'u1', 'name': 'Idowu joy', 'school': 'Baptist'},
        {'id': 'u1', 'name': 'Idowu joy', 'school': 'Baptist'},
        {'id': 'u2', 'name': 'Idowu  Joy', 'school': 'baptist'},
        {'id': 'u3', 'name': 'Segz', 'school': 'Holiness'},
        {'id': 'u4', 'name': 'Idowu joy', 'school': 'Other School'},
      ]);
      expect(out.length, 3);
      expect(
          out.where((e) => '${(e as Map)['name']}'.contains('Idowu'))
              .length,
          2);
    });
  });

  group('correction 16 sticker comments', () {
    test('every sticker spelling parses to the animated id', () {
      expect(commentStickerId('MS_STICKER:books'), 'books');
      expect(commentStickerId('MS_STICKER:/stickers/books.webp'),
          'books');
      expect(
          commentStickerId(
              'MS_STICKER:https://middleschools.pages.dev/stickers/books.webp'),
          'books');
      expect(msStickerIdFromValue('BOOKS.WEBP'), 'books');
      expect(commentStickerId('MS_STICKER:not-a-sticker'), isNull);
    });
    testWidgets('sticker comment renders animated, not raw text',
        (tester) async {
      ApiClient.instance.debugSetClient(MockClient((req) async =>
          http.Response(
              jsonEncode({
                'comments': [
                  {
                    'id': 'c1',
                    'text': 'MS_STICKER:/stickers/books.webp',
                    'likes': 0,
                    'createdAt': nowMs,
                    'author': {
                      'id': 'u1',
                      'name': 'Segz',
                      'avatar': ''
                    },
                  },
                ]
              }),
              200,
              headers: {'content-type': 'application/json'})));
      await tester.pumpWidget(const MaterialApp(
          home: CommentsScreen(postId: 'p1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(MsAnimatedSticker), findsOneWidget);
      expect(find.textContaining('MS_STICKER'), findsNothing);
    });
  });

  test('version prepared v0.3.50+53 everywhere', () {
    expect(read('pubspec.yaml'), contains('version: 0.3.50+53'));
    expect(read('lib/host/app.dart'), contains('v0.3.50'));
    expect(read('lib/features/settings/settings_screen.dart'),
        contains('Version 0.3.50'));
    final wf = read('.github/workflows/build.yml');
    expect(wf, contains('v0.3.50'));
    expect(wf, contains('UI-evidence-v0.3.50.zip'));
    expect(wf.contains('0.3.36'), isFalse);
  });
}
