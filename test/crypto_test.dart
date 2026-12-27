import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/crypto_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Fixed test-only keys/vectors generated with Node WebCrypto-style
// ECDH P-256 + AES-GCM and PBKDF2 backup, exactly as the PWA does.
// No real student key or message is in this file.
const aPriv='{"kty":"EC","crv":"P-256","x":"AhfmF_C2RDkoJ4-WmZ5pojpPLBUr321s32bluAKC1O0","y":"GUp968uXcS0t2jyoWqh2Wlb0X8dYWZZS8ol8ZTBuV5Q","d":"ERERERERERERERERERERERERERERERERERERERERERE"}';
const aPub='{"kty":"EC","crv":"P-256","x":"AhfmF_C2RDkoJ4-WmZ5pojpPLBUr321s32bluAKC1O0","y":"GUp968uXcS0t2jyoWqh2Wlb0X8dYWZZS8ol8ZTBuV5Q"}';
const bPub='{"kty":"EC","crv":"P-256","x":"1lqTl3yqPRsIGFL_V6eeRl8WYFdzBLrq1QXdOkhYnPM","y":"UBheiVNy32Ih6joTdVfkc_3bZ1XwW9UHw8Uz_OnJEoU"}';
void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  test('b64url roundtrip',(){
    expect(b64ud(b64u([1,2,3,250,251])),[1,2,3,250,251]);
    expect(b64ud('AQIDBAUGBwgJCgsM'),[1,2,3,4,5,6,7,8,9,10,11,12]);
  });
  test('randBytes length',(){ expect(randBytes(32).length,32); });
  test('PWA encrypted DM decrypts on mobile, both directions',() async {
    SharedPreferences.setMockInitialValues({});
    final ks=KeyService.instance;
    ks.current=ks.parseSaved(jsonEncode({
      'priv':jsonDecode(aPriv),'pub':jsonDecode(aPub)}));
    ks.history=[];
    expect(ks.current,isNotNull);
    // Ciphertext produced outside Dart with shared x-coordinate key.
    final plain=await ks.decryptDm({
      'ciphertext':'dA5F4UAWMCm8faX1mwG3gz/ocm8z91gX9sskQKwO',
      'iv':'AQIDBAUGBwgJCgsM',
      'senderPublicKey':bPub,'recipientPublicKey':aPub,
    },bPub);
    expect(plain,'Hello from PWA');
    // Mobile encrypt -> decrypt with same shared derivation.
    final enc=await ks.encryptText(await ks.sharedWith(bPub),'Hello from mobile');
    final back=await ks.decryptDm({
      'ciphertext':enc['ciphertext'],'iv':enc['iv'],
      'senderPublicKey':aPub,'recipientPublicKey':bPub,
    },bPub);
    expect(back,'Hello from mobile');
  });
  test('backup written standard base64, PWA atob readable',() async {
    SharedPreferences.setMockInitialValues({});
    final ks=KeyService.instance;
    ks.current=ks.parseSaved(jsonEncode({
      'priv':jsonDecode(aPriv),'pub':jsonDecode(aPub)}));
    ks.history=[];
    final backup=jsonDecode(await ks.buildBackupCiphertext('pw-123456')) as Map;
    for(final k in ['salt','iv','ciphertext']){
      expect('${backup[k]}',isNot(contains('-')));
      expect('${backup[k]}',isNot(contains('_')));
      expect(()=>base64Decode('${backup[k]}'),returnsNormally);
    }
  });
}
