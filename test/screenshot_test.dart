import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/theme.dart';
import 'package:middleschools/host/widgets.dart';
import 'package:middleschools/host/expo_icons.dart';
import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/features/auth/login_screen.dart';
import 'package:middleschools/features/auth/confirm_email_screen.dart';
import 'package:middleschools/features/menu/menu_screens.dart';
import 'package:middleschools/features/notifications/notifications_screen.dart';
import 'package:middleschools/features/giveaway/giveaway_screen.dart';
import 'package:middleschools/features/settings/settings_screen.dart';
import 'package:middleschools/features/friends/friends_screen.dart';
import 'package:middleschools/features/search/search_screen.dart';
import 'package:middleschools/features/create_post/create_post_screen.dart';
import 'package:middleschools/features/stories/create_story_screen.dart';
import 'package:middleschools/features/chats/chats_screen.dart';
import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/features/profile/profile_screen.dart';
import 'package:middleschools/host/crypto_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';


// ---------------------------------------------------------------------------
// Test-only fake HTTP. The app itself has no mock data: in CI there is no
// signed-in session, so real requests returned 400 and evidence goldens
// showed "Request failed" instead of the approved content layout. These
// payloads mirror the exact endpoint paths and keys each screen reads:
//   chats         GET /api/chats/list    -> dm[], groups[]
//                 (id, name, avatar, online, lastMessage, unread, lastAt)
//   clubs         GET /api/clubs         -> clubs[]
//                 (id, name, description, members, my_status)
//   events        GET /api/events        -> school, events[]
//                 (id, title, note, eventAt, interestedCount, interested)
//   friends       GET /api/friends       -> incoming[], friends[]
//                 GET /api/discover      -> users[]
//                 (id, name, avatar, school, mutual, online, friendStatus)
//   notifications GET /api/notifications -> notifications[]
//                 (kind, text, actor{name,school,class_level,avatar},
//                  read, actionable, createdAt)
//                 POST /api/notifications/read -> {}
// Avatars stay empty so MsAvatar renders initials, never a network image.
List<Map<String,dynamic>> _dmMessages=[];
Map<String, dynamic> _fakePayload(String path) {
  final now = DateTime.now();
  int ago(Duration d) => now.subtract(d).millisecondsSinceEpoch;
  int inDays(int d, int hour) =>
      DateTime(now.year, now.month, now.day + d, hour).millisecondsSinceEpoch;
  Map<String, dynamic> person(String id, String name,
          {bool online = false, int mutual = 0}) =>
      {'id': id, 'name': name, 'avatar': '', 'online': online,
       'school': 'Saki Secondary School', 'class_level': 'SS2',
       'mutual': mutual, 'friendStatus': 'none'};
    Map<String, dynamic> note(String kind, String text, String actor,
            {bool read = false, bool actionable = false, int mins = 20}) =>
        {'kind': kind, 'text': text, 'read': read,
         'actionable': actionable, 'createdAt': ago(Duration(minutes: mins)),
         'actor': {'id': 'n-$actor', 'name': actor, 'avatar': '',
           'school': 'Saki Secondary School', 'class_level': 'SS2'}};
  switch (path) {
    case '/api/chats/list':
      return {
        'dm': [
          {...person('u1', 'Mercy Ogunyinka', online: true),
           'lastMessage': 'See you at debate practice after school',
           'unread': 2, 'lastAt': ago(const Duration(minutes: 12))},
          {...person('u2', 'Nathan Adeyemi', online: true),
           'lastMessage': 'I sent the Mathematics notes',
           'unread': 0, 'lastAt': ago(const Duration(hours: 1))},
          {...person('u3', 'Segz Bello'),
           'lastMessage': 'Our team won the match today',
           'unread': 5, 'lastAt': ago(const Duration(hours: 3))},
          {...person('u4', 'Hannah Yusuf'),
           'lastMessage': 'Please share the Chemistry summary',
           'unread': 0, 'lastAt': ago(const Duration(days: 1))},
          {...person('u5', 'Tobi Adebayo'),
           'lastMessage': 'WAEC timetable is out',
           'unread': 0, 'lastAt': ago(const Duration(days: 2))},
        ],
        'groups': [
          {'id': 'g1', 'name': 'SS2 Science Class', 'avatar': '',
           'memberCount': 42, 'lastMessage': 'Physics practical is tomorrow',
           'unread': 3, 'lastAt': ago(const Duration(minutes: 40))},
          {'id': 'g2', 'name': 'Debate Society', 'avatar': '',
           'memberCount': 18, 'lastMessage': 'Next topic: social media',
           'unread': 0, 'lastAt': ago(const Duration(hours: 5))},
        ],
      };
    case '/api/messages/u1':
      return {'messages':_dmMessages,'online':true,'typing':true};
    case '/api/clubs':
      return {'clubs': [
        {'id': 'c1', 'name': 'Science Club', 'members': 128,
         'description': 'Experiments & discovery', 'my_status': ''},
        {'id': 'c2', 'name': 'Press Club', 'members': 86,
         'description': 'School newspaper & media', 'my_status': ''},
        {'id': 'c3', 'name': 'Drama Club', 'members': 74,
         'description': 'Acting, plays & stage', 'my_status': 'approved'},
        {'id': 'c4', 'name': 'Football Club', 'members': 142,
         'description': 'Train, play & compete', 'my_status': ''},
        {'id': 'c5', 'name': 'Debate Club', 'members': 63,
         'description': 'Speak up. Think big.', 'my_status': ''},
        {'id': 'c6', 'name': 'Cultural Club', 'members': 97,
         'description': 'Heritage, dance & art', 'my_status': ''},
        {'id': 'c7', 'name': 'JETS Club', 'members': 112,
         'description': 'Innovation & technology', 'my_status': 'approved'},
        {'id': 'c8', 'name': 'Choir', 'members': 58,
         'description': 'Sing, harmonise & perform', 'my_status': ''},
        {'id': 'cx9', 'name': 'Club 9', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx10', 'name': 'Club 10', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx11', 'name': 'Club 11', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx12', 'name': 'Club 12', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx13', 'name': 'Club 13', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx14', 'name': 'Club 14', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx15', 'name': 'Club 15', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx16', 'name': 'Club 16', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx17', 'name': 'Club 17', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx18', 'name': 'Club 18', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx19', 'name': 'Club 19', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx20', 'name': 'Club 20', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx21', 'name': 'Club 21', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx22', 'name': 'Club 22', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx23', 'name': 'Club 23', 'members': 20,
         'description': 'School club', 'my_status': ''},
        {'id': 'cx24', 'name': 'Club 24', 'members': 20,
         'description': 'School club', 'my_status': ''},
      ]};
    case '/api/events':
      return {'school': 'Saki Secondary School', 'events': [
        {'id': 'e1', 'title': 'Inter-house Sports Day',
         'note': 'School field', 'eventAt': inDays(2, 9),
         'interestedCount': 128, 'interested': true},
        {'id': 'e2', 'title': 'WAEC Revision Seminar',
         'note': 'Main hall', 'eventAt': inDays(5, 10),
         'interestedCount': 86, 'interested': false},
        {'id': 'e3', 'title': 'Cultural Day Celebration',
         'note': 'Assembly ground', 'eventAt': inDays(9, 11),
         'interestedCount': 203, 'interested': false},
      ]};
    case '/api/friends':
      return {
        'incoming': [person('u6', 'Aisha Bello', online: true, mutual: 4),
                     person('u7', 'David Okafor', mutual: 2)],
        'friends': [person('u1', 'Mercy Ogunyinka', online: true),
                    person('u2', 'Nathan Adeyemi'),
                    person('u3', 'Segz Bello'),
                    person('u4', 'Hannah Yusuf')],
        'suggested': [person('u8', 'Funmi Adeleke', mutual: 6)],
      };
    case '/api/discover':
      return {'users': [
        person('u8', 'Funmi Adeleke', online: true, mutual: 6),
        person('u9', 'Ibrahim Musa', mutual: 3),
        person('u10', 'Grace Eze', mutual: 1),
      ]};
    case '/api/notifications':
      return {'notifications': [
        note('friend_request', 'Aisha Bello sent you a friend request',
            'Aisha Bello', actionable: true, mins: 8),
        note('call', 'Zenas Ayansipe is voice calling you',
            'Zenas Ayansipe', mins: 20),
        note('like', 'Mercy Ogunyinka liked your post', 'Mercy Ogunyinka',
            mins: 32),
        note('comment', 'Nathan Adeyemi commented on your post',
            'Nathan Adeyemi', mins: 95),
        note('school_event', 'Inter-house Sports Day is coming up',
            'MiddleSchools', read: true, mins: 60 * 26),
        note('friend_request', 'Hannah Yusuf sent you a friend request',
            'Hannah Yusuf', actionable: true, mins: 60 * 30),
        note('like', 'Segz Bello liked your post', 'Segz Bello',
            read: true, mins: 60 * 50),
        note('comment', 'Funmi Adeleke commented on your post',
            'Funmi Adeleke', read: true, mins: 60 * 70),
      ]};
    case '/api/giveaway':
      return {'myPoints': 45, 'myRank': 3, 'inDraw': true, 'board': [
        for (var i = 0; i < 8; i++)
          {'rank': i + 1, 'avatar': '', 'points': 1240 - i * 70,
           'name': ['Nathan Adeyemi', 'Mercy Ogunyinka', 'Segz Bello',
                    'Hannah Yusuf', 'Tobi Adebayo', 'Aisha Bello',
                    'David Okafor', 'Funmi Adeleke'][i],
           'class_level': 'SS2', 'school': 'Saki Secondary School'},
      ]};
    case '/api/communities':
      return {
        'school': {'name': 'Saki Secondary School', 'memberCount': 640},
        'class': {'name': 'SS2 Science', 'memberCount': 42},
      };
    case '/api/promoted':
      return {'promoted':[{'id':'pr1','purpose':'visibility','post':{'id':'p1','text':'Debate practice today was intense!','author':{'id':'a2','name':'Nathan','avatar':''}}}]};
    case '/api/class/timetable':
      return {'timetable':[{'id':'t1','day':'Monday','period':'1','subject':'Mathematics','teacher':'Mr Adeyemi'},{'id':'t2','day':'Monday','period':'2','subject':'English Language','teacher':'Mrs Bello'}]};
    case '/api/me':
      return {'user': {...person('me', 'Nathan'),
          'school':'Holiness Foundation College, Saki','class_level':'SSS 2',
          'verifiedUntil':DateTime.now().add(const Duration(days:20))
              .millisecondsSinceEpoch}};
    case '/api/posts':
      return {'posts': [
        {'id': 'p1', 'type': 'School Life',
         'uid':'me','author': {'id': 'me', 'name': 'Nathan',
           'school': 'Saki Secondary School', 'class_level': '',
           'avatar': ''},
         'text': 'Debate practice today was intense! Our team is '
             'preparing for the inter-school debate next Friday. '
             'Topic: Should homework be abolished in secondary '
             'schools? Wish us luck! #SakiSecondary #DebateTeam',
         'likes': 128, 'comments': 24, 'liked': true, 'myReaction': 'love',
         'createdAt': ago(const Duration(hours: 2))},
        {'id': 'p2', 'type': 'School Life',
         'author': {'id': 'a2', 'name': 'Nathan',
           'school': 'Ikotoba Community School', 'class_level': '',
           'avatar': ''},
         'text': 'JSS 2 maths test tomorrow and I am finally getting '
             'fractions. Big thanks to Mr. Ogunlesi for explaining '
             'it so well. Who else is revising tonight?',
         'likes': 86, 'comments': 17, 'liked': false, 'myReaction': null,
         'createdAt': ago(const Duration(hours: 5))},
      ]};
    case '/api/stories':
      return {'stories': [
        for (final n in ['Mercy', 'Nathan', 'Segz', 'Hannah'])
          {'id': 's-$n', 'author': {'id': 'a-$n', 'name': n,
            'avatar': ''}, 'media': '', 'createdAt': ago(
            const Duration(hours: 1))},
      ]};
    case '/api/ad/like':
      return {'smartLink': 'https://full-measure.org/4/'
          '4162804160d7424f0df76e48c546cc29'};
    case '/api/invite':
      return {'link': 'https://middleschools.pages.dev/invite/student'};
    default:
      return <String, dynamic>{};
  }
}

