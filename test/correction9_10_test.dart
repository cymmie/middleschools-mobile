// Corrections 9-10 (2026-12-27): notifications tap to the right
// place (friend request to profile, call to chat, like/comment to
// post), real notification settings, and profile taps everywhere
// (Home/School/Class post, comments, chat header).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/chats/chats_screen.dart';
import 'package:middleschools/features/notifications/notifications_screen.dart';
import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/features/profile/profile_screen.dart';
import 'package:middleschools/host/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> payload(String path) {
  final now = DateTime.now().millisecondsSinceEpoch;
  switch (path) {
    case '/api/notifications':
      return {'notifications': [
        {'id': 'n1', 'kind': 'friend_request',
         'text': 'Idowu joy sent you a friend request',
         'actionable': true, 'read': false, 'createdAt': now - 3600000,
         'actor': {'id': 'u9', 'name': 'Idowu joy', 'avatar': '',
           'school': 'Baptist High School, Saki', 'class_level': 'SSS 1'}},
        {'id': 'n2', 'kind': 'call',
         'text': 'Zenas Ayansipe is voice calling you',
         'actionable': false, 'read': false, 'createdAt': now - 7200000,
         'postId': 'meet1',
         'actor': {'id': 'u1', 'name': 'Zenas Ayansipe', 'avatar': '',
           'school': 'MiddleSchools', 'class_level': ''}},
        {'id': 'n3', 'kind': 'like',
         'text': 'Segz reacted love to your comment',
         'actionable': false, 'read': true, 'createdAt': now - 9000000,
         'postId': 'p1',
         'actor': {'id': 'u2', 'name': 'Segz', 'avatar': '',
           'school': 'Holiness Foundation College, Saki',
           'class_level': ''}},
      ]};
    case '/api/posts':
      return {'posts': []};
    case '/api/search':
      return {'students': [
        {'id': 'u9', 'name': 'Idowu joy', 'avatar': '',
         'school': 'Baptist High School, Saki', 'class_level': 'SSS 1'},
        {'id': 'a1', 'name': 'Segz', 'avatar': '',
         'school': 'Holiness Foundation College, Saki',
         'class_level': 'SSS 2'},
      ]};
    default:
      if (path.contains('/comments')) return {'comments': [
        {'id': 'c1', 'text': 'Nice one', 'likes': 1,
         'createdAt': now - 60000,
         'author': {'id': 'u9', 'name': 'Idowu joy', 'avatar': ''}},
      ]};
      if (path.contains('/api/messages/')) return {'messages': []};
      return <String, dynamic>{};
  }
}

mixin _NoSuch {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _Headers with _NoSuch implements HttpHeaders {
  final _v = <String, List<String>>{};
  @override
  void set(String n, Object v, {bool preserveHeaderCase = false}) =>
      _v[n.toLowerCase()] = ['$v'];
  @override
  void add(String n, Object v, {bool preserveHeaderCase = false}) =>
      _v.putIfAbsent(n.toLowerCase(), () => []).add('$v');
  @override
  void forEach(void Function(String, List<String>) f) => _v.forEach(f);
  @override
  List<String>? operator [](String n) => _v[n.toLowerCase()];
  @override
  String? value(String n) => _v[n.toLowerCase()]?.first;
}

class _Response extends Stream<List<int>> with _NoSuch
    implements HttpClientResponse {
  _Response(String path) : _bytes = utf8.encode(jsonEncode(payload(path)));
  final List<int> _bytes;
  @override int get statusCode => 200;
  @override int get contentLength => _bytes.length;
  @override HttpHeaders get headers => _Headers()
    ..set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
  @override bool get isRedirect => false;
  @override bool get persistentConnection => false;
  @override String get reasonPhrase => 'OK';
  @override List<RedirectInfo> get redirects => const [];
  @override HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone,
           bool? cancelOnError}) =>
      Stream<List<int>>.fromIterable([_bytes]).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);
}

class _Request with _NoSuch implements HttpClientRequest {
  _Request(this.method, this.uri);
  @override final String method;
  @override final Uri uri;
  @override HttpHeaders headers = _Headers();
  @override bool followRedirects = true;
  @override int maxRedirects = 5;
  @override int contentLength = -1;
  @override bool persistentConnection = true;
  @override bool bufferOutput = true;
  @override Encoding encoding = utf8;
  @override void add(List<int> data) {}
  @override void addError(Object e, [StackTrace? s]) {}
  @override Future<void> addStream(Stream<List<int>> s) async {
    await for (final _ in s) {}
  }
  @override Future<HttpClientResponse> close() async => _Response(uri.path);
  @override Future<void> flush() async {}
  @override Future<HttpClientResponse> get done async => _Response(uri.path);
  @override void write(Object? o) {}
  @override void writeAll(Iterable<dynamic> o, [String sep = '']) {}
  @override void writeCharCode(int c) {}
  @override void writeln([Object? o = '']) {}
}

