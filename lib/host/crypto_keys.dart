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
  /// Shared-secret cache: peerPub+my-key fingerprint -> raw AES key
  /// bytes. ECDH scalar multiplication runs once per key combo, not
  /// once per message, so opening a long chat no longer hangs.
  final Map<String,List<int>> _sharedCache={};
  /// Winning decrypt combo per peer public key ('myFp|peerPub'), so
  /// the next message from that peer tries the right keys first.
  final Map<String,String> _comboByPeer={};
  /// Diagnostic counter (tests assert cache hits do no scalarMult).
  int scalarMultCount=0;
  /// True when a server backup exists but did not open with the
  /// login password. Keys are left untouched, never overwritten.
  bool backupLocked=false;
  String get pubJson=>jsonEncode(pubJwk(current!));
  Map<String,dynamic> pubJwk(EcKeyPairData k)=>{'kty':'EC','crv':'P-256','x':b64u(k.publicKey.x),'y':b64u(k.publicKey.y)};
  Map<String,dynamic> privJwk(EcKeyPairData k)=>{...pubJwk(k),'d':b64u(k.d)};
  String savedJson(EcKeyPairData k)=>jsonEncode({'priv':privJwk(k),'pub':pubJwk(k)});
  EcKeyPairData? parseSaved(dynamic v){
    try{
      final o=v is String?jsonDecode(v):v;
      if(o is! Map) return null;
      final priv=o['priv']; if(priv is! Map) return null;
      List<int> pad32(List<int> v)=>v.length>=32?v.sublist(v.length-32)
        :[...List<int>.filled(32-v.length,0),...v];
      final x=pad32(b64ud('${priv['x']}')),y=pad32(b64ud('${priv['y']}')),
        d=pad32(b64ud('${priv['d']}'));
      if(d.every((e)=>e==0)) return null;
      return EcKeyPairData(d:d,x:x,y:y,type:KeyPairType.p256);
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
    // Manual P-256 key generation (pure Dart ECDH in cryptography
    // package is unimplemented). d random in [1,n-1], pub=d*G.
    while(true){
      final dBytes=randBytes(32);
      final d=_bytesToInt(dBytes);
      if(d==BigInt.zero||d>=_n) continue;
      final pub=_scalarMult(d,_gx,_gy);
      return EcKeyPairData(d:_intToBytes(d,32),x:_intToBytes(pub[0],32),
        y:_intToBytes(pub[1],32),type:KeyPairType.p256);
    }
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
  Future<String> buildBackupCiphertext(String password) async {
    final plain=jsonEncode({'v':2,'current':jsonDecode(savedJson(current!)),
      'history':history.where((k)=>fp(k)!=fp(current!)).map(savedJson).toList(),
      'groupKeys':groupKeys});
    final salt=randBytes(16),iv=randBytes(12);
    final key=await _passwordKey(password,salt);
    final box=await AesGcm.with256bits().encrypt(utf8.encode(plain),secretKey:key,nonce:iv);
    // Standard base64 exactly like PWA btoa: atob on the PWA cannot
    // read base64url, so a mobile-written backup was unreadable
    // there. Reading accepts both encodings.
    return jsonEncode({'salt':base64Encode(salt),'iv':base64Encode(iv),
      'ciphertext':base64Encode([...box.cipherText,...box.mac.bytes])});
  }
  /// Call after password login/signup. Restores additively, then
  /// refreshes the encrypted backup. Never tampers with keys.
  Future<bool> syncWithPassword(String password) async {
    await loadLocal();
    List<String> backups=[];
    try{ final r=await ApiClient.instance.getJson('/api/keys/backup') as Map;
      backups=((r['backups'] as List?)??[]).map((e)=>'$e').toList();
      if(backups.isEmpty && r['backup']!=null) backups=['${r['backup']}'];
    }catch(_){ await loadLocal(); return false; }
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
      if(!opened){ backupLocked=true; await loadLocal();
        _archive(current); await _persist(); return false; } // never overwrite
      _archive(current);
      if(restored!=null) current=restored;
    }
    await ensureLocal();
    await _persist();
    try{ await ApiClient.instance.postJson('/api/keys',{'publicKey':pubJson}); }catch(_){}
    try{ await ApiClient.instance.postJson('/api/keys/backup',{'backup':await buildBackupCiphertext(password)}); }catch(_){}
    backupLocked=false;
    return true;
  }
  Future<void> ensureLocal() async {
    if(current==null){ await loadLocal(); }
    if(current==null){ current=await _generate(); _archive(current); await _persist(); }
  }
  EcPublicKey pubFromJson(String json){
    final o=jsonDecode(json) as Map;
    List<int> pad32(List<int> v)=>v.length>=32?v.sublist(v.length-32)
      :[...List<int>.filled(32-v.length,0),...v];
    return EcPublicKey(x:pad32(b64ud('${o['x']}')),y:pad32(b64ud('${o['y']}')),
      type:KeyPairType.p256);
  }
  /// Raw shared-secret bytes (WebCrypto ECDH deriveKey AES-GCM uses
  /// the shared x-coordinate as the key), cached per key combo.
  Future<List<int>> sharedSecretBytes(String otherPubJson,[EcKeyPairData? mine]) async {
    if(mine==null) await ensureLocal();
    final k=mine??current!;
    final peer=pubFromJson(otherPubJson);
    final cacheKey='${fp(k)}|${b64u(peer.x)}.${b64u(peer.y)}';
    final hit=_sharedCache[cacheKey];
    if(hit!=null) return hit;
    final shared=_scalarMult(_bytesToInt(k.d),_bytesToInt(peer.x),_bytesToInt(peer.y));
    final bytes=_intToBytes(shared[0],32);
    _sharedCache[cacheKey]=bytes;
    return bytes;
  }
  Future<SecretKey> sharedWith(String otherPubJson,[EcKeyPairData? mine]) async =>
    SecretKey(await sharedSecretBytes(otherPubJson,mine));
  Future<Map<String,String>> encryptText(SecretKey key,String text) async {
    final iv=randBytes(12);
    final box=await AesGcm.with256bits().encrypt(utf8.encode(text),secretKey:key,nonce:iv);
    return {'ciphertext':base64Encode([...box.cipherText,...box.mac.bytes]),'iv':base64Encode(iv)};
  }
  Future<String> decryptText(SecretKey key,String ciphertext,String iv) async {
    final ct=b64ud(ciphertext);
    final box=SecretBox(ct.sublist(0,ct.length-16),nonce:b64ud(iv),mac:Mac(ct.sublist(ct.length-16)));
    return utf8.decode(await AesGcm.with256bits().decrypt(box,secretKey:key));
  }
  Future<Map<String,String>> encryptBytes(SecretKey key,List<int> bytes) async {
    final iv=randBytes(12);
    final box=await AesGcm.with256bits().encrypt(bytes,secretKey:key,nonce:iv);
    return {'wrappedKey':base64Encode([...box.cipherText,...box.mac.bytes]),'iv':base64Encode(iv)};
  }
  Future<List<int>> decryptBytes(SecretKey key,String wrapped,String iv) async {
    final ct=b64ud(wrapped);
    final box=SecretBox(ct.sublist(0,ct.length-16),nonce:b64ud(iv),mac:Mac(ct.sublist(ct.length-16)));
    return AesGcm.with256bits().decrypt(box,secretKey:key);
  }
  /// Chat media bytes, exactly like the PWA: AES-GCM with the chat
  /// key and a fresh 12-byte IV; cipher bytes (tag appended, as
  /// WebCrypto produces) upload raw to /api/upload-encrypted and
  /// the payload carries {mediaKey, iv (standard base64), mime}.
  Future<({List<int> cipher,String iv})> encryptMediaBytes(SecretKey key,List<int> bytes) async {
    final iv=randBytes(12);
    final box=await AesGcm.with256bits().encrypt(bytes,secretKey:key,nonce:iv);
    return (cipher:[...box.cipherText,...box.mac.bytes],iv:base64Encode(iv));
  }
  Future<List<int>> decryptMediaBytes(SecretKey key,List<int> cipher,String iv) async {
    if(cipher.length<=16) throw Exception('media too short');
    final box=SecretBox(cipher.sublist(0,cipher.length-16),nonce:b64ud(iv),
      mac:Mac(cipher.sublist(cipher.length-16)));
    return AesGcm.with256bits().decrypt(box,secretKey:key);
  }
  String? _pubX(String pubJson){
    try{ final o=jsonDecode(pubJson); return o is Map?'${o['x']}':null; }catch(_){ return null; }
  }
  /// Decrypt a DM trying the likeliest key combo first: cached
  /// winning combo for this peer, then direction-likely peer public
  /// key (recipient key for my messages, sender key for theirs)
  /// against current + archived keys, then remaining public keys,
  /// then the peer-assisted recovery copy. Local + history keys are
  /// always tried, including while backupLocked; keys are additive
  /// and never overwritten. Returns the plaintext and the shared
  /// secret that opened it (empty for recovery copies, whose media
  /// was encrypted under the original chat key, not the helper's).
  /// Throws if undecryptable.
  Future<({String plain,List<int> secret})> decryptDmDetailed(
      Map<String,dynamic> m,String? peerPub) async {
    if(current==null) await loadLocal();
    final mine=<EcKeyPairData>[if(current!=null)current!, ...history];
    if(mine.isEmpty) throw Exception('no local key');
    final fromMe=m['fromMe']==true;
    final pubs=<String>[];
    void addPub(dynamic v){
      if(v==null) return; final s='$v';
      if(s.isNotEmpty && s!='null' && !pubs.contains(s)) pubs.add(s);
    }
    addPub(fromMe?m['recipientPublicKey']:m['senderPublicKey']);
    addPub(peerPub);
    addPub(fromMe?m['senderPublicKey']:m['recipientPublicKey']);
    for(final e in ((m['peerPublicKeys'] as List?)??[])) addPub(e);
    final peerKey=pubs.isEmpty?'':pubs.first;
    final combos=<({EcKeyPairData k,String pub})>[];
    void addCombo(EcKeyPairData k,String pub){
      // My own public key paired with my own private key is never
      // the chat key (unless it is the only candidate, e.g. notes
      // to self), so skip that wasted scalar multiplication.
      if(pubs.length>1 && _pubX(pub)==fp(k)) return;
      if(!combos.any((c)=>fp(c.k)==fp(k)&&c.pub==pub)) combos.add((k:k,pub:pub));
    }
    final cached=_comboByPeer[peerKey];
    if(cached!=null){
      final parts=cached.split('|');
      if(parts.length==2){
        for(final k in mine) if(fp(k)==parts[0]) addCombo(k,parts[1]);
      }
    }
    for(final pub in pubs) for(final k in mine) addCombo(k,pub);
    for(final c in combos){
      try{
        final secret=await sharedSecretBytes(c.pub,c.k);
        final plain=await decryptText(SecretKey(secret),
          '${m['ciphertext']}','${m['iv']}');
        if(peerKey.isNotEmpty) _comboByPeer[peerKey]='${fp(c.k)}|${c.pub}';
        return (plain:plain,secret:secret);
      }catch(_){}
    }
    if(m['recoveryCiphertext']!=null && m['recoveryHelperPublicKey']!=null){
      for(final k in mine){
        try{
          final secret=await sharedSecretBytes('${m['recoveryHelperPublicKey']}',k);
          final plain=await decryptText(SecretKey(secret),
            '${m['recoveryCiphertext']}','${m['recoveryIv']}');
          return (plain:plain,secret:const <int>[]);
        }catch(_){}
      }
    }
    throw Exception('undecryptable');
  }
  Future<String> decryptDm(Map<String,dynamic> m,String? peerPub) async =>
    (await decryptDmDetailed(m,peerPub)).plain;
  Future<void> saveGroupKey(String gid,List<int> raw) async {
    final list=groupKeys.putIfAbsent(gid,()=>[]);
    final enc=base64Encode(raw);
    if(!list.contains(enc)) list.add(enc);
    await _persist();
  }

  // ---- P-256 arithmetic ----
  static final _p=BigInt.parse('ffffffff00000001000000000000000000000000ffffffffffffffffffffffff',radix:16);
  static final _n=BigInt.parse('ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551',radix:16);
  static final _gx=BigInt.parse('6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296',radix:16);
  static final _gy=BigInt.parse('4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5',radix:16);
  BigInt _bytesToInt(List<int> b){ var v=BigInt.zero; for(final x in b){ v=(v<<8)|BigInt.from(x); } return v; }
  List<int> _intToBytes(BigInt v,int len){ final out=List<int>.filled(len,0);
    var t=v; for(var i=len-1;i>=0;i--){ out[i]=(t&BigInt.from(0xff)).toInt(); t=t>>8; } return out; }
  BigInt _mod(BigInt v)=>((v%_p)+_p)%_p;
  // Jacobian coordinates (X,Y,Z) with x=X/Z^2, y=Y/Z^3: one modular
  // inverse at the end instead of one per point addition. The old
  // affine version ran a modInverse for every bit, which is what
  // made chat open hang. Same curve, same keys, far faster.
  List<BigInt> _jacDouble(List<BigInt> pt){
    final x=pt[0],y=pt[1],z=pt[2];
    if(z==BigInt.zero||y==BigInt.zero)
      return [BigInt.zero,BigInt.one,BigInt.zero];
    final delta=_mod(z*z),gamma=_mod(y*y),beta=_mod(x*gamma);
    // a=-3 on P-256, so alpha=3*(x-z^2)*(x+z^2).
    final alpha=_mod(BigInt.from(3)*_mod(x-delta)*_mod(x+delta));
    final x3=_mod(alpha*alpha-BigInt.from(8)*beta);
    final z3=_mod(_mod(y+z)*_mod(y+z)-gamma-delta);
    final y3=_mod(alpha*_mod(BigInt.from(4)*beta-x3)-BigInt.from(8)*gamma*gamma);
    return [x3,y3,z3];
  }
  List<BigInt> _jacAdd(List<BigInt> p1,List<BigInt> p2){
    if(p1[2]==BigInt.zero) return p2;
    if(p2[2]==BigInt.zero) return p1;
    final x1=p1[0],y1=p1[1],z1=p1[2],x2=p2[0],y2=p2[1],z2=p2[2];
    final z1z1=_mod(z1*z1),z2z2=_mod(z2*z2);
    final u1=_mod(x1*z2z2),u2=_mod(x2*z1z1);
    final s1=_mod(y1*z2*z2z2),s2=_mod(y2*z1*z1z1);
    final h=_mod(u2-u1),r=_mod(BigInt.two*(s2-s1));
    if(h==BigInt.zero)
      return r==BigInt.zero?_jacDouble(p1)
        :[BigInt.zero,BigInt.one,BigInt.zero];
    final i=_mod(BigInt.from(4)*h*h),j=_mod(h*i),v=_mod(u1*i);
    final x3=_mod(r*r-j-BigInt.two*v);
    final y3=_mod(r*_mod(v-x3)-BigInt.two*s1*j);
    final z3=_mod(_mod(_mod(z1+z2)*_mod(z1+z2)-z1z1-z2z2)*h);
    return [x3,y3,z3];
  }
  List<BigInt> _scalarMult(BigInt k,BigInt x,BigInt y){
    scalarMultCount++;
    var result=<BigInt>[BigInt.zero,BigInt.one,BigInt.zero];
    var addend=<BigInt>[x,y,BigInt.one];
    var scalar=k;
    while(scalar>BigInt.zero){
      if((scalar&BigInt.one)==BigInt.one) result=_jacAdd(result,addend);
      addend=_jacDouble(addend);
      scalar=scalar>>1;
    }
    if(result[2]==BigInt.zero) throw Exception('invalid EC point');
    final zi=result[2].modInverse(_p);
    final zi2=_mod(zi*zi);
    return [_mod(result[0]*zi2),_mod(result[1]*zi2*zi)];
  }
}
