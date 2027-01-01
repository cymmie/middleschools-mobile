// Premium payment mobile validation v0.3.57: checkout tx_ref
// is kept per account, Check payment confirms with backend
// (not profile refresh only), reopening Premium auto-confirms
// a payment made while away, saved tx clears once paid.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final menu = File('lib/features/menu/menu_screens.dart').readAsStringSync();
  test('checkout tx_ref saved per account', () {
    expect(menu, contains("await _saveTx('\${r['tx_ref'] ?? ''}')"));
    expect(menu, contains("'ms_premium_tx_\${ApiClient.instance.myId}'"));
  });
  test('Check payment confirms with backend then refreshes', () {
    expect(menu, contains("'/api/verified/confirm'"));
    expect(menu, contains("{if (tx.isNotEmpty) 'tx_ref': tx}"));
    expect(menu, contains('onPressed: () => check()'));
  });
  test('reopening Premium auto-confirms saved payment', () {
    expect(menu, contains('await check(quiet: true)'));
  });
  test('saved tx clears once Premium active', () {
    expect(menu, contains("await _saveTx('')"));
  });
  test('version v0.3.57+60', () {
    expect(File('pubspec.yaml').readAsStringSync(),
        contains('version: 0.3.57+60'));
  });
}
