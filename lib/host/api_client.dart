
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lite_data.dart';

class ApiException implements Exception {
  final String message; final int status;
  final String? path; final String? contentType;
  final String? errorCode; final String? rayId;
  final bool malformedBody;
  ApiException(this.message, this.status, {this.path,
    this.contentType, this.errorCode, this.rayId,
    this.malformedBody=false});
  /// Safe diagnostic line: never password, cookie or token.
  String get diagnostic => [
    if(path!=null) 'path=$path', 'status=$status',
    if(contentType!=null) 'content-type=$contentType',
    if(errorCode!=null) 'code=$errorCode',
    if(rayId!=null) 'ray=$rayId',
    if(malformedBody) 'malformed-body=true',
  ].join(' ');
  @override String toString() => message;
}

/// Real backend client. Session is the server ms_session cookie,
/// captured on login and persisted on device. No background polling.
///
/// One shared connection: every API call, upload and raw media
/// fetch goes through the single keep-alive http.Client below,
/// never a fresh client (and fresh TLS handshake) per request.
/// Identical GETs already in flight coalesce into one request.
class ApiClient {
  static const base = 'https://middleschools.pages.dev';
  String? cookie;
  Map<String,dynamic>? user;
  static final ApiClient instance = ApiClient._();
  ApiClient._();
  http.Client _client = http.Client();
  /// Test seam: swap the shared connection for a fake.
  void debugSetClient(http.Client client) => _client = client;
  /// The one shared connection, for media fetches outside the
  /// JSON API (media cache, chat media, voice notes).
  http.Client get sharedClient => _client;
  final Map<String,Future<dynamic>> _inFlightGets = {};
  /// Fired whenever the signed-in account changes (login,
  /// signup, logout, password reset, dead session). The
  /// realtime socket registers here to drop the old
  /// student's cursor; kept as a hook so this file never
  /// imports the socket (which imports this file).
  static void Function()? onAccountChange;
  void _notifyAccountChange() {
    try { onAccountChange?.call(); } catch (_) {}
  }
  bool get signedIn => cookie != null && cookie!.isNotEmpty;
  String get myId => '${user?['id'] ?? ''}';
  String get myName => '${user?['name'] ?? 'Student'}';
  /// Correction 5: the backend alone decides free Promote
  /// (Zenas's own account); clients only read this flag.
  bool get freePromote => user?['freePromote'] == true;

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
  Map<String,dynamic>? _communitiesCache;
  DateTime? _communitiesAt;
  // Bumped on every account change so a GET that was in
  // flight for the old student cannot refill the caches
  // after they were cleared for the new one.
  int _cacheGeneration = 0;
  bool _lastHadSessionCookie=false;
  void _clearEtagCache() {
    _cacheGeneration++;
    _etagCache.clear();
    _inFlightGets.clear();
    _communitiesCache = null;
    _communitiesAt = null;
  }
  dynamic _decode(http.Response r,
      [String category = 'api', String? path]) {
    MsDataMeter.instance.record(category, down: r.bodyBytes.length);
    dynamic body; var malformed=false;
    try { body = r.body.isEmpty ? <String,dynamic>{} : jsonDecode(r.body); }
    catch (_) { body = <String,dynamic>{}; malformed=true; }
    final setCookie = r.headers['set-cookie'];
    _lastHadSessionCookie = setCookie != null &&
        RegExp(r'ms_session=([^;]+)').hasMatch(setCookie);
    if (setCookie != null && setCookie.contains('ms_session=')) {
      final m = RegExp(r'ms_session=([^;]*)').firstMatch(setCookie);
      if (m != null) {
        cookie = m.group(1)!.isEmpty ? null : 'ms_session=${m.group(1)}';
        _persist();
      }
    }
    if (r.statusCode < 200 || r.statusCode >= 300) {
      final backendMsg = body is Map && body['error'] != null
          ? '${body['error']}'.trim() : '';
      final msg = backendMsg.isNotEmpty ? backendMsg
        : r.statusCode==503
          ? 'MiddleSchools is very busy right now. Please wait a few minutes and try again.'
          : 'Request failed (${r.statusCode}). Check your connection and try again.';
      throw ApiException(msg, r.statusCode, path:path,
        contentType:r.headers['content-type'],
        errorCode: body is Map
          ? '${body['code'] ?? body['errorCode'] ?? ''}'.trim().isEmpty
            ? null : '${body['code'] ?? body['errorCode']}'
          : null,
        rayId:r.headers['cf-ray'], malformedBody:malformed);
    }
    if (malformed) {
      throw ApiException(
        'MiddleSchools sent an unreadable reply. Please try again.',
        r.statusCode, path:path,
        contentType:r.headers['content-type'],
        rayId:r.headers['cf-ray'], malformedBody:true);
    }
    return body;
  }
  /// Coalescing GET: concurrent identical paths share one
  /// in-flight request on the shared connection (School and
  /// Class both asking for communities, Home and Profile both
  /// asking for the home feed, push fan-out hitting one list).
  /// Each caller gets its own deep copy, so screens mutating
  /// their rows never mutate each other.
  Future<dynamic> getJson(String path) {
    final existing = _inFlightGets[path];
    if (existing != null) return existing.then(_deepCopy);
    final future = _getJsonOnce(path);
    _inFlightGets[path] = future;
    future.then((_) {
      if (identical(_inFlightGets[path], future)) {
        _inFlightGets.remove(path);
      }
    }, onError: (_) {
      if (identical(_inFlightGets[path], future)) {
        _inFlightGets.remove(path);
      }
    });
    return future.then(_deepCopy);
  }
  dynamic _deepCopy(dynamic v) =>
      v == null ? null : jsonDecode(jsonEncode(v));
  Future<dynamic> _getJsonOnce(String path) async {
    final generation = _cacheGeneration;
    final category = path.startsWith('/api/ad/') ? 'advert' : 'api';
    final cached = _etagCache[path];
    final headers = {..._headers,
      if (cached != null) 'If-None-Match': cached.$1};
    final r = await _client.get(Uri.parse('$base$path'), headers:headers)
        .timeout(const Duration(seconds:25));
    if (r.statusCode == 304 && cached != null) {
      MsDataMeter.instance.record(category, down: r.bodyBytes.length);
      return cached.$2;
    }
    final body = _decode(r, category, path);
    final etag = r.headers['etag'];
    if (generation == _cacheGeneration &&
        etag != null && etag.isNotEmpty && r.bodyBytes.length <= 262144) {
      _etagCache.remove(path);
      _etagCache[path] = (etag, body);
      while (_etagCache.length > _etagCacheCap) {
        _etagCache.remove(_etagCache.keys.first);
      }
    }
    return body;
  }
  /// School/Class community header, shared by every surface.
  /// Cached for five minutes (member counts move slowly) and
  /// coalesced while in flight, so opening School, Class and
  /// My Classes, or pull-refreshing, never refetches it in a
  /// loop. Cleared when the signed-in account changes.
  Future<Map<String,dynamic>> communities({bool force = false}) async {
    final at = _communitiesAt;
    if (!force && _communitiesCache != null && at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 5)) {
      return Map<String,dynamic>.from(
          _deepCopy(_communitiesCache) as Map);
    }
    final generation = _cacheGeneration;
    final r = await getJson('/api/communities');
    final map = Map<String,dynamic>.from(r as Map);
    if (generation == _cacheGeneration) {
      _communitiesCache = map;
      _communitiesAt = DateTime.now();
    }
    return Map<String,dynamic>.from(_deepCopy(map) as Map);
  }
  /// One student's posts only (item 9), by convention with
  /// the backend: GET /api/users/:id/posts answers
  /// {posts: [...]} in the same post shape as /api/posts
  /// (a bare list, or items/data, is also accepted). This
  /// replaces filtering the whole home feed on the phone
  /// just to show one profile. Graceful fallback: null
  /// when the endpoint is not there yet (404), errors, or
  /// answers an unknown shape, and the caller falls back
  /// to posts embedded in /api/users/:id, then to the old
  /// home-feed filter. An empty list is a real answer
  /// (the student has no posts) and never falls back.
  Future<List<dynamic>?> userPosts(String userId) async {
    final id = userId.trim();
    if (id.isEmpty) return null;
    try {
      final r = await getJson(
          '/api/users/${Uri.encodeComponent(id)}/posts');
      return parseUserPosts(r);
    } catch (_) {
      return null;
    }
  }
  Future<dynamic> postJson(String path, [Map<String,dynamic> body = const {}, Duration timeout = const Duration(seconds:25)]) async =>
      _decode(await _client.post(Uri.parse('$base$path'), headers:_headers, body:jsonEncode(body)).timeout(timeout), 'api', path);
  Future<dynamic> patchJson(String path, Map<String,dynamic> body) async =>
      _decode(await _client.patch(Uri.parse('$base$path'), headers:_headers, body:jsonEncode(body)).timeout(const Duration(seconds:25)), 'api', path);
  Future<dynamic> deleteJson(String path) async =>
      _decode(await _client.delete(Uri.parse('$base$path'), headers:_headers).timeout(const Duration(seconds:25)), 'api', path);

  /// True only for accounts created after email confirmation
  /// launched that have not confirmed yet. Existing accounts are
  /// grandfathered server-side and never locked out.
  bool get emailConfirmationRequired =>
      user?['emailConfirmationRequired'] == true;
  String get myEmail => '${user?['email'] ?? ''}';
  Future<Map<String,dynamic>> login(String email, String password) async {
    final oldCookie=cookie, oldUser=user;
    final r = await postJson('/api/auth/login', {'email':email.trim(),'password':password});
    final map = r is Map ? Map<String,dynamic>.from(r) : <String,dynamic>{};
    if (map['user'] is! Map || !_lastHadSessionCookie || !signedIn) {
      cookie=oldCookie; user=oldUser; await _persist();
      throw ApiException(
        'Login did not create a session. Please try again.', 502,
        path:'/api/auth/login',
        errorCode: map['user'] is! Map ? 'missing_user' : 'missing_session_cookie');
    }
    _clearEtagCache();
    user = Map<String,dynamic>.from(map['user'] as Map);
    await _persist();
    try {
      final me = await refreshMe();
      if (me==null) {
        throw ApiException(
          'Login session could not be verified. Please try again.',
          502, path:'/api/me', errorCode:'session_not_verified');
      }
    } on ApiException catch(e) {
      // A busy/unavailable backend must not destroy the new
      // valid local session; only a dead-session answer does.
      if (e.status!=503 && e.status<500) {
        cookie=oldCookie; user=oldUser; await _persist();
        rethrow;
      }
    }
    _notifyAccountChange();
    return map;
  }
  Future<Map<String,dynamic>> signup(Map<String,dynamic> body) async {
    final r = await postJson('/api/auth/signup', body);
    _clearEtagCache();
    user = Map<String,dynamic>.from((r as Map)['user'] as Map);
    await _persist();
    _notifyAccountChange();
    return Map<String,dynamic>.from(r);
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
    _clearEtagCache();
    cookie = null; user = null; await _persist();
    _notifyAccountChange();
    return '${(r as Map)['message'] ?? 'Password reset. Log in with your new password.'}';
  }
  Future<void> logout() async {
    _clearEtagCache();
    try { await postJson('/api/auth/logout'); } catch (_) {}
    cookie = null; user = null; await _persist();
    _notifyAccountChange();
  }
  Future<Map<String,dynamic>?> refreshMe() async {
    final r = await getJson('/api/me');
    final u = (r as Map)['user'];
    if (u == null) {
      // Dead session: no stale etag/communities cache or
      // realtime cursor may survive into the next login.
      _clearEtagCache();
      cookie = null; user = null; await _persist();
      _notifyAccountChange();
      return null;
    }
    final fresh = Map<String,dynamic>.from(u as Map);
    final switched =
        myId.isNotEmpty && '${fresh['id'] ?? ''}' != myId;
    if (switched) _clearEtagCache();
    user = fresh; await _persist();
    if (switched) _notifyAccountChange();
    return user;
  }
  bool get isPremium => msIsPremiumUser(user);
  /// Multipart upload to R2 via backend /api/upload. Returns key/url.
  /// Lite companions (poster, still, low200/low rendition and
  /// meta_* fields) ride in the SAME request, so a video post
  /// is one upload, never an original plus separate companion
  /// uploads burning student data and quota.
  Future<Map<String,dynamic>> uploadMedia(String filePath,String kind,String mime,
      {Map<String,String> fields = const {},
       List<({String field,String path,String mime})> companions = const []}) async {
    final req=http.MultipartRequest('POST',Uri.parse('$base/api/upload'));
    if(signedIn) req.headers['Cookie']=cookie!;
    req.fields['kind']=kind; req.fields['mime']=mime;
    req.fields.addAll(fields);
    req.files.add(await http.MultipartFile.fromPath('file',filePath,
      contentType:MediaType.parse(mime)));
    for(final c in companions){
      req.files.add(await http.MultipartFile.fromPath(c.field,c.path,
        contentType:MediaType.parse(c.mime)));
    }
    final sentBytes = req.files.fold<int>(0,(a,f)=>a+f.length);
    final res=await http.Response.fromStream(await _client.send(req).timeout(const Duration(seconds:120)));
    MsDataMeter.instance.record('upload', up: sentBytes);
    return Map<String,dynamic>.from(_decode(res, 'api', '/api/upload') as Map);
  }
  /// Backfill Lite companions for an existing own/official
  /// key (POST /api/upload/lite-companions). The original
  /// object is never rewritten by the backend.
  Future<Map<String,dynamic>> uploadLiteCompanions(String key,
      {Map<String,String> fields = const {},
       List<({String field,String path,String mime})> companions = const []}) async {
    final req=http.MultipartRequest('POST',
      Uri.parse('$base/api/upload/lite-companions'));
    if(signedIn) req.headers['Cookie']=cookie!;
    req.fields['key']=key;
    req.fields.addAll(fields);
    for(final c in companions){
      req.files.add(await http.MultipartFile.fromPath(c.field,c.path,
        contentType:MediaType.parse(c.mime)));
    }
    final sentBytes = req.files.fold<int>(0,(a,f)=>a+f.length);
    final res=await http.Response.fromStream(await _client.send(req).timeout(const Duration(seconds:120)));
    MsDataMeter.instance.record('upload', up: sentBytes);
    return Map<String,dynamic>.from(_decode(res) as Map);
  }
  /// Which Lite companions exist for a key, and whether the
  /// owner still needs to backfill (GET /api/media/meta).
  Future<Map<String,dynamic>?> mediaMeta(String key) async {
    try{
      final r=await getJson(
        '/api/media/meta?key=${Uri.encodeQueryComponent(key)}');
      return r is Map ? Map<String,dynamic>.from(r) : null;
    }catch(_){ return null; }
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

/// Premium truth for Settings, the Premium section and every
/// Premium-only surface (corrections 3 and 5). Admin and
/// official accounts are Premium, never Free Plan: the old
/// Settings check only looked at premium/verified flags, so
/// Zenas Ayansipe with the pink Admin badge showed Free Plan.
/// A paid subscription is read from verified_until (and the
/// other spellings the API has used); an expired date beats a
/// stale verified flag, admin/official always wins.
const msPremiumAccountNames = {'Zenas Ayansipe', 'MiddleSchools',
  'MiddleSchools Premium', 'Ogunyinka Mercy', 'Promote',
  'MiddleSchools Assistant'};

DateTime? msPremiumUntil(Map? u) {
  if (u == null) return null;
  for (final key in const ['verifiedUntil', 'verified_until',
      'premiumUntil', 'premium_until', 'validUntil', 'valid_until',
      'premiumExpiresAt', 'premium_expires_at']) {
    final v = u[key];
    if (v == null || '$v'.isEmpty || '$v' == 'null') continue;
    if (v is num) {
      // Seconds or milliseconds since epoch.
      final ms = v < 100000000000 ? (v * 1000).toInt() : v.toInt();
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    final n = num.tryParse('$v');
    if (n != null) {
      final ms = n < 100000000000 ? (n * 1000).toInt() : n.toInt();
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    final parsed = DateTime.tryParse('$v');
    if (parsed != null) return parsed;
  }
  return null;
}

bool msIsAdminOrOfficial(Map? u) {
  if (u == null) return false;
  if (msPremiumAccountNames.contains('${u['name'] ?? ''}'.trim())) {
    return true;
  }
  final role = '${u['role'] ?? u['accountType'] ?? ''}'.toLowerCase();
  return u['isAdmin'] == true || u['admin'] == true ||
      u['isOfficial'] == true || u['official'] == true ||
      role == 'admin' || role == 'official';
}

bool msIsPremiumUser(Map? u, {DateTime? now}) {
  if (u == null) return false;
  if (msIsAdminOrOfficial(u)) return true;
  final until = msPremiumUntil(u);
  if (until != null) return until.isAfter(now ?? DateTime.now());
  return u['premium'] == true || u['isPremium'] == true ||
      u['premiumActive'] == true || u['subscribed'] == true ||
      u['verified'] == true;
}

/// Whole days of Premium left, rounding a part day up so the
/// last day still reads as 1 day left, never 0 while active.
int msPremiumDaysLeft(Map? u, {DateTime? now}) {
  final until = msPremiumUntil(u);
  if (until == null) return 0;
  final diff = until.difference(now ?? DateTime.now());
  if (diff.isNegative) return 0;
  return (diff.inMinutes / (24 * 60)).ceil();
}

String msPlanLabel(Map? u, {DateTime? now}) =>
    msIsPremiumUser(u, now: now) ? 'Premium Plan' : 'Free Plan';

/// Parse a /api/users/:id/posts answer: {posts: [...]},
/// {items: [...]}, {data: [...]} or a bare list. Null for
/// anything else, so the caller falls back gracefully.
List<dynamic>? parseUserPosts(dynamic r) {
  if (r is List) return r;
  if (r is Map) {
    for (final key in const ['posts', 'items', 'data']) {
      final v = r[key];
      if (v is List) return v;
    }
  }
  return null;
}