class _Client with _NoSuch implements HttpClient {
  @override Future<HttpClientRequest> openUrl(String m, Uri u) async =>
      _Request(m, u);
  @override Future<HttpClientRequest> getUrl(Uri u) async =>
      _Request('GET', u);
  @override void close({bool force = false}) {}
}

class _Overrides extends HttpOverrides {
  @override HttpClient createHttpClient(SecurityContext? c) => _Client();
}


Future<void> pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: msTheme(Brightness.light), home: home));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
  while (tester.takeException() != null) {}
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _Overrides();
    SharedPreferences.setMockInitialValues({});
  });

  test('correction 9: destination per kind', () {
    expect(notificationDestination('friend_request', actorId: 'u9'),
        'profile');
    expect(notificationDestination('friend_accept', actorId: 'u9'),
        'profile');
    expect(notificationDestination('call', postId: 'm1', actorId: 'u1'),
        'chat');
    expect(notificationDestination('like', postId: 'p1'), 'post');
    expect(notificationDestination('comment', postId: 'p1'), 'post');
    expect(notificationDestination('mention', postId: 'p1'), 'post');
    expect(notificationDestination('badge'), 'premium');
    expect(notificationDestination('giveaway'), 'giveaway');
    expect(notificationDestination('event'), 'events');
    expect(notificationDestination('club'), 'clubs');
  });

  test('correction 9: settings switches really gate notifications', () {
    final s = AppSettings.instance;
    s.notifications = true; s.notifyCalls = true;
    s.notifyFriendRequests = true; s.notifyLikesComments = true;
    expect(s.allowsNotification('call'), isTrue);
    s.notifyCalls = false;
    expect(s.allowsNotification('call'), isFalse);
    expect(s.allowsNotification('friend_request'), isTrue);
    s.notifications = false;
    expect(s.allowsNotification('friend_request'), isFalse);
    s.notifications = true; s.notifyCalls = true;
  });

  testWidgets('correction 9: friend request tap opens profile',
      (tester) async {
    await pump(tester, const NotificationsScreen());
    await tester.tap(find.textContaining('sent you a friend request'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    while (tester.takeException() != null) {}
    expect(find.byType(UserProfileScreen), findsOneWidget);
    expect(find.text('Idowu joy'), findsWidgets);
  });

  testWidgets('correction 9: call tap opens chat conversation',
      (tester) async {
    await pump(tester, const NotificationsScreen());
    await tester.tap(find.textContaining('is voice calling you'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    while (tester.takeException() != null) {}
    expect(find.byType(DmScreen), findsOneWidget);
  });

  testWidgets('correction 9: gear opens real notification settings',
      (tester) async {
    await pump(tester, const NotificationSettingsScreen());
    expect(find.text('Notification settings'), findsOneWidget);
    expect(find.text('Calls'), findsOneWidget);
    expect(find.text('Friend requests'), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(6));
  });

  testWidgets('correction 10: post author tap opens profile (all scopes)',
      (tester) async {
    for (final scope in ['home', 'school', 'class']) {
      await pump(tester, Scaffold(body: PostCard(scope: scope, post: {
        'id': 'p1', 'text': 'from holiness school', 'likes': 8,
        'comments': 1, 'liked': false, 'myReaction': null,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
        'author': {'id': 'a1', 'name': 'Segz', 'avatar': '',
          'school': 'Holiness Foundation College, Saki',
          'class_level': 'SSS 2'},
      })));
      await tester.tap(find.text('Segz').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      while (tester.takeException() != null) {}
      expect(find.byType(UserProfileScreen), findsOneWidget,
          reason: 'scope $scope author tap must open profile');
    }
  });

  testWidgets('correction 10: comment author tap opens profile',
      (tester) async {
    await pump(tester, const CommentsScreen(postId: 'p1'));
    await tester.tap(find.text('Idowu joy').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    while (tester.takeException() != null) {}
    expect(find.byType(UserProfileScreen), findsOneWidget);
  });

  testWidgets('correction 10: chat header tap opens profile',
      (tester) async {
    await pump(tester,
        const DmScreen(userId: 'u9', name: 'Idowu joy'));
    await tester.tap(find.text('Idowu joy').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    while (tester.takeException() != null) {}
    expect(find.byType(UserProfileScreen), findsOneWidget);
  });
}
