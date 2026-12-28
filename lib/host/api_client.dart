
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lite_data.dart';

class ApiException implements Exception {
  final String message; final int status;
  ApiException(this.message, this.status);
  @override String toString() => message;
}

/// Real backend client. Session is the server ms_session cookie,
/// captured on login and persisted on device. No background polling.
class ApiClient {
  static const base = 'https://middleschools.pages.dev';
  String? cookie;
  Map<String,dynamic>? user;
  static final ApiClient instance = ApiClient._();
  ApiClient._();
  bool get signedIn => cookie != null && cookie!.isNotEmpty;
  String get myId => '${user?['id'] ?? ''}';
  String get myName => '${user?['name'] ?? 'Student'}';

  Future<void> restore() async {
    final p = await SharedPreferences.getInstance();
    cookie = p.getString('ms_cookie');
    final u = p.getString('ms_user');
    if (u != null) { try { user = Map<String,dynamic>.from(jsonDecode(u) as Map); } catch (_) {} }
  }
  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    if (cookie == null) { await p.remove('ms_cookie'); } else { await p.setString('ms_cookie', cookie!); }
    if (user == null) { await p.remove('ms_user'); } else { await p.setString('ms_user', jsonEncode(user)); }
  }
  // Compressed delta transport (Lite): gzip only, never br,
  // because Dart cannot decode Brotli and advertising it could
  // make the edge return a body the phone cannot read.
  Map<String,String> get _headers => {
    'Content-Type':'application/json',
    'Accept-Encoding':'gzip',
    if (signedIn) 'Cookie': cookie!,
  };
  // Bounded conditional-request cache: a repeat GET sends
  // If-None-Match and a 304 reuses the decoded body, so an
  // unchanged delta sync costs headers, not a full payload.
  // Cleared whenever the signed-in account changes.
  static const int _etagCacheCap = 32;
  final Map<String,(String,dynamic)> _etagCache = {};
  void _clearEtagCache() => _etagCache.clear();
  dynamic _decode(http.Response r, [String category = 'api']) {
    MsDataMeter.instance.record(category, down: r.bodyBytes.length);
    dynamic body;
    try { body = r.body.isEmpty ? <String,dynamic>{} : jsonDecode(r.body); } catch (_) { body = <String,dynamic>{}; }
    final setCookie = r.headers['set-cookie'];
    if (setCookie != null && setCookie.contains('ms_session=')) {
      final m = RegExp(r'ms_session=([^;]*)').firstMatch(setCookie);
      if (m != null) {
        cookie = m.group(1)!.isEmpty ? null : 'ms_session=${m.group(1)}';
        _persist();
      }
    }
    if (r.statusCode < 200 || r.statusCode >= 300) {
      final msg = body is Map && body['error'] != null ? '${body['error']}' : 'Request failed (${r.statusCode}). Check your connection and try again.';
      throw ApiException(msg, r.statusCode);
    }
    return body;
  }
  Future<dynamic> getJson(String path) async {
    final category = path.startsWith('/api/ad/') ? 'advert' : 'api';
    final cached = _etagCache[path];
    final headers = {..._headers,
      if (cached != null) 'If-None-Match': cached.$1};
    final r = await http.get(Uri.parse('$base$path'), headers:headers)
        .timeout(const Duration(seconds:25));
    if (r.statusCode == 304 && cached != null) {
      MsDataMeter.instance.record(category, down: r.bodyBytes.length);
      return cached.$2;
    }
    final body = _decode(r, category);
    final etag = r.headers['etag'];
    if (etag != null && etag.isNotEmpty && r.bodyBytes.length <= 262144) {
      _etagCache.remove(path);
      _etagCache[path] = (etag, body);
      while (_etagCache.length > _etagCacheCap) {
        _etagCache.remove(_etagCache.keys.first);
      }
    }
    return body;
  }
  Future<dynamic> postJson(String path, [Map<String,dynamic> body = const {}, Duration timeout = const Duration(seconds:25)]) async =>
      _decode(await http.post(Uri.parse('$base$path'), headers:_headers, body:jsonEncode(body)).timeout(timeout));
  Future<dynamic> patchJson(String path, Map<String,dynamic> body) async =>
      _decode(await http.patch(Uri.parse('$base$path'), headers:_headers, body:jsonEncode(body)).timeout(const Duration(seconds:25)));
  Future<dynamic> deleteJson(String path) async =>
      _decode(await http.delete(Uri.parse('$base$path'), headers:_headers).timeout(const Duration(seconds:25)));

  /// True only for accounts created after email confirmation
  /// launched that have not confirmed yet. Existing accounts are
  /// grandfathered server-side and never locked out.
  bool get emailConfirmationRequired =>
      user?['emailConfirmationRequired'] == true;
  String get myEmail => '${user?['email'] ?? ''}';
  Future<Map<String,dynamic>> login(String email, String password) async {
    final r = await postJson('/api/auth/login', {'email':email.trim(),'password':password});
    _clearEtagCache();
    user = Map<String,dynamic>.from((r as Map)['user'] as Map);
    await _persist(); return Map<String,dynamic>.from(r);
  }
  Future<Map<String,dynamic>> signup(Map<String,dynamic> body) async {
    final r = await postJson('/api/auth/signup', body);
    user = Map<String,dynamic>.from((r as Map)['user'] as Map);
    await _persist(); return Map<String,dynamic>.from(r);
  }
  /// Brevo account confirmation: Brevo emails a 6-digit code and
  /// the student types it into the Confirm your email section.
  /// Same code flow on mobile and PWA, no link. No email API key
  /// ever enters the app.
  Future<String> confirmEmail(String email, String code) async {
    final r = await postJson('/api/auth/confirm-email',
        {'email': email.trim().toLowerCase(), 'code': code.trim()});
    if (user != null) {
      user!['emailVerified'] = true;
      user!['emailConfirmationRequired'] = false;
      await _persist();
    }
    return '${(r as Map)['message'] ?? 'Your email is confirmed.'}';
  }
  Future<String> resendConfirmation(String email) async {
    final r = await postJson('/api/auth/resend-confirmation',
        {'email': email.trim().toLowerCase(), 'source': 'mobile'});
    return '${(r as Map)['message'] ?? 'If that email still needs confirmation, a new 6-digit code has been sent.'}';
  }
  /// Forgot/reset password: backend sends the code/link by Brevo
  /// no-reply email. No email API key ever enters the app.
  Future<String> forgotPassword(String email) async {
    final r = await postJson('/api/auth/forgot-password',
        {'email': email.trim().toLowerCase()});
    return '${(r as Map)['message'] ?? 'If that email has an account, a reset code has been sent.'}';
  }
  Future<String> resetPassword(String email, String code,
      String newPassword) async {
    final r = await postJson('/api/auth/reset-password', {
      'email': email.trim().toLowerCase(), 'code': code.trim(),
      'newPassword': newPassword});
    cookie = null; user = null; await _persist();
    return '${(r as Map)['message'] ?? 'Password reset. Log in with your new password.'}';
  }
  Future<void> logout() async {
    _clearEtagCache();
    try { await postJson('/api/auth/logout'); } catch (_) {}
    cookie = null; user = null; await _persist();
  }
  Future<Map<String,dynamic>?> refreshMe() async {
    final r = await getJson('/api/me');
    final u = (r as Map)['user'];
    if (u == null) { cookie=null; user=null; await _persist(); return null; }
    user = Map<String,dynamic>.from(u as Map); await _persist(); return user;
  }
  bool get isPremium {
    final u=user; if(u==null) return false;
    if(['Zenas Ayansipe','MiddleSchools','MiddleSchools Premium','Ogunyinka Mercy','Promote'].contains('${u['name']}')) return true;
    final until=u['verifiedUntil'] ?? u['verified_until'];
    return until is num && until>DateTime.now().millisecondsSinceEpoch;
  }
  /// Multipart upload to R2 via backend /api/upload. Returns key/url.
  Future<Map<String,dynamic>> uploadMedia(String filePath,String kind,String mime) async {
    final req=http.MultipartRequest('POST',Uri.parse('$base/api/upload'));
    if(signedIn) req.headers['Cookie']=cookie!;
    req.fields['kind']=kind; req.fields['mime']=mime;
    req.files.add(await http.MultipartFile.fromPath('file',filePath,
      contentType:MediaType.parse(mime)));
    final sentBytes = req.files.first.length;
    final res=await http.Response.fromStream(await req.send().timeout(const Duration(seconds:60)));
    MsDataMeter.instance.record('upload', up: sentBytes);
    return Map<String,dynamic>.from(_decode(res) as Map);
  }
  String mediaUrl(dynamic v) {
    var s = '${v ?? ''}'.trim();
    if (s.isEmpty || s == 'null') return '';
    if (s.startsWith('//')) s = 'https:$s';
    if (s.startsWith('http://') || s.startsWith('https://')) return s;
    // Normalise every relative form the backend and old payloads
    // use, so a video URL never becomes /media/media/... or
    // /media//media/... and 404s into a black box: a bare storage
    // key (avatar_key, cover_key, upload key), media/<key>,
    // /media/<key> and tmp-media/<key> all land on one URL.
    // Path segments are encoded so a key with a space or other
    // reserved character still parses for the player.
    final rooted = s.startsWith('/');
    var path = s.replaceFirst(RegExp(r'^/+'), '');
    if (path.startsWith('uploads/') || path.startsWith('tmp/')) {
      path = 'media/$path';
    } else if (!rooted &&
        !path.startsWith('media/') &&
        !path.startsWith('tmp-media/')) {
      // Bare storage key. A rooted path that is not media (for
      // example /promote-avatar.jpg) is a site asset and stays.
      path = 'media/$path';
    }
    final q = path.indexOf('?');
    final cleanPath = q >= 0 ? path.substring(0, q) : path;
    final query = q >= 0 ? path.substring(q) : '';
    final encoded = cleanPath
        .split('/')
        .map(Uri.encodeComponent)
        .join('/');
    return '$base/$encoded$query';
  }
  /// /media/ and /tmp-media/ require the signed-in session cookie
  /// on the backend. Image.network and the video player send no
  /// cookie by themselves, so every media load (download, stream
  /// and every Range request) must carry these headers or it
  /// 401s blank/black. Matched by host, not string prefix, so an
  /// absolute URL on our own host still gets the cookie.
  Map<String,String>? mediaHeadersFor(String url) {
    if (!signedIn) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    return uri.host == Uri.parse(base).host ? {'Cookie': cookie!} : null;
  }
  String userMedia(Map? u, String field) {
    if (u == null) return '';
    // First NON-EMPTY of avatar / avatar_key / avatarKey (same for
    // cover): an empty-string avatar from one endpoint must not
    // hide a real avatar_key from another and blank the picture.
    for (final v in [u[field], u['${field}_key'], u['${field}Key']]) {
      final url = mediaUrl(v);
      if (url.isNotEmpty) return url;
    }
    return '';
  }
}
