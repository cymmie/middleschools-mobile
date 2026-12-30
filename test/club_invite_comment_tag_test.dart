// Held v0.3.40 batch: Club Invite friend (member only,
// friend picker, existing /api/clubs/:id/invite), comment
// @tag clickable (plain and bracket form, club comments
// too), notification tap opens the exact post, and comment
// long-press reactions with no text selection or
// copy/download toolbar. No network: fake shared client.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:middleschools/features/menu/menu_screens.dart';
import 'package:middleschools/features/notifications/notifications_screen.dart';
import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/features/profile/profile_screen.dart';
import 'package:middleschools/host/api_client.dart';
import 'package:middleschools/host/expo_icons.dart';
import 'package:middleschools/host/theme.dart';

http.Response jsonRes(Object body, [int status = 200]) => http.Response(
    jsonEncode(body), status,
    headers: {'content-type': 'application/json'});

void main() {
  final nowMs = DateTime.now().millisecondsSinceEpoch;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    notificationsUnread.value = 0;
    shellTab.value = 0;
    ApiClient.instance.user = {
      'id': 'me',
      'name': 'Zenas Ayansipe',
      'school': 'Holiness Foundation College, Saki',
      'class_level': 'SS2',
      'premium': true,
    };
    ApiClient.instance.cookie = 'ms_session=test';
  });
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
  });

  group('helpers', () {
    test('invite is approved members only, states are truthful', () {
      expect(msCanInviteToClub('approved'), isTrue);
      expect(msCanInviteToClub('pending'), isFalse);
      expect(msCanInviteToClub(''), isFalse);
      expect(msCanInviteToClub(null), isFalse);
      final members = [
        {'user_id': 'u1', 'status': 'approved'},
        {'user_id': 'u2', 'status': 'pending'},
        {'id': 'u3', 'status': 'approved'},
      ];
      expect(msClubInviteState('u1', members), 'member');
      expect(msClubInviteState('u2', members), 'pending');
      expect(msClubInviteState('u3', members), 'member');
      expect(msClubInviteState('u9', members), isNull);
    });

    test('notification post id shapes and exact-post destination', () {
      expect(notificationPostId({'postId': 'p1'}), 'p1');
      expect(notificationPostId({'post_id': 'p2'}), 'p2');
      expect(notificationPostId({'post': {'id': 'p3'}}), 'p3');
      expect(notificationPostId({'postId': null}), '');
      expect(notificationPostId({}), '');
      expect(notificationDestination('mention', postId: 'p1'), 'post');
      expect(notificationDestination('club_mention', postId: 'p1'),
          'post');
      expect(notificationDestination('comment', postId: 'p1'), 'post');
      expect(notificationDestination('like', postId: 'p1'), 'post');
      expect(notificationDestination('club_invite'), 'clubs');
      expect(notificationDestination('call', postId: 'm1', actorId: 'u1'),
          'chat');
      expect(notificationDestination('friend_request', actorId: 'u1'),
          'profile');
    });

    test('comment body is never selectable in source', () {
      final post = File('lib/features/post/post_card.dart')
          .readAsStringSync();
      expect(post, isNot(contains('SelectableText(')));
      expect(post, contains("ValueKey('comment-body-"));
      expect(post, contains('SelectionContainer.disabled'));
      expect(post, contains('onLongPress:()=>pickCommentReaction(m)'));
      // Reply threading from the held batch stays untouched.
      expect(post, contains('commentReplyParentId(comments,m)'));
      // Correction 3 send lock captures the reply target
      // before the await, then sends that captured parentId.
      expect(post, contains('final parentId=replyParentId;'));
      expect(post, contains("'parentId':parentId"));
      final menu = File('lib/features/menu/menu_screens.dart')
          .readAsStringSync();
      expect(menu, contains('/invite'));
      expect(menu, contains('MsMentionText('));
    });
  });

  // Club detail mock: status and creator vary per case.
  void clubMock({
    required List<String> requests,
    List<String> bodies = const [],
    String myStatus = 'approved',
    bool creator = false,
    List<Map<String, dynamic>> friends = const [],
    int inviteStatus = 200,
    Map<String, dynamic> inviteBody = const {'ok': true},
    bool withClubPost = false,
  }) {
    ApiClient.instance.debugSetClient(MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      if (req.method == 'POST') {
        try {
          bodies.add(req.body);
        } catch (_) {}
      }
      switch (req.url.path) {
        case '/api/clubs/c1':
          return jsonRes({
            'club': {
              'id': 'c1',
              'name': 'Science Club',
              'official': 1,
              'description': 'Experiments',
              'visibility': 'public',
              if (creator) 'creator_id': 'me',
            },
            'posts': withClubPost
                ? [
                    {
                      'id': 'cp1',
                      'user_id': 'u-segz',
                      'name': 'Segz',
                      'school': 'Holiness Foundation College, Saki',
                      'class_level': 'SS2',
                      'text': 'Science fair on Friday',
                      'likes': 3,
                      'liked': 0,
                      'comments': 1,
                      'saved': 0,
                      'created_at': nowMs - 60000,
                    }
                  ]
                : [],
            'members': [
              {
                'user_id': 'me',
                'name': 'Zenas Ayansipe',
                'status': 'approved',
                'role': creator ? 'admin' : 'member',
                'relation': 'You',
              },
              {
                'user_id': 'u-nathan',
                'name': 'Nathan',
                'status': 'approved',
                'role': 'member',
                'relation': 'Classmate',
              },
              {
                'user_id': 'u-mercy',
                'name': 'Ogunyinka Mercy',
                'status': 'pending',
                'role': 'member',
                'relation': 'Friend',
              },
            ],
            'memberCount': 128,
            'myStatus': myStatus,
            'myRole': creator ? 'admin' : 'member',
          });
        case '/api/friends':
          return jsonRes({'friends': friends});
        case '/api/clubs/c1/invite':
          return jsonRes(inviteBody, inviteStatus);
        case '/api/club-posts/cp1/comments':
          return jsonRes({
            'comments': [
              {
                'id': 'cc1',
                'user_id': 'u-segz',
                'name': 'Segz',
                'text': 'Nice work @ogunyinka.mercy',
                'created_at': nowMs - 30000,
              }
            ]
          });
        case '/api/search':
          return jsonRes({
            'students': [
              {
                'id': 'u-mercy',
                'name': 'Ogunyinka Mercy',
                'avatar': '',
                'school': 'Holiness Foundation College, Saki',
                'class_level': 'SS2',
              }
            ]
          });
        case '/api/users/u-mercy':
          return jsonRes({
            'user': {
              'id': 'u-mercy',
              'name': 'Ogunyinka Mercy',
              'school': 'Holiness Foundation College, Saki',
              'class_level': 'SS2',
              'friendStatus': 'friends',
            }
          });
        case '/api/users/u-mercy/posts':
          return jsonRes({'posts': []});
        default:
          return jsonRes({'error': 'not found'}, 404);
      }
    }));
  }

  const friendRows = [
    {
      'id': 'u-nathan',
      'name': 'Nathan',
      'school': 'Holiness Foundation College, Saki',
      'class_level': 'SS2',
    },
    {
      'id': 'u-mercy',
      'name': 'Ogunyinka Mercy',
      'school': 'Holiness Foundation College, Saki',
      'class_level': 'SS2',
    },
    {
      'id': 'u-segz',
      'name': 'Segz',
      'school': 'Holiness Foundation College, Saki',
      'class_level': 'SS2',
    },
  ];

  Future<void> pumpClub(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        key: UniqueKey(), home: const ClubDetailScreen(clubId: 'c1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
  }

  testWidgets('member invites a friend through the picker',
      (tester) async {
    final requests = <String>[];
    final bodies = <String>[];
    clubMock(requests: requests, bodies: bodies, friends: friendRows);
    await pumpClub(tester);
    expect(find.byKey(const ValueKey('club-invite-friend')),
        findsOneWidget);
    expect(find.text('Invite friend'), findsOneWidget);
    expect(find.text('Leave club'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('club-invite-friend')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Invite a friend to Science Club.'),
        findsOneWidget);
    expect(requests, contains('GET /api/friends'));
    // Already member / already pending cannot be invited again.
    expect(find.text('Member'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('club-invite-u-nathan')))
            .onPressed,
        isNull);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('club-invite-u-mercy')))
            .onPressed,
        isNull);

    // Search filters on the phone, no extra request.
    final before = requests.length;
    await tester.enterText(
        find.byKey(const ValueKey('club-invite-search')), 'seg');
    await tester.pump();
    expect(find.text('Segz'), findsOneWidget);
    // Nathan is still in the members list behind the sheet;
    // his invite row is what the search must remove.
    expect(find.byKey(const ValueKey('club-invite-u-nathan')),
        findsNothing);
    expect(find.byKey(const ValueKey('club-invite-u-segz')),
        findsOneWidget);
    expect(requests.length, before);
    await tester.enterText(
        find.byKey(const ValueKey('club-invite-search')), '');
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('club-invite-u-segz')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(requests, contains('POST /api/clubs/c1/invite'));
    expect(bodies.join(), contains('"userId":"u-segz"'));
    expect(find.text('Invited'), findsOneWidget);
    expect(find.text('Invite sent.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('non-member sees no invite, creator invites only',
      (tester) async {
    final requests = <String>[];
    clubMock(requests: requests, myStatus: '', friends: friendRows);
    await pumpClub(tester);
    expect(find.text('Join club'), findsOneWidget);
    expect(find.byKey(const ValueKey('club-invite-friend')),
        findsNothing);
    expect(find.text('Invite friend'), findsNothing);

    clubMock(
        requests: requests,
        myStatus: 'pending',
        friends: friendRows);
    await pumpClub(tester);
    expect(find.byKey(const ValueKey('club-invite-friend')),
        findsNothing);

    clubMock(requests: requests, creator: true, friends: friendRows);
    await pumpClub(tester);
    expect(find.byKey(const ValueKey('club-invite-friend')),
        findsOneWidget);
    expect(find.text('Leave club'), findsNothing);
  });

  testWidgets('no friends and invite error stay truthful',
      (tester) async {
    final requests = <String>[];
    clubMock(requests: requests, friends: const []);
    await pumpClub(tester);
    await tester.tap(find.byKey(const ValueKey('club-invite-friend')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Add friends first.'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    clubMock(
        requests: requests,
        friends: friendRows,
        inviteStatus: 400,
        inviteBody: {'error': 'Already invited.'});
    await pumpClub(tester);
    await tester.tap(find.byKey(const ValueKey('club-invite-friend')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('club-invite-u-segz')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Already invited.'), findsOneWidget);
    expect(find.text('Invited'), findsNothing);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('club-invite-u-segz')))
            .onPressed,
        isNotNull);
    await tester.pump(const Duration(seconds: 5));
  });

  // Comments mock with the exact post and tagged comments.
  void commentsMock(List<String> requests, List<String> bodies) {
    ApiClient.instance.debugSetClient(MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      if (req.method == 'POST') bodies.add(req.body);
      switch (req.url.path) {
        case '/api/posts/p1':
          return jsonRes({
            'post': {
              'id': 'p1',
              'text': 'Exact post body here',
              'likes': 4,
              'comments': 3,
              'created_at': nowMs - 3600000,
              'author': {
                'id': 'u-segz',
                'name': 'Segz',
                'avatar': '',
                'school': 'Holiness Foundation College, Saki',
                'class_level': 'SS2',
              },
            }
          });
        case '/api/posts/p1/comments':
          return jsonRes({
            'comments': [
              {
                'id': 'c1',
                'parentId': null,
                'createdAt': nowMs - 120000,
                'text': 'Well done @ogunyinka.mercy today',
                'likes': 1,
                'author': {'id': 'u-segz', 'name': 'Segz', 'avatar': ''},
              },
              {
                'id': 'r1',
                'parentId': 'c1',
                'createdAt': nowMs - 60000,
                'text': 'Reply thanks @ogunyinka.mercy',
                'likes': 0,
                'author': {'id': 'u-nathan', 'name': 'Nathan', 'avatar': ''},
              },
              {
                'id': 'c2',
                'parentId': null,
                'createdAt': nowMs - 180000,
                'text': '@[Nathan Test](u-nathan) see this',
                'likes': 0,
                'author': {
                  'id': 'u-mercy',
                  'name': 'Ogunyinka Mercy',
                  'avatar': ''
                },
              },
            ]
          });
        case '/api/search':
          return jsonRes({
            'students': [
              {
                'id': 'u-mercy',
                'name': 'Ogunyinka Mercy',
                'avatar': '',
                'school': 'Holiness Foundation College, Saki',
                'class_level': 'SS2',
              }
            ]
          });
        case '/api/users/u-mercy':
          return jsonRes({
            'user': {
              'id': 'u-mercy',
              'name': 'Ogunyinka Mercy',
              'school': 'Holiness Foundation College, Saki',
              'class_level': 'SS2',
              'friendStatus': 'friends',
            }
          });
        case '/api/users/u-nathan':
          return jsonRes({
            'user': {
              'id': 'u-nathan',
              'name': 'Nathan Test',
              'school': 'Holiness Foundation College, Saki',
              'class_level': 'SS2',
              'friendStatus': 'friends',
            }
          });
        case '/api/users/u-mercy/posts':
        case '/api/users/u-nathan/posts':
          return jsonRes({'posts': []});
        case '/api/comments/c1/react':
          return jsonRes({'likes': 2, 'myReaction': 'wow'});
        default:
          return jsonRes({}, 200);
      }
    }));
  }

  Future<void> pumpComments(WidgetTester tester,
      {Map<String, dynamic>? post}) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: CommentsScreen(postId: 'p1', post: post)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets(
      'exact post loads, @tag opens profile, long press reacts '
      'with no selection', (tester) async {
    final requests = <String>[];
    final bodies = <String>[];
    commentsMock(requests, bodies);
    await pumpComments(tester);
    // Exact post fetched once beside its comments.
    expect(requests, contains('GET /api/posts/p1'));
    expect(find.text('Exact post body here'), findsOneWidget);
    expect(
        find.textContaining('@ogunyinka.mercy', findRichText: true),
        findsWidgets);
    expect(find.byType(SelectableText), findsNothing);

    // Long press on the comment body: reaction picker, no
    // selection handles or copy/download toolbar.
    await tester.longPress(find.byKey(const ValueKey('comment-body-c1')));
    await tester.pumpAndSettle();
    for (final label in ['Like', 'Love', 'Haha', 'Wow', 'Sad', 'Angry']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('Copy'), findsNothing);
    expect(find.text('Select all'), findsNothing);
    expect(find.textContaining('download'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('comment-reaction-wow')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(requests, contains('POST /api/comments/c1/react'));
    expect(bodies.join(), contains('"reaction":"wow"'));

    // Tapping the @tag itself still opens that student.
    await tester.tapOnText(find.textRange.ofSubstring(
        '@ogunyinka.mercy',
        descendentOf: find.byKey(const ValueKey('comment-body-c1'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(UserProfileScreen), findsOneWidget);
    expect(find.text('Ogunyinka Mercy'), findsWidgets);
    expect(requests.where((r) => r.startsWith('GET /api/search')),
        isNotEmpty);
  });

  testWidgets('bracket @tag opens directly, passed post not refetched',
      (tester) async {
    final requests = <String>[];
    final bodies = <String>[];
    commentsMock(requests, bodies);
    await pumpComments(tester, post: {
      'id': 'p1',
      'text': 'Exact post body here',
      'likes': 4,
      'comments': 3,
      'created_at': nowMs - 3600000,
      'author': {'id': 'u-segz', 'name': 'Segz', 'avatar': ''},
    });
    expect(requests, isNot(contains('GET /api/posts/p1')));
    await tester.tapOnText(find.textRange.ofSubstring('@Nathan Test',
        descendentOf: find.byKey(const ValueKey('comment-body-c2'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(UserProfileScreen), findsOneWidget);
    expect(find.text('Nathan Test'), findsWidgets);
    expect(requests.where((r) => r.startsWith('GET /api/search')),
        isEmpty);
  });

  testWidgets('free student long press gets Premium upsell only',
      (tester) async {
    ApiClient.instance.user = {
      'id': 'me',
      'name': 'Free Student',
      'premium': false,
    };
    final requests = <String>[];
    final bodies = <String>[];
    commentsMock(requests, bodies);
    await pumpComments(tester);
    await tester.longPress(find.byKey(const ValueKey('comment-body-c1')));
    await tester.pumpAndSettle();
    expect(find.text('Comment reactions are Premium'), findsOneWidget);
    expect(find.byKey(const ValueKey('comment-reaction-wow')),
        findsNothing);
    expect(find.byType(SelectableText), findsNothing);
    expect(find.text('Copy'), findsNothing);
    expect(find.text('Select all'), findsNothing);
  });

  testWidgets('notification tap opens the exact post', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final requests = <String>[];
    ApiClient.instance.debugSetClient(MockClient((req) async {
      requests.add('${req.method} ${req.url.path}');
      switch (req.url.path) {
        case '/api/notifications':
          return jsonRes({
            'notifications': [
              {
                'id': 'n1',
                'kind': 'mention',
                'text': 'Segz tagged you in a comment',
                'read': false,
                'createdAt': nowMs - 60000,
                'postId': 'p9',
                'actor': {
                  'id': 'u-segz',
                  'name': 'Segz',
                  'avatar': '',
                  'school': 'Holiness Foundation College, Saki',
                  'class_level': 'SS2',
                },
              }
            ]
          });
        case '/api/notifications/read':
          return jsonRes({'ok': true});
        case '/api/posts/p9':
          return jsonRes({
            'post': {
              'id': 'p9',
              'text': 'The exact tagged post',
              'likes': 2,
              'comments': 1,
              'created_at': nowMs - 3600000,
              'author': {
                'id': 'u-segz',
                'name': 'Segz',
                'avatar': '',
                'school': 'Holiness Foundation College, Saki',
                'class_level': 'SS2',
              },
            }
          });
        case '/api/posts/p9/comments':
          return jsonRes({
            'comments': [
              {
                'id': 'c9',
                'createdAt': nowMs - 60000,
                'text': 'Tagged @zenas.ayansipe here',
                'likes': 0,
                'author': {'id': 'u-segz', 'name': 'Segz', 'avatar': ''},
              }
            ]
          });
        default:
          return jsonRes({}, 200);
      }
    }));
    await tester.pumpWidget(
        const MaterialApp(home: NotificationsScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('tagged you in a comment'),
        findsOneWidget);
    await tester.tap(find.textContaining('tagged you in a comment'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(CommentsScreen), findsOneWidget);
    expect(requests, contains('GET /api/posts/p9'));
    expect(find.text('The exact tagged post'), findsOneWidget);
    expect(find.textContaining('@zenas.ayansipe', findRichText: true),
        findsOneWidget);
  });

  testWidgets('club comment @tag opens profile', (tester) async {
    final requests = <String>[];
    clubMock(
        requests: requests, friends: friendRows, withClubPost: true);
    await pumpClub(tester);
    // Last match is the club post comment action (the
    // bottom nav carries the same glyph family).
    await tester.ensureVisible(
        find.byIcon(ExpoIcons.chat_bubble_outline).last);
    await tester.pump();
    await tester.tap(find.byIcon(ExpoIcons.chat_bubble_outline).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(requests, contains('GET /api/club-posts/cp1/comments'));
    expect(
        find.textContaining('@ogunyinka.mercy', findRichText: true),
        findsOneWidget);
    await tester.tapOnText(
        find.textRange.ofSubstring('@ogunyinka.mercy'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(UserProfileScreen), findsOneWidget);
    expect(find.text('Ogunyinka Mercy'), findsWidgets);
  });
}
