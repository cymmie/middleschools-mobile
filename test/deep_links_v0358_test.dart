import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/deep_links.dart';
String read(String p)=>File(p).readAsStringSync();
void main(){
  test('existing routes parse',(){
    expect(msParseDeepLink('https://middleschools.pages.dev/invite/@zenas.ayansipe')?.kind,'invite');
    expect(msParseDeepLink('https://middleschools.pages.dev/p/abc234xy')?.kind,'post');
    expect(msParseDeepLink('https://middleschools.pages.dev/u/@mercy.ogunyinka')?.kind,'profile');
    expect(msParseDeepLink('https://middleschools.pages.dev/?clubpost=123')?.kind,'post');
  });
  test('unknown safe home, foreign rejected',(){
    expect(msParseDeepLink('https://middleschools.pages.dev/nope')?.kind,'home');
    expect(msParseDeepLink('https://evil.example/p/abc'),isNull);
    expect(msParseDeepLink('http://middleschools.pages.dev/p/abc'),isNull);
  });
  test('manifest autoVerify + native channel + pending after login',(){
    final man=read('android/app/src/main/AndroidManifest.xml');
    expect(man,contains('android:autoVerify="true"'));
    expect(man,contains('android:pathPrefix="/invite/"'));
    expect(man,contains('android:pathPrefix="/p/"'));
    expect(man,contains('android:pathPrefix="/u/"'));
    final kt=read('android/app/src/main/kotlin/com/middleschools/app/MainActivity.kt');
    expect(kt,contains('onNewIntent')); expect(kt,contains('getInitialLink'));
    final app=read('lib/host/app.dart');
    expect(app,contains('MsDeepLinks.openPending'));
    final login=read('lib/features/auth/login_screen.dart');
    expect(login,contains('MsDeepLinks.inviteRef'));
    expect(read('pubspec.yaml'),contains('version: 0.3.59+62'));
  });
}