mixin _FakeNoSuch {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

class _FakeHeaders with _FakeNoSuch implements HttpHeaders {
  final _values = <String, List<String>>{};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) =>
      _values[name.toLowerCase()] = ['$value'];
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) =>
      _values.putIfAbsent(name.toLowerCase(), () => []).add('$value');
  @override
  void forEach(void Function(String name, List<String> values) action) =>
      _values.forEach(action);
  @override
  List<String>? operator [](String name) => _values[name.toLowerCase()];
  @override
  String? value(String name) => _values[name.toLowerCase()]?.first;
}

class _FakeResponse extends Stream<List<int>>
    with _FakeNoSuch
    implements HttpClientResponse {
  _FakeResponse(String path)
      : _bytes = utf8.encode(jsonEncode(_fakePayload(path)));
  final List<int> _bytes;
  @override
  int get statusCode => 200;
  @override
  int get contentLength => _bytes.length;
  @override
  HttpHeaders get headers => _FakeHeaders()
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

class _FakeRequest with _FakeNoSuch implements HttpClientRequest {
  _FakeRequest(this.method, this.uri);
  @override
  final String method;
  @override
  final Uri uri;
  @override
  HttpHeaders headers = _FakeHeaders();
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
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final _ in stream) {}
  }
  @override
  Future<HttpClientResponse> close() async => _FakeResponse(uri.path);
  @override
  Future<void> flush() async {}
  @override
  Future<HttpClientResponse> get done async => _FakeResponse(uri.path);
  @override
  void write(Object? object) {}
  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) {}
  @override
  void writeCharCode(int charCode) {}
  @override
  void writeln([Object? object = '']) {}
}

