import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';

String b64u(List<int> b)=>base64UrlEncode(b).replaceAll('=','');
List<int> b64ud(String s){ var t=s.replaceAll('-','+').replaceAll('_','/'); while(t.length%4!=0){t+='=';} return base64Decode(t); }
List<int> randBytes(int n){ final r=Random.secure(); return List.generate(n,(_)=>r.nextInt(256)); }

/// E2E keys compatible with PWA: ECDH P-256, AES-GCM 256 shared key,
/// password backup PBKDF2-SHA256 150000 iterations. Additive only:
/// old keys are archived, never overwritten or dropped. If a server
/// backup exists and does not open with the password, it is left
/// exactly as it is and no new backup is uploaded over it.
class KeyService {
  static final KeyService instance=KeyService._();
  KeyService._();
  EcKeyPairData? current; // priv d + pub x,y
  List<EcKeyPairData> history=[];
  Map<String,List<String>> groupKeys={}; // gid -> raw key b64 list
  bool get ready=>current!=null;
  String get pubJson=>jsonEncode(pubJwk(current!));
  Map<String,dynamic> pubJwk(EcKeyPairData k)=>{'kty':'EC','crv':'P-256','x':b64u(k.publicKey.x),'y':b64u(k.publicKey.y)};
  Map<String,dynamic> privJwk(EcKeyPairData k)=>{...pubJwk(k),'d':b64u(k.d)};
  String savedJson(EcKeyPairData k)=>jsonEncode({'priv':privJwk(k),'pub':pubJwk(k)});
  EcKeyPairData? parseSaved(dynamic v){
    try{
      final o=v is String?jsonDecode(v):v;
      if(o is! Map) return null;
      final priv=o['priv']; if(priv is! Map) return null;
      final x=b64ud('${priv['x']}'),y=b64ud('${priv['y']}'),d=b64ud('${priv['d']}');
      if(x.length!=32||y.length!=32||d.isEmpty) return null;
      return EcKeyPairData(d:d,publicKey:EcPublicKey(x:x,y:y,type:KeyPairType.p256),type:KeyPairType.p256);
    }catch(_){return null;}
  }
  String fp(EcKeyPairData k)=>b64u(k.publicKey.x);
  Future<void> _persist() async {
    final p=await SharedPreferences.getInstance(); final id=ApiClient.instance.myId;
    if(current!=null) await p.setString('ms-keys-$id',savedJson(current!));
    final seen=<String>{}; final hist=<String>[];
    for(final k in history){ final s=savedJson(k); if(seen.add(fp(k))) hist.add(s); }
    await p.setString('ms-key-history-$id',jsonEncode(hist));
    await p.setString('ms-group-keys-$id',jsonEncode(groupKeys));
  }
  Future<void> loadLocal() async {
    final p=await SharedPreferences.getInstance(); final id=ApiClient.instance.myId;
    current=parseSaved(p.getString('ms-keys-$id')??'');
    history=[];
    try{ for(final s in (jsonDecode(p.getString('ms-key-history-$id')??'[]') as List)){ final k=parseSaved('$s'); if(k!=null) history.add(k);} }catch(_){}
    try{ final g=jsonDecode(p.getString('ms-group-keys-$id')??'{}');
      if(g is Map) groupKeys=g.map((k,v)=>MapEntry('$k',(v as List).map((e)=>'$e').toList()));
    }catch(_){}
  }
  void _archive(EcKeyPairData? k){ if(k!=null && !history.any((h)=>fp(h)==fp(k))) history.add(k); }
  Future<EcKeyPairData> _generate() async {
    final pair=await Ecdh.p256().newKeyPair();
    final data=await pair.extract();
    return EcKeyPairData(d:data.d,publicKey:data.publicKey,type:KeyPairType.p256);
  }
  Future<SecretKey> _passwordKey(String password,List<int> salt)=>Pbkdf2(
    macAlgorithm:Hmac.sha256(),iterations:150000,bits:256)
    .deriveKey(secretKey:SecretKey(utf8.encode(password)),nonce:salt);
  Future<String?> _decryptBackup(String password,String candidate) async {
    try{
      final b=jsonDecode(candidate) as Map;
      final key=await _passwordKey(password,b64ud('${b['salt']}'));
      final ct=b64ud('${b['ciphertext']}');
      final box=SecretBox(ct.sublist(0,ct.length-16),nonce:b64ud('${b['iv']}'),
        mac:Mac(ct.sublist(ct.length-16)));
      final plain=await AesGcm.with256bits().decrypt(box,secretKey:key);
      return utf8.decode(plain);
    }catch(_){return null;}
  }
  Future<String> _buildBackup(String password) async {
    final plain=jsonEncode({'v':2,'current':jsonDecode(savedJson(current!)),
      'history':history.where((k)=>fp(k)!=fp(current!)).map(savedJson).toList(),
      'groupKeys':groupKeys});
    final salt=randBytes(16),iv=randBytes(12);
    final key=await _passwordKey(password,salt);
    final box=await AesGcm.with256bits().encrypt(utf8.encode(plain),secretKey:key,nonce:iv);
    return jsonEncode({'salt':b64u(salt),'iv':b64u(iv),
      'ciphertext':b64u([...box.cipherText,...box.mac.bytes])});
  }
  /// Call after password login/signup. Restores additively, then
  /// refreshes the encrypted backup. Never tampers with keys.
  Future<void> syncWithPassword(String password) async {
    await loadLocal();
    List<String> backups=[];
    try{ final r=await ApiClient.instance.getJson('/api/keys/backup') as Map;
      backups=((r['backups'] as List?)??[]).map((e)=>'$e').toList();
      if(backups.isEmpty && r['backup']!=null) backups=['${r['backup']}'];
    }catch(_){ await ensureLocal(); return; }
    if(backups.isNotEmpty){
      EcKeyPairData? restored; var opened=false;
      for(final cand in backups){
        final plain=await _decryptBackup(password,cand);
        if(plain==null) continue;
        opened=true;
        try{
          final o=jsonDecode(plain);
          if(o is Map && o['v']==2){
            restored??=parseSaved(o['current']);
            for(final h in ((o['history'] as List?)??[])) _archive(parseSaved('$h'));
            final g=o['groupKeys'];
            if(g is Map) g.forEach((gid,raws){
              final list=groupKeys.putIfAbsent('$gid',()=>[]);
              for(final raw in (raws as List)) if(!list.contains('$raw')) list.add('$raw');
            });
          } else { restored??=parseSaved(plain); }
          if(restored!=null) _archive(restored);
        }catch(_){}
      }
      if(!opened){ await ensureLocal(); return; } // never overwrite
      _archive(current);
      if(restored!=null) current=restored;
    }
    await ensureLocal();
    await _persist();
    try{ await ApiClient.instance.postJson('/api/keys',{'publicKey':pubJson}); }catch(_){}
    try{ await ApiClient.instance.postJson('/api/keys/backup',{'backup':await _buildBackup(password)}); }catch(_){}
  }
  Future<void> ensureLocal() async {
    if(current==null){ await loadLocal(); }
    if(current==null){ current=await _generate(); _archive(current); await _persist(); }
  }
  EcPublicKey pubFromJson(String json){
    final o=jsonDecode(json) as Map;
    return EcPublicKey(x:b64ud('${o['x']}'),y:b64ud('${o['y']}'),type:KeyPairType.p256);
  }
  Future<SecretKey> sharedWith(String otherPubJson,[EcKeyPairData? mine]) async {
    await ensureLocal();
    return Ecdh.p256().sharedSecretKey(keyPair:mine??current!,remotePublicKey:pubFromJson(otherPubJson));
  }
  Future<Map<String,String>> encryptText(SecretKey key,String text) async {
    final iv=randBytes(12);
    final box=await AesGcm.with256bits().encrypt(utf8.encode(text),secretKey:key,nonce:iv);
    return {'ciphertext':base64Encode([...box.cipherText,...box.mac.bytes]),'iv':base64Encode(iv)};
  }
  Future<String> decryptText(SecretKey key,String ciphertext,String iv) async {
    final ct=base64Decode(ciphertext);
    final box=SecretBox(ct.sublist(0,ct.length-16),nonce:base64Decode(iv),mac:Mac(ct.sublist(ct.length-16)));
    return utf8.decode(await AesGcm.with256bits().decrypt(box,secretKey:key));
  }
  Future<Map<String,String>> encryptBytes(SecretKey key,List<int> bytes) async {
    final iv=randBytes(12);
    final box=await AesGcm.with256bits().encrypt(bytes,secretKey:key,nonce:iv);
    return {'wrappedKey':base64Encode([...box.cipherText,...box.mac.bytes]),'iv':base64Encode(iv)};
  }
  Future<List<int>> decryptBytes(SecretKey key,String wrapped,String iv) async {
    final ct=base64Decode(wrapped);
    final box=SecretBox(ct.sublist(0,ct.length-16),nonce:base64Decode(iv),mac:Mac(ct.sublist(ct.length-16)));
    return AesGcm.with256bits().decrypt(box,secretKey:key);
  }
  /// Try current + archived keys against candidate peer public keys,
  /// plus peer-assisted recovery copy. Throws if undecryptable.
  Future<String> decryptDm(Map<String,dynamic> m,String? peerPub) async {
    await ensureLocal();
    final mine=<EcKeyPairData>[if(current!=null)current!, ...history];
    if(m['recoveryCiphertext']!=null && m['recoveryHelperPublicKey']!=null){
      for(final k in mine){
        try{ return await decryptText(await sharedWith('${m['recoveryHelperPublicKey']}',k),
          '${m['recoveryCiphertext']}','${m['recoveryIv']}'); }catch(_){}
      }
    }
    final pubs=<String>{...[m['senderPublicKey'],m['recipientPublicKey'],peerPub]
      .where((e)=>e!=null).map((e)=>'$e'),
      ...(((m['peerPublicKeys'] as List?)??[]).map((e)=>'$e'))};
    for(final k in mine){
      for(final pub in pubs){
        try{ return await decryptText(await sharedWith(pub,k),'${m['ciphertext']}','${m['iv']}'); }catch(_){}
      }
    }
    throw Exception('undecryptable');
  }
  Future<void> saveGroupKey(String gid,List<int> raw) async {
    final list=groupKeys.putIfAbsent(gid,()=>[]);
    final enc=base64Encode(raw);
    if(!list.contains(enc)) list.add(enc);
    await _persist();
  }
}
