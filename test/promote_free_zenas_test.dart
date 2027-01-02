// Correction 5 (build150): Zenas's own account promotes free
// on mobile too. The backend freePromote flag alone switches
// the Promote screen to Free durations and a Promote free
// button; submitting goes live with no payment link launch.
// Every other account keeps the normal prices and Flutterwave
// link flow. No network: fake shared client, mocked launcher.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'package:middleschools/features/menu/menu_screens.dart'
    show PromoteScreen;
import 'package:middleschools/host/api_client.dart';

class _FakeController extends PlatformWebViewController
    with MockPlatformInterfaceMixin {
  _FakeController() : super.implementation(
            const PlatformWebViewControllerCreationParams());
  @override
  Future<void> loadRequest(LoadRequestParams params) async {}
  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> setBackgroundColor(Color color) async {}
  @override
  Future<void> setPlatformNavigationDelegate(
      PlatformNavigationDelegate handler) async {}
}
class _FakeDelegate extends PlatformNavigationDelegate
    with MockPlatformInterfaceMixin {
  _FakeDelegate() : super.implementation(
            const PlatformNavigationDelegateCreationParams());
  @override
  Future<void> setOnNavigationRequest(
      NavigationRequestCallback cb) async {}
  @override
  Future<void> setOnProgress(ProgressCallback cb) async {}
}
class _FakeWidget extends PlatformWebViewWidget
    with MockPlatformInterfaceMixin {
  _FakeWidget() : super.implementation(
            PlatformWebViewWidgetCreationParams(
                controller: _FakeController()));
  @override
  Widget build(BuildContext context) =>
      const SizedBox.expand(child: Text('fake-webview'));
}
class _FakePlatform extends WebViewPlatform with MockPlatformInterfaceMixin {
  @override
  PlatformWebViewController createPlatformWebViewController(
          PlatformWebViewControllerCreationParams params) =>
      _FakeController();
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
          PlatformNavigationDelegateCreationParams params) =>
      _FakeDelegate();
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
          PlatformWebViewWidgetCreationParams params) =>
      _FakeWidget();
}

void main() {
  WebViewPlatform.instance = _FakePlatform();
  final requests = <Map>[];
  final launches = <String>[];
  Map checkoutResponse = {};

  void install({required bool free}) {
    requests.clear();
    launches.clear();
    ApiClient.instance.user = {
      'id': free ? 'zenas-1' : 'student-1',
      'name': free ? 'Zenas Ayansipe' : 'Nathan Test',
      'freePromote': free,
    };
    ApiClient.instance.cookie = 'ms_session=test';
    ApiClient.instance.debugSetClient(MockClient((req) async {
      if (req.body.isNotEmpty) {
        try {
          requests.add(jsonDecode(req.body) as Map);
        } catch (_) {}
      }
      return http.Response(jsonEncode(checkoutResponse), 200,
          headers: {'content-type': 'application/json'});
    }));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'),
            (call) async {
      if (call.method == 'canLaunch') return true;
      if (call.method == 'launch') {
        launches.add('${(call.arguments as Map)['url']}');
        return true;
      }
      return null;
    });
  }

  Future<void> pumpPromote(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
        const MaterialApp(home: PromoteScreen(postId: 'post-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    ApiClient.instance.debugSetClient(http.Client());
    ApiClient.instance.user = null;
    ApiClient.instance.cookie = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'), null);
  });

  testWidgets('Zenas account: Free durations, Promote free, live '
      'with no payment launch', (tester) async {
    checkoutResponse = {
      'ok': true,
      'free': true,
      'status': 'active',
      'amount': 0,
      'message': 'Promotion is live free for your account.',
    };
    install(free: true);
    await pumpPromote(tester);

    expect(find.text('Free for your account'), findsWidgets);
    expect(find.text('₦2,500'), findsNothing);
    expect(find.text('₦9,000'), findsNothing);
    await tester.scrollUntilVisible(find.text('Promote free'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pump();
    expect(find.text('Promote free'), findsOneWidget);
    expect(find.text('No payment needed for your account.'),
        findsOneWidget);

    await tester.tap(find.text('Promote free'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(requests, hasLength(1));
    expect(requests.single['postId'], 'post-1');
    expect(requests.single['days'], 7);
    expect(launches, isEmpty);
    expect(find.text('Promotion is live free for your account.'),
        findsOneWidget);
  });

  testWidgets('student account: normal prices, Promote now opens '
      'the payment link', (tester) async {
    checkoutResponse = {'link': 'https://checkout.example/pay'};
    install(free: false);
    await pumpPromote(tester);

    await tester.ensureVisible(find.text('₦2,500'));
    await tester.pump();
    expect(find.text('₦2,500'), findsOneWidget);
    expect(find.text('Free'), findsNothing);
    await tester.ensureVisible(find.text('Promote now'));
    await tester.pump();
    expect(find.text('Promote now'), findsOneWidget);
    expect(find.text('Promote free'), findsNothing);

    await tester.tap(find.text('Promote now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(requests, hasLength(1));
    // In-app browser (v0.3.59): Flutterwave opens inside the
    // app, never an external launch.
    expect(launches, isEmpty);
    expect(find.text('Promote your post'), findsOneWidget);
  });

  test('freePromote flag defaults false without backend flag', () {
    ApiClient.instance.user = {'id': 'x', 'name': 'Zenas Ayansipe'};
    expect(ApiClient.instance.freePromote, isFalse);
    ApiClient.instance.user = {'id': 'x', 'freePromote': true};
    expect(ApiClient.instance.freePromote, isTrue);
  });
}