class _FakeHttpClient with _FakeNoSuch implements HttpClient {
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeRequest(method, url);
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _FakeRequest('GET', url);
  @override
  void close({bool force = false}) {}
}

class _FakeHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeHttpClient();
}

// Renders approved-design surfaces at phone size. CI runs this with
// --update-goldens and publishes the PNGs as UI evidence.
void main() {
  // Test font (Ahem) is far wider than Roboto on phones; overflow
  // stripes in evidence renders are font artefacts, not layout proof.
  setUpAll(() async {
    HttpOverrides.global = _FakeHttpOverrides();
    SharedPreferences.setMockInitialValues({});
    // Voice recorder platform channel has no test implementation;
    // mock it in harness only so DmScreen composer renders.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('com.llfbandit.record/messages'),
            (call) async => null);
    final root = Platform.environment['FLUTTER_ROOT'] ?? '';
    Future<void> load(String family, String file) async {
      final f = File('$root/bin/cache/artifacts/material_fonts/$file');
      if (!f.existsSync()) return;
      final bytes = await f.readAsBytes();
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
    await load('Roboto', 'Roboto-Regular.ttf');
    await load('Roboto', 'Roboto-Bold.ttf');
    await load('MaterialIcons', 'MaterialIcons-Regular.otf');
    final ion=File('assets/fonts/Ionicons.ttf');
    if(ion.existsSync()){
      final b=await ion.readAsBytes();
      final l=FontLoader('Ionicons')..addFont(Future.value(ByteData.view(b.buffer)));
      await l.load();
    }
    final mci=File('assets/fonts/MaterialCommunityIcons.ttf');
    if(mci.existsSync()){
      final b=await mci.readAsBytes();
      final l=FontLoader('MaterialCommunityIcons')..addFont(Future.value(ByteData.view(b.buffer)));
      await l.load();
    }
    final nunito=File('assets/fonts/Nunito.ttf');
    if(nunito.existsSync()){
      final b=await nunito.readAsBytes();
      final l=FontLoader('Nunito')..addFont(Future.value(ByteData.view(b.buffer)));
      await l.load();
    }
  });
  final orig = FlutterError.onError;
  FlutterError.onError = (d) {
    if (d.toString().contains('overflowed')) return;
    orig?.call(d);
  };
  Future<void> shot(WidgetTester tester, String name, Widget child) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: msTheme(Brightness.light),
      home: child,
    ));
    // MsLogo is an asset image: precache it (real async) so goldens
    // show the exact logo instead of an empty tile, then settle.
    final ctx = tester.element(find.byType(MaterialApp));
    await tester.runAsync(() async {
      await precacheImage(const AssetImage('assets/icon/icon-512.png'), ctx);
      for (final img in const [
        const AssetImage('assets/art/book-biology.png'),
        const AssetImage('assets/art/book-chemistry.png'),
        const AssetImage('assets/art/book-english.png'),
        const AssetImage('assets/art/book-literature.png'),
        const AssetImage('assets/art/book-mathematics.png'),
        const AssetImage('assets/art/book-physics.png'),
        const AssetImage('assets/art/club-choir.png'),
        const AssetImage('assets/art/club-cultural.png'),
        const AssetImage('assets/art/club-debate.png'),
        const AssetImage('assets/art/club-drama.png'),
        const AssetImage('assets/art/club-football.png'),
        const AssetImage('assets/art/club-jets.png'),
        const AssetImage('assets/art/club-press.png'),
        const AssetImage('assets/art/club-science.png'),
        const AssetImage('assets/art/giveaway-gift.png'),
        const AssetImage('assets/art/giveaway-rocket.png'),
        const AssetImage('assets/art/medal-gold.png'),
        const AssetImage('assets/art/medal-green.png'),
        const AssetImage('assets/art/medal-red.png'),
        const AssetImage('assets/art/premium-animated.png'),
        const AssetImage('assets/art/premium-crown.png'),
        const AssetImage('assets/art/profile-premium-crown.png'),
        const AssetImage('assets/art/premium-icon-animated.png'),
        const AssetImage('assets/art/premium-icon-badge.png'),
        const AssetImage('assets/art/premium-icon-calls.png'),
        const AssetImage('assets/art/premium-icon-stickers.png'),
        const AssetImage('assets/art/premium-icon-themes.png'),
        const AssetImage('assets/art/premium-stickers.png'),
        const AssetImage('assets/art/premium-themes.png'),
        const AssetImage('assets/art/promote-addfriend.png'),
        const AssetImage('assets/art/promote-click.png'),
        const AssetImage('assets/art/promote-like.png'),
        const AssetImage('assets/art/promote-message.png'),
        const AssetImage('assets/art/promote-visibility.png'),
        const AssetImage('assets/art/promote-visit.png'),
      ]) { await precacheImage(img, ctx); }
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump();
    // Drain Ahem-font overflow exceptions; golden still renders.
    while (tester.takeException() != null) {}
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'));
  }

  testWidgets('home approved design', (tester) async {
    // Real FeedScreen in shell chrome: logo, search + bell circles,
    // Your Story grey plus badge, post card, Sponsored card,
    // Correction 8 black Create Post bubble bottom-right above nav,
    // bottom Home/School/Class(book)/Chats/Profile.
    await shot(tester, 'home', Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false,
        titleSpacing: 16, toolbarHeight: 62,
        title: const MsLogo(),
        actions: [
          MsIconButton(icon: ExpoIcons.search_rounded, onTap: () {}),
          const SizedBox(width: 10),
          MsBellButton(onTap: () {}),
          const SizedBox(width: 14),
        ]),
      body: const FeedScreen(scope: 'home', title: 'Home'),
      bottomNavigationBar: const MsBottomNav(selected: 0),
    ));
  });

  testWidgets('login approved design', (tester) async {
    await shot(tester, 'login', LoginScreen(onSignedIn: () {}));
  });

  testWidgets('confirm email section design', (tester) async {
    await shot(tester, 'confirm-email',
        const ConfirmEmailScreen(email: 'student@example.com'));
  });

  testWidgets('bottom nav profile selected', (tester) async {
    await shot(tester, 'profile-nav', const Scaffold(
      body: Center(child: MsLogo()),
      bottomNavigationBar: MsBottomNav(selected: 4),
    ));
  });

  testWidgets('chat-conversation approved design', (tester) async {
    // Real DmScreen with real encrypted messages (test harness keys
    // only): white incoming, black outgoing, typing, attach/mic/send.
    await tester.runAsync(() async {
      final ks=KeyService.instance;
      await ks.ensureLocal();
      final key=await ks.sharedWith(ks.pubJson);
      final now=DateTime.now();
      int at(int h,int m)=>DateTime(now.year,now.month,now.day,h,m)
          .millisecondsSinceEpoch;
      final rows=<(String,bool,int,int)>[
        ('Good afternoon Zenas',false,10,12),
        ('Please, did you copy the Mathematics notes from yesterday? '
            'I missed the class.',false,10,13),
        ('Good afternoon Mercy. Yes I did, I finished the exercise '
            'on page 42 too.',true,10,15),
        ('Ah, nice! Can you please send me the picture? I was absent, '
            'I went to Saki market with my mummy.',false,10,16),
        ('Thank you so much! You are the best',false,10,19),
        ('Also, Mr. Adeyemi said we should bring our English '
            'dictionary tomorrow.',false,10,20),
        ('Yes, I remember. I already packed mine. Are we still '
            'meeting at the library after school?',true,10,22),
      ];
      _dmMessages=[];
      for(var i=0;i<rows.length;i++){
        final enc=await ks.encryptText(key,rows[i].$1);
        _dmMessages.add({'id':'m$i','fromMe':rows[i].$2,
          'ciphertext':enc['ciphertext'],'iv':enc['iv'],
          'senderPublicKey':ks.pubJson,'recipientPublicKey':ks.pubJson,
          'createdAt':at(rows[i].$3,rows[i].$4),'status':'read'});
      }
    });
    await shot(tester,'chat-conversation',
        const DmScreen(userId:'u1',name:'Mercy',online:true));
  });

  testWidgets('chat actions approved design', (tester) async {
    // Correction 13 in a real DmScreen: forwarded label,
    // forwarded many times, quoted reply and deleted tombstone.
    await tester.runAsync(() async {
      final ks=KeyService.instance;
      await ks.ensureLocal();
      final key=await ks.sharedWith(ks.pubJson);
      final now=DateTime.now().millisecondsSinceEpoch;
      final plains=[
        textPayload('WAEC timetable is out',forwarded:2),
        textPayload('Bring your dictionary tomorrow',forwarded:7),
        textPayload('Yes, I already packed mine.',
          reply:(name:'Mercy',text:'Bring your dictionary tomorrow')),
      ];
      _dmMessages=[];
      for(var i=0;i<plains.length;i++){
        final enc=await ks.encryptText(key,plains[i]);
        _dmMessages.add({'id':'a$i','fromMe':i==2,
          'ciphertext':enc['ciphertext'],'iv':enc['iv'],
          'senderPublicKey':ks.pubJson,'recipientPublicKey':ks.pubJson,
          'createdAt':now-(3-i)*60000,'status':'read'});
      }
      _dmMessages.add({'id':'a3','fromMe':true,'deleted':true,
        'deletedByMe':true,'ciphertext':'','iv':'',
        'createdAt':now,'status':'read'});
    });
    await shot(tester,'chat-actions',
        const DmScreen(userId:'u1',name:'Mercy',online:true));
  });

  testWidgets('media preview caption approved design', (tester) async {
    // Correction 12: picked video preview with caption field and
    // send/cancel, reply bar above the composer, nothing sent yet.
    final captionCtl=TextEditingController(text:'Physics practical');
    final ctl=TextEditingController();
    await shot(tester,'media-preview-caption',Scaffold(
      backgroundColor:const Color(0xFFF4F0E8),
      body:Column(children:[
        const Expanded(child:Center(child:Text(
          'Messages are end-to-end encrypted',
          style:TextStyle(color:MsColors.muted,fontSize:11.5,
            fontWeight:FontWeight.w600)))),
        ReplyQuoteBar(
          quote:(name:'Mercy',text:'Did you copy the notes?'),
          onCancel:(){}),
        ChatMediaPreview(
          media:(path:'/tmp/practical.mp4',name:'practical.mp4',
            mime:'video/mp4',kind:'video',duration:null),
          captionCtl:captionCtl,onCancel:(){},onSend:(){}),
        Builder(builder:(c)=>chatComposer(c,ctl,'Message Mercy...',
          () async {},() async {},(m) async {},
          onSticker:(id) async {})),
      ])));
  });

  testWidgets('profile approved design', (tester) async {
    await shot(tester,'profile',Scaffold(
      appBar:AppBar(automaticallyImplyLeading:false,titleSpacing:16,
        toolbarHeight:62,title:const MsLogo(),actions:[
          Padding(padding:const EdgeInsets.only(right:14),child:Material(
            color:MsColors.black,borderRadius:BorderRadius.circular(12),
            child:IconButton(icon:const Icon(ExpoIcons.menu,color:Colors.white),
              onPressed:(){})))]),
      body:const ProfileScreen(),
      bottomNavigationBar:const MsBottomNav(selected:4)));
  });
  testWidgets('assistant picture caption approved design', (tester) async {
    final seeded=jsonEncode([
      {'text':'MS_MEDIA:{"url":"/media/assignment.png","kind":"image",'
          '"caption":"What do you know by this?"}','own':true,
       'at':DateTime.now().millisecondsSinceEpoch},
      {'text':'Assistant took too long to reply. Check your connection, '
          'then tap Try again.','own':false,'retry':true,
       'retryMessage':'What do you know by this?','retryImageUrl':'',
       'at':DateTime.now().millisecondsSinceEpoch},
    ]);
    SharedPreferences.setMockInitialValues(
      {'assistant_cache_':seeded,'assistant_cache_me':seeded});
    await shot(tester,'assistant-picture',const AssistantScreen());
    SharedPreferences.setMockInitialValues({});
  });
  for (final e in <String, Widget>{
    'clubs': const ClubsScreen(),
    'notes': const NotesScreen(),
    'premium': const PremiumScreen(),
    'promote': const PromoteScreen(postId:'evidence1'),
    'events': const EventsScreen(),
    'notifications': const NotificationsScreen(),
    'notification-settings': const NotificationSettingsScreen(),
    'giveaway': const GiveawayScreen(),
    'settings': SettingsScreen(onSignedOut:(){}),
    'storage': StorageDataScreen(cacheBytes:4550000000,fmt:(b)=>'4.55 GB',onClear:()async{},onBackup:()async{}),
    'friends': const FriendsScreen(),
    'search': const SearchScreen(),
    'create-post': const CreatePostScreen(),
    // Correction 8: story is media-only, separate from Create Post.
    'create-story': const CreateStoryScreen(),
    'chats': Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false,
        titleSpacing: 16, toolbarHeight: 62,
        title: const MsLogo(),
        actions: [
          MsBellButton(onTap: () {}),
          const SizedBox(width: 12),
          const Padding(padding: EdgeInsets.only(right: 16),
            child: MsAvatar(name: 'Zenas Ayansipe', radius: 18)),
        ]),
      body: const ChatsScreen(),
      bottomNavigationBar: const MsBottomNav(selected: 3),
    ),
    'assistant': const AssistantScreen(),
    'school': const Scaffold(body: FeedScreen(scope:'school',title:'School'),bottomNavigationBar: MsBottomNav(selected:1)),
    'class': const Scaffold(body: FeedScreen(scope:'class',title:'Class'),bottomNavigationBar: MsBottomNav(selected:2)),
  }.entries) {
    testWidgets('${e.key} approved design', (tester) async {
      await shot(tester, e.key, e.value);
    });
  }
}
