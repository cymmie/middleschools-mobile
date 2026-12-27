// Corrections 11-13 (2026-12-27): chat opens at the latest
// message, media preview with caption before send, and message
// actions (reply, forward, copy, report, delete) with swipe to
// reply, forwarded labels and deleted tombstones.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/chats/chats_screen.dart';
import 'package:middleschools/host/crypto_keys.dart';
import 'package:middleschools/host/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _aPriv =
    '{"kty":"EC","crv":"P-256","x":"AhfmF_C2RDkoJ4-WmZ5pojpPLBUr321s32bluAKC1O0","y":"GUp968uXcS0t2jyoWqh2Wlb0X8dYWZZS8ol8ZTBuV5Q","d":"ERERERERERERERERERERERERERERERERERERERERERE"}';
const _aPub =
    '{"kty":"EC","crv":"P-256","x":"AhfmF_C2RDkoJ4-WmZ5pojpPLBUr321s32bluAKC1O0","y":"GUp968uXcS0t2jyoWqh2Wlb0X8dYWZZS8ol8ZTBuV5Q"}';

// Fake HTTP for the DmScreen opens-at-bottom test: 40 messages
// whose ciphertext cannot decrypt here, so every bubble is the
// restoring row. Height is real, so scroll extent is real.
List<Map<String, dynamic>> _dmMessages = [];
Map<String, dynamic> _payload(String path) {
  if (path == '/api/messages/u1') {
    return {'messages': _dmMessages, 'online': true, 'typing': false};
  }
  if (path == '/api/friends') return {'friends': []};
  return <String, dynamic>{};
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
  _Response(String path) : _bytes = utf8.encode(jsonEncode(_payload(path)));
  final List<int> _bytes;
  @override
  int get statusCode => 200;
  @override
  int get contentLength => _bytes.length;
  @override
  HttpHeaders get headers => _Headers()
    ..set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
  @override
  bool get isRedirect => false;
  @override
  bool get persistentConnection => false;
  @override
  String get reasonPhrase => 'OK';
  @override
  List<RedirectInfo> get redirects => const [];
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.fromIterable([_bytes]).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);
}

class _Request with _NoSuch implements HttpClientRequest {
  _Request(this.method, this.uri);
  @override
  final String method;
  @override
  final Uri uri;
  @override
  HttpHeaders headers = _Headers();
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  int contentLength = -1;
  @override
  bool persistentConnection = true;
  @override
  bool bufferOutput = true;
  @override
  Encoding encoding = utf8;
  @override
  void add(List<int> data) {}
  @override
  void addError(Object e, [StackTrace? s]) {}
  @override
  Future<void> addStream(Stream<List<int>> s) async {
    await for (final _ in s) {}
  }

  @override
  Future<HttpClientResponse> close() async => _Response(uri.path);
  @override
  Future<void> flush() async {}
  @override
  Future<HttpClientResponse> get done async => _Response(uri.path);
  @override
  void write(Object? o) {}
  @override
  void writeAll(Iterable<dynamic> o, [String sep = '']) {}
  @override
  void writeCharCode(int c) {}
  @override
  void writeln([Object? o = '']) {}
}

class _Client with _NoSuch implements HttpClient {
  @override
  Future<HttpClientRequest> openUrl(String m, Uri u) async =>
      _Request(m, u);
  @override
  Future<HttpClientRequest> getUrl(Uri u) async => _Request('GET', u);
  @override
  void close({bool force = false}) {}
}

class _Overrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? c) => _Client();
}

