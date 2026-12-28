
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  Map<String,String> get _headers => {
    'Content-Type':'application/json',
    if (signedIn) 'Cookie': cookie!,
  };
  dynamic _decode(http.Response r) {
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
  Future<dynamic> getJson(String path) async =>
      _decode(await http.get(Uri.parse('$base$path'), headers:_headers).timeout(const Duration(seconds:25)));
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
    final res=await http.Response.fromStream(await req.send().timeout(const Duration(seconds:60)));
    return Map<String,dynamic>.from(_decode(res) as Map);
  }
  String mediaUrl(dynamic v) {
    var s = '${v ?? ''}'.trim();
    if (s.isEmpty || s == 'null') return '';
    if (s.startsWith('http://') || s.startsWith('https://')) return s;
    if (s.startsWith('/')) return '$base$s';
    // Backend sometimes returns only the storage key (avatar_key,
    // cover_key, upload key). A bare key is media, never a web page.
    return '$base/media/$s';
  }
  /// /media/ and /tmp-media/ require the signed-in session cookie
  /// on the backend. Image.network sends no cookie by itself, so
  /// every media load must carry these headers or it 401s blank.
  Map<String,String>? mediaHeadersFor(String url) =>
      signedIn && url.startsWith(base) ? {'Cookie': cookie!} : null;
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
