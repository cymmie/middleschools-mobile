// Corrections 7-8 (2026-12-27): Like never refreshes the feed;
// Create Post is separate from Create Story (story media only);
// Home bubble button above the bottom navigation opens Create Post.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/features/stories/create_story_screen.dart';
import 'package:middleschools/host/theme.dart';
import 'package:middleschools/host/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

int postsRequests = 0;
int reactRequests = 0;

Map<String, dynamic> payload(String path) {
  switch (path) {
    case '/api/posts':
      postsRequests++;
      return {'posts': [
        {'id': 'p1', 'type': 'School Life',
         'author': {'id': 'a1', 'name': 'Segz',
           'school': 'Holiness Foundation College, Saki',
           'class_level': '', 'avatar': ''},
         'text': 'from holiness school', 'likes': 8, 'comments': 0,
         'liked': false, 'myReaction': null,
         'createdAt': DateTime.now()
             .subtract(const Duration(days: 14)).millisecondsSinceEpoch},
      ]};
    case '/api/stories':
      return {'stories': []};
    case '/api/ad/like':
      return {'smartLink': 'https://example.org/ad'};
    default:
      if (path.contains('/react')) {
        reactRequests++;
        return {'likes': 9, 'myReaction': 'love'};
      }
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

Future<void> pumpHome(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: msTheme(Brightness.light),
    home: const Scaffold(
      body: FeedScreen(scope: 'home', title: 'Home'),
      bottomNavigationBar: MsBottomNav(selected: 0),
    ),
  ));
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
  setUp(() { postsRequests = 0; reactRequests = 0; });

  testWidgets('correction 7: Like updates in place, feed never reloads',
      (tester) async {
    await pumpHome(tester);
    expect(find.text('8'), findsOneWidget);
    final before = postsRequests;
    await tester.tap(find.text('8'));
    await tester.pump();
    // Optimistic: count is 9 immediately, same screen, no reload.
    expect(find.text('9'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(reactRequests, 1);
    expect(postsRequests, before,
        reason: 'Like must not refetch/refresh the whole feed');
    expect(find.text('9'), findsOneWidget);
    expect(find.text('from holiness school'), findsOneWidget);
  });

  testWidgets('correction 8: Home bubble above bottom nav opens Create Post',
      (tester) async {
    final handle=tester.ensureSemantics();
    await pumpHome(tester);
    final bubble = find.bySemanticsLabel('Create post');
    expect(bubble, findsOneWidget);
    final rect = tester.getRect(bubble);
    // Bottom-right, above the bottom navigation bar.
    expect(rect.right, greaterThan(390 - 90));
    expect(rect.bottom, lessThan(844 - 60));
    await tester.tap(bubble);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    while (tester.takeException() != null) {}
    expect(find.text('Create Post'), findsOneWidget);
    handle.dispose();
    expect(find.text('Create Story'), findsNothing);
  });

  testWidgets('correction 8: Your Story opens media-only Create Story',
      (tester) async {
    await pumpHome(tester);
    await tester.tap(find.text('Your Story'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    while (tester.takeException() != null) {}
    expect(find.byType(CreateStoryScreen), findsOneWidget);
    expect(find.text('Create Story'), findsOneWidget);
    expect(find.text('Picture'), findsOneWidget);
    expect(find.text('Video'), findsOneWidget);
    expect(find.text('Post Story'), findsOneWidget);
    // None of the Create Post machinery may leak into Story.
    expect(find.text('Study Group'), findsNothing);
    expect(find.text('Achievement'), findsNothing);
    expect(find.text('Tag Friend'), findsNothing);
    expect(find.text('Share something with students...'), findsNothing);
  });
}