Future<void> pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: msTheme(Brightness.light),
      home: home));
  await tester.pump();
  while (tester.takeException() != null) {}
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _Overrides();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('com.llfbandit.record/messages'),
            (call) async => null);
    final ks = KeyService.instance;
    ks.current = ks.parseSaved(
        jsonEncode({'priv': jsonDecode(_aPriv), 'pub': jsonDecode(_aPub)}));
    ks.history = [];
  });

  test('correction 13: forwarded count parses and builds', () {
    final sent = textPayload('Notes', forwarded: 3);
    expect(jsonDecode(sent),
        {'kind': 'text', 'text': 'Notes', 'forwarded': 3});
    expect(parseChatPayload(sent).forwarded, 3);
    expect(parseChatPayload(textPayload('Plain')).forwarded, 0);
    expect(jsonDecode(textPayload('Plain')),
        {'kind': 'text', 'text': 'Plain'});
    final media = mediaPayload(
        kind: 'image',
        mediaKey: 'enc/a.bin',
        iv: 'AQID',
        mime: 'image/jpeg',
        caption: 'Page 42',
        forwarded: 6);
    final p = parseChatPayload(media);
    expect(p.forwarded, 6);
    expect(p.caption, 'Page 42');
    expect(parseChatPayload(stickerPayload('books', forwarded: 1))
        .forwarded, 1);
  });

  test('forwarded post card payload parses, previews, never raw JSON', () {
    final sent = postPayload(postId: 'post1', title: 'Hello class',
        authorId: 'u1', authorName: 'Ada',
        authorAvatar: '/media/a.jpg', media: '/media/x.jpg',
        thumb: '/media/x.jpg', forwarded: 1);
    expect(jsonDecode(sent), {
      'kind': 'post', 'postId': 'post1', 'title': 'Hello class',
      'author': {'id': 'u1', 'name': 'Ada', 'avatar': '/media/a.jpg'},
      'authorName': 'Ada', 'media': '/media/x.jpg',
      'thumb': '/media/x.jpg', 'forwarded': 1});
    final p = parseChatPayload(sent);
    expect(p.kind, 'post');
    expect(p.postId, 'post1');
    expect(p.postTitle, 'Hello class');
    expect(p.postAuthorName, 'Ada');
    expect(p.postThumb, '/media/x.jpg');
    expect(p.forwarded, 1);
    expect(payloadPreview(sent), 'Shared post: Hello class');
  });

  test('correction 13: forwarded label wording', () {
    expect(forwardedLabel(0), '');
    expect(forwardedLabel(1), 'Forwarded');
    expect(forwardedLabel(4), 'Forwarded');
    expect(forwardedLabel(5), 'Forwarded many times');
    expect(forwardedLabel(9), 'Forwarded many times');
  });

  test('correction 13: reply payload carries name and text', () {
    const quote = (name: 'Mercy', text: 'Did you copy the notes?');
    final sent = textPayload('Yes, page 42', reply: quote);
    expect(jsonDecode(sent), {
      'kind': 'text',
      'text': 'Yes, page 42',
      'reply': {'name': 'Mercy', 'text': 'Did you copy the notes?'},
    });
    final p = parseChatPayload(sent);
    expect(p.replyName, 'Mercy');
    expect(p.replyText, 'Did you copy the notes?');
    final media = mediaPayload(
        kind: 'video',
        mediaKey: 'enc/v.bin',
        iv: 'AQID',
        mime: 'video/mp4',
        caption: 'Practical',
        reply: quote);
    final mp = parseChatPayload(media);
    expect(mp.replyName, 'Mercy');
    expect(mp.caption, 'Practical');
    expect(parseChatPayload(stickerPayload('books', reply: quote))
        .replyText, 'Did you copy the notes?');
  });

  test('correction 12: caption preview uses caption text', () {
    final media = mediaPayload(
        kind: 'image',
        mediaKey: 'enc/a.bin',
        iv: 'AQID',
        mime: 'image/jpeg',
        caption: '  My assignment  ');
    expect(payloadPreview(media), 'My assignment');
    expect(
        payloadPreview(mediaPayload(
            kind: 'image',
            mediaKey: 'enc/a.bin',
            iv: 'AQID',
            mime: 'image/jpeg')),
        'Photo');
  });

  test('correction 13: deleted row detection', () {
    expect(isDeletedMessage({'deleted': true}), isTrue);
    expect(isDeletedMessage({'deleted': 1}), isTrue);
    expect(isDeletedMessage({'deleted': false}), isFalse);
    expect(isDeletedMessage({}), isFalse);
  });

  testWidgets('correction 13: forwarded and tombstone bubbles render',
      (tester) async {
    await pump(
        tester,
        Scaffold(
            body: Builder(
                builder: (c) => Column(children: [
                      mediaBubble(c, textPayload('Hi', forwarded: 1), false),
                      mediaBubble(c, textPayload('Hi', forwarded: 7), true),
                      mediaBubble(
                          c,
                          textPayload('Yes',
                              reply: (name: 'Mercy', text: 'Notes?')),
                          true),
                      deletedBubble(true),
                      deletedBubble(false),
                    ]))));
    expect(find.text('Forwarded'), findsOneWidget);
    expect(find.text('Forwarded many times'), findsOneWidget);
    expect(find.text('Mercy'), findsOneWidget);
    expect(find.text('Notes?'), findsOneWidget);
    expect(find.text('You deleted this message'), findsOneWidget);
    expect(find.text('This message was deleted'), findsOneWidget);
  });

  testWidgets('correction 13: long-press menu items in order',
      (tester) async {
    final tapped = <String>[];
    await pump(
        tester,
        Scaffold(
            body: Builder(
                builder: (c) => Center(
                    child: FilledButton(
                        onPressed: () => showMessageActions(c,
                            onReply: () => tapped.add('Reply'),
                            onForward: () => tapped.add('Forward'),
                            onCopy: () => tapped.add('Copy'),
                            onReport: () => tapped.add('Report'),
                            onDelete: () => tapped.add('Delete')),
                        child: const Text('Open'))))));
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (final label in ['Reply', 'Forward', 'Copy', 'Report', 'Delete']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    final ys = [
      for (final label in ['Reply', 'Forward', 'Copy', 'Report', 'Delete'])
        tester.getTopLeft(find.text(label)).dy
    ];
    expect(ys, orderedEquals([...ys]..sort()));
    await tester.tap(find.text('Forward'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tapped, ['Forward']);
  });

  testWidgets('correction 13: swipe right replies, bubble stays',
      (tester) async {
    var replies = 0;
    await pump(
        tester,
        Scaffold(
            body: ListView(children: [
          SwipeToReply(
              swipeKey: const ValueKey('swipe-test'),
              onReply: () => replies++,
              child: Container(
                  height: 60,
                  color: Colors.white,
                  child: const Text('Swipe me'))),
        ])));
    await tester.drag(find.text('Swipe me'), const Offset(220, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(replies, 1);
    expect(find.text('Swipe me'), findsOneWidget);
  });

  testWidgets('correction 12: media preview caption, send and cancel',
      (tester) async {
    final captionCtl = TextEditingController();
    var sent = 0;
    var cancelled = 0;
    Widget preview(PickedMedia m) => Scaffold(
        body: ChatMediaPreview(
            media: m,
            captionCtl: captionCtl,
            onCancel: () => cancelled++,
            onSend: () => sent++));
    // Video: placeholder area with name, caption field, no send yet.
    await pump(
        tester,
        preview((path: '/tmp/clip.mp4', name: 'clip.mp4',
            mime: 'video/mp4', kind: 'video', duration: null)));
    expect(find.text('clip.mp4'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-media-caption')),
        findsOneWidget);
    expect(sent, 0);
    await tester.enterText(
        find.byKey(const ValueKey('chat-media-caption')), 'Physics practical');
    await tester.tap(find.byKey(const ValueKey('chat-media-send')));
    await tester.pump();
    expect(sent, 1);
    expect(captionCtl.text, 'Physics practical');
    // File: name shown, cancel clears without sending.
    await pump(
        tester,
        preview((path: '/tmp/notes.pdf', name: 'notes.pdf',
            mime: 'application/pdf', kind: 'file', duration: null)));
    expect(find.text('notes.pdf'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('chat-media-cancel')));
    await tester.pump();
    expect(cancelled, 1);
    expect(sent, 1);
    // Picture: preview area renders from the picked file path.
    await pump(
        tester,
        preview((path: '/tmp/photo.jpg', name: 'photo.jpg',
            mime: 'image/jpeg', kind: 'image', duration: null)));
    expect(find.byType(Image), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-media-caption')),
        findsOneWidget);
  });

  testWidgets('correction 13: reply bar shows quote and cancels',
      (tester) async {
    var cancelled = 0;
    await pump(
        tester,
        Scaffold(
            body: ReplyQuoteBar(
                quote: (name: 'Mercy', text: 'Did you copy the notes?'),
                onCancel: () => cancelled++)));
    expect(find.text('Mercy'), findsOneWidget);
    expect(find.text('Did you copy the notes?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('reply-cancel')));
    await tester.pump();
    expect(cancelled, 1);
  });

  testWidgets('correction 13: forward sheet multi-selects friends',
      (tester) async {
    List<Map<String, dynamic>>? picked;
    await pump(
        tester,
        Scaffold(
            body: ForwardSheet(friends: [
          {'id': 'u1', 'name': 'Mercy Ogunyinka', 'avatar': '',
           'school': 'Saki Secondary School', 'publicKey': 'key1'},
          {'id': 'u2', 'name': 'Nathan Adeyemi', 'avatar': '',
           'school': 'Saki Secondary School', 'publicKey': 'key2'},
          {'id': 'u3', 'name': 'Segz Bello', 'avatar': '',
           'school': 'Saki Secondary School', 'publicKey': null},
        ], onSend: (sel) => picked = sel)));
    expect(find.text('Forward to'), findsOneWidget);
    // v0.3.17 plain chats: no public key needed, every friend can
    // be forwarded to, including one who never opened encrypted chat.
    expect(find.text('Has not opened encrypted chat yet'), findsNothing);
    await tester.tap(find.text('Mercy Ogunyinka'));
    await tester.pump();
    await tester.tap(find.text('Nathan Adeyemi'));
    await tester.pump();
    await tester.tap(find.text('Segz Bello'));
    await tester.pump();
    expect(find.text('Forward to 3 friends'), findsOneWidget);
    await tester.tap(find.text('Forward to 3 friends'));
    await tester.pump();
    expect(picked?.map((f) => f['id']), ['u1', 'u2', 'u3']);
  });

  testWidgets('correction 13: delete dialog scopes by owner',
      (tester) async {
    String? result;
    Widget opener(bool own) => Scaffold(
        body: Builder(
            builder: (c) => Center(
                child: FilledButton(
                    onPressed: () async =>
                        result = await showDeleteMessageDialog(c, own: own),
                    child: const Text('Delete')))));
    await pump(tester, opener(true));
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Delete for me'), findsOneWidget);
    expect(find.text('Delete for everyone'), findsOneWidget);
    await tester.tap(find.text('Delete for everyone'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(result, 'everyone');
    result = null;
    await pump(tester, opener(false));
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Delete for me'), findsOneWidget);
    expect(find.text('Delete for everyone'), findsNothing);
    await tester.tap(find.text('Delete for me'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(result, 'me');
  });

  testWidgets('correction 11: scroll keeper bottom and scrolled-up hold',
      (tester) async {
    final scroll = ChatScroll();
    var count = 60;
    late StateSetter rebuild;
    await pump(
        tester,
        Scaffold(
            body: StatefulBuilder(builder: (c, setState) {
      rebuild = setState;
      return ListView(controller: scroll.controller, children: [
        for (var i = 0; i < count; i++)
          SizedBox(height: 50, child: Text('Message $i')),
      ]);
    })));
    // Opens at the latest message.
    scroll.maybeFollow(grew: true);
    await tester.pump();
    var pos = scroll.controller.position;
    expect(pos.pixels, pos.maxScrollExtent);
    // Student scrolls up: a new message must not move the view.
    scroll.controller.jumpTo(200);
    await tester.pump();
    rebuild(() => count = 61);
    await tester.pump();
    scroll.maybeFollow(grew: true);
    await tester.pump();
    expect(scroll.controller.position.pixels, 200);
    // Back near the bottom: a new message follows down.
    scroll.controller
        .jumpTo(scroll.controller.position.maxScrollExtent - 40);
    await tester.pump();
    rebuild(() => count = 62);
    await tester.pump();
    scroll.maybeFollow(grew: true);
    await tester.pump();
    pos = scroll.controller.position;
    expect(pos.pixels, pos.maxScrollExtent);
    scroll.dispose();
  });

  testWidgets('correction 11: DM opens at latest message bottom',
      (tester) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _dmMessages = [
      for (var i = 0; i < 40; i++)
        {'id': 'm$i', 'fromMe': i.isEven, 'ciphertext': 'bad',
         'iv': 'bad', 'createdAt': now - (40 - i) * 60000,
         'status': 'read'},
    ];
    await pump(tester,
        const DmScreen(userId: 'u1', name: 'Mercy', online: true));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    while (tester.takeException() != null) {}
    final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first);
    final pos = scrollable.position;
    expect(pos.maxScrollExtent, greaterThan(0));
    expect(pos.pixels, closeTo(pos.maxScrollExtent, 1));
    // Dispose the screen so its sync timer stops.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
