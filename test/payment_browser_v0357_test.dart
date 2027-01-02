import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/menu/payment_browser.dart';

String read(String p) => File(p).readAsStringSync();

void main() {
  test('Flutterwave success return closes window with tx_ref', () {
    final r = paymentReturnFromUrl(
        'https://middleschools.pages.dev/?verified=return&status=successful&tx_ref=msv-1&transaction_id=9');
    expect(r, isNotNull);
    expect(r!.status, 'successful');
    expect(r.txRef, 'msv-1');
    expect(r.cancelled, isFalse);
  });
  test('cancelled return is cancelled, never successful', () {
    final r = paymentReturnFromUrl(
        'https://middleschools.pages.dev/?promote=return&status=cancelled&tx_ref=msp-2');
    expect(r!.cancelled, isTrue);
    expect(r.txRef, 'msp-2');
  });
  test('ordinary Flutterwave and bank pages keep loading', () {
    expect(
        paymentReturnFromUrl('https://checkout.flutterwave.com/pay/abc'),
        isNull);
    expect(paymentReturnFromUrl('https://middleschools.pages.dev/'),
        isNull);
    expect(paymentReturnFromUrl('not a url'), isNull);
  });
  test('Premium and Promote use in-app browser, auto-confirm', () {
    final menu = read('lib/features/menu/menu_screens.dart');
    expect(menu, contains("openPaymentBrowser(\n            context, link, 'Get Verified"));
    expect(menu, contains("openPaymentBrowser(context, link, 'Promote your post')"));
    expect(menu, contains('Payment cancelled. No charge was made'));
    expect(menu, contains("'/api/promote/confirm'"));
    expect(menu, isNot(contains(
        "launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);\n        setState(() => status =\n            'Complete bank transfer")));
  });
  test('version v0.3.58+61 and workflow includes this test', () {
    expect(read('pubspec.yaml'), contains('version: 0.3.58+61'));
    expect(read('pubspec.yaml'), contains('webview_flutter'));
    expect(read('lib/host/app.dart'), contains('v0.3.58'));
    expect(read('.github/workflows/build.yml'),
        contains('test/payment_browser_v0357_test.dart'));
  });
}
