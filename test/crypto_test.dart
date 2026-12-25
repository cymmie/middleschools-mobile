import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/crypto_keys.dart';
void main(){
  test('b64url roundtrip',(){
    expect(b64ud(b64u([1,2,3,250,251])),[1,2,3,250,251]);
  });
  test('randBytes length',(){ expect(randBytes(32).length,32); });
}
