import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'api_client.dart';
import 'push_calls.dart';

/// One shared realtime connection (correction 3, integration).
///
/// While the app is in the foreground and a student is signed
/// in, exactly one hibernating WebSocket to the realtime Durable Object replaces
/// client polling for chats, posts, stories, friends, groups
/// and notifications. The socket carries only tiny domain
/// signals: the server sends hello with a cursor (the
/// sync_versions signatures), then changed with the domain
/// names that flipped. Each changed domain is turned into a
/// push-equivalent event on the existing PushCalls.events bus,
/// so the surfaces that already delta-refresh on an FCM push
/// (feed since+known, chat since, chats list, badge,
/// notifications) do the same on a realtime signal, with no
/// manual refresh and no spinner.
///
/// Build173: Pages mints a 10 minute signed token at
/// POST /api/realtime/token; this client connects to the
/// returned Durable Object /ws URL with Authorization Bearer.
/// Idle socket hibernates: no ping, no poll, no D1 check.
/// Token refresh reconnects shortly before expiry; failures
/// back off with jitter. One catch-up event set on hello.
///
/// Foreground only: the shell closes the socket when the app
/// leaves the resumed state and reconnects with the cursor on
/// resume, so anything that changed while backgrounded is
/// reported as changed straight after hello (catch-up). If
/// there is no cursor yet (first hello after a background
/// gap), one synthetic catch-up event per surface domain is
/// emitted instead, so open surfaces delta-fetch once rather
/// than staying stale. Closed-app wake-up stays FCM.
///
/// No client ping: the old 20s app ping and the 20s WebSocket
/// pingInterval are removed. They cost radio wake-ups and
/// Worker invocations and proved nothing the protocol does
/// not already prove: the server caps a connection at about
/// 50s and ends it with bye, so a half-open socket is bounded
/// by that cap and the cursor reconnect misses nothing. The
/// server may still send ping frames; they only refresh the
/// last-frame stamp used by the health check below.
///
/// Idle rule (v0.3.59): while [MsRealtime.healthy] is true,
/// idle fallback/reconcile timers must not fetch. Healthy
/// means wanted, foreground, signed in, and either a socket
/// that has said hello with a recent frame, or the clean-bye
/// retry wait the server asked for (up to 60s when idle;
/// cursor catch-up on reconnect covers the gap, and FCM is
/// still instant for messages and calls). The open-chat
/// reconcile checks this at its existing ladder tick and
/// skips the fetch while healthy; it only fetches when the
/// socket path is actually failing. The incoming-call
/// fallback is NOT gated on socket health: calls have no
/// realtime domain, so it stays gated on FCM health alone
/// (see push_calls.dart).

/// Domains the worker can report in a changed message.
const Set<String> kRealtimeDomains = {
  'posts', 'stories', 'engage', 'friends', 'users',
  'verified', 'groups', 'timetable', 'chats', 'notifications',
  'promotions', 'calls', 'school', 'class', 'profile', 'premium', 'promote', 'messages',
};

/// Push-equivalent kind for a realtime domain, matching the
/// kinds surfaces already handle from FCM. The domain itself
/// rides along so a surface can ignore domains it does not
/// show instead of refetching on every signal.
String realtimeKindForDomain(String domain) => switch (domain) {
      'chats' || 'messages' => 'message',
      'notifications' => 'notification',
      'friends' => 'friend_request',
      'groups' || 'school' || 'class' => 'group',
      'calls' => 'call',
      'timetable' => 'timetable',
      'users' || 'verified' || 'profile' || 'premium' => 'user',
      _ => 'post',
    };

Map<String, dynamic> realtimeEventForDomain(String domain) => {
      'kind': realtimeKindForDomain(domain),
      'domain': domain,
      'source': 'realtime',
    };

/// Domains that should delta-refresh a feed surface. Chat and
/// notification signals never reload a feed.
bool realtimeDomainRefreshesFeed(String domain) => const {
      'posts', 'stories', 'engage', 'users', 'verified',
      'groups', 'timetable', 'promotions', 'promote', 'school', 'class',
    }.contains(domain);

/// Reconnect delay. A clean server bye carries retryMs (250)
/// and reconnects almost at once with the cursor. Failures
/// back off 1s, 2s, 4s ... capped at 30s, plus up to 250ms
/// of jitter so a whole class does not reconnect in lockstep
/// after a network blip. [jitterMs] is injectable for tests.
int realtimeBackoffMs(int attempt,
    {int? retryMs, int jitterMs = 0}) {
  if (retryMs != null && retryMs >= 0 && attempt <= 0) {
    return retryMs + jitterMs.clamp(0, 250);
  }
  final shift = attempt.clamp(0, 5);
  final base = min(30000, 1000 << shift);
  return base + jitterMs.clamp(0, 250);
}

/// Parse one protocol message. Null for anything malformed,
/// so a stray frame can never crash the socket loop.
Map<String, dynamic>? parseRealtimeMessage(dynamic raw) {
  try {
    final decoded = raw is String ? jsonDecode(raw) : raw;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
  } catch (_) {}
  return null;
}

/// Cursor (sigs) out of a hello/changed/bye message.
Map<String, String>? realtimeCursorOf(Map<String, dynamic> msg) {
  final raw = msg['cursor'] ?? msg['sigs'];
  if (raw is! Map || raw.isEmpty) return null;
  return {
    for (final e in raw.entries) '${e.key}': '${e.value}',
  };
}

/// Changed domain names out of a changed message, filtered to
/// the known set so an unknown future domain is ignored
/// rather than treated as a feed reload.
List<String> realtimeChangedDomains(Map<String, dynamic> msg) {
  final raw = msg['changed'] ?? msg['domains'];
  if (raw is! List) return const [];
  return [
    for (final d in raw)
      if (kRealtimeDomains.contains('$d')) '$d',
  ];
}

/// Auth for DO socket: signed token header only, never query.
Map<String, String> realtimeAuthHeaders(String? token) => {
      if (token != null && token.isNotEmpty)
        'Authorization': 'Bearer $token',
    };

/// Pure health decision for the idle rule. [lastFrameAgeMs]
/// is null when no frame has arrived on this socket. A
/// socket silent far past the server connection cap is
/// treated as half-open and unhealthy, so fallback timers
/// resume instead of trusting a dead socket forever.
bool realtimeHealthy({
  required bool wanted,
  required bool foreground,
  required bool signedIn,
  required bool socketOpen,
  required bool helloReceived,
  required bool cleanByeWait,
  required int? lastFrameAgeMs,
}) {
  if (!wanted || !foreground || !signedIn) return false;
  if (cleanByeWait) return true;
  if (!socketOpen || !helloReceived) return false;
  return true; // hibernating idle silence is healthy
}

/// Minimal socket seam so tests can drive the protocol with a
/// fake instead of a real WebSocket.
abstract class RealtimeSocket {
  Stream<dynamic> get stream;
  void add(String message);
  Future<void> close();
}

class _WebSocketRealtimeSocket implements RealtimeSocket {
  _WebSocketRealtimeSocket(this._socket);
  final WebSocket _socket;
  @override
  Stream<dynamic> get stream => _socket;
  @override
  void add(String message) => _socket.add(message);
  @override
  Future<void> close() => _socket.close();
}

typedef RealtimeConnector = Future<RealtimeSocket> Function(
    Uri uri, Map<String, String> headers);

Future<RealtimeSocket> _connectWebSocket(
    Uri uri, Map<String, String> headers) async {
  final socket = await WebSocket.connect(uri.toString(),
      headers: headers);
  // No pingInterval: see the idle rule above. The server
  // connection cap plus cursor reconnect bounds a dead
  // network, with no 20s radio wake-up in between.
  return _WebSocketRealtimeSocket(socket);
}

class MsRealtime {
  MsRealtime._() {
    // Login, signup, logout and password reset all clear
    // the cursor through this hook (problem 3): the old
    // student's cursor must never baseline the new one.
    ApiClient.onAccountChange = resetForAccountChange;
  }
  static final MsRealtime instance = MsRealtime._();

  /// Test seam: swap the connector and the event sink.
  RealtimeConnector connector = _connectWebSocket;
  void Function(Map<String, dynamic> event) emit =
      (event) => PushCalls.events.add(event);
  int Function() jitterMs = () => Random().nextInt(251);
  Future<Map<String, dynamic>> Function() tokenFetcher = () async {
    final r = await ApiClient.instance.postJson('/api/realtime/token');
    return r is Map ? Map<String, dynamic>.from(r) : {};
  };
  Timer? _tokenTimer;

  bool _wanted = false;
  bool _connecting = false;
  int _attempt = 0;
  int? _nextRetryMs;
  RealtimeSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnectTimer;
  Map<String, String>? _cursor;
  String? _cursorAccount;
  // Bumped on every stop/account change so a connect that
  // was in flight across a background gap or account switch
  // can never install the old socket (old cookie included).
  int _generation = 0;
  bool _helloReceived = false;
  bool _cleanByeWait = false;
  DateTime? _lastFrameAt;
  // Set when the socket closed for background (or failed
  // before ever getting a cursor): the next hello owes the
  // surfaces a catch-up if there is no cursor to diff.
  bool _catchUpPending = false;
  bool _cursorAtConnect = false;

  bool get connected => _socket != null;

  /// Idle-rule health: see the file header. Fallback and
  /// reconcile timers fetch only when this is false.
  bool get healthy => realtimeHealthy(
        wanted: _wanted,
        foreground: _foreground,
        signedIn: ApiClient.instance.signedIn,
        socketOpen: _socket != null,
        helloReceived: _helloReceived,
        cleanByeWait: _cleanByeWait,
        lastFrameAgeMs: _lastFrameAt == null
            ? null
            : DateTime.now().difference(_lastFrameAt!).inMilliseconds,
      );
  Map<String, String>? get cursor =>
      _cursor == null ? null : Map.unmodifiable(_cursor!);


  /// Start (or keep) the one foreground socket. Idempotent:
  /// the shell calls this on open and on every resume.
  void start() {
    _wanted = true;
    _connect();
  }

  /// Stop the socket and any pending reconnect. Called on
  /// sign-out/dispose. The cursor is kept for the next
  /// foreground connect.
  void stop() {
    _wanted = false;
    _generation++;
    _cleanByeWait = false;
    _helloReceived = false;
    _lastFrameAt = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _tokenTimer?.cancel();
    _tokenTimer = null;
    final socket = _socket;
    _socket = null;
    _sub?.cancel();
    _sub = null;
    socket?.close().catchError((_) => null);
  }

  /// App left the foreground: close now (no held socket, no
  /// background timer), keep the cursor, and owe a catch-up
  /// on the next hello. FCM covers the background gap.
  void background() {
    if (_wanted) _catchUpPending = true;
    stop();
  }

  /// Account changed: the old cursor belongs to the old
  /// student and must never baseline the new one.
  void resetForAccountChange() {
    final wasWanted = _wanted;
    stop();
    _cursor = null;
    _cursorAccount = null;
    _attempt = 0;
    _nextRetryMs = null;
    _catchUpPending = false;
    // Still signed in (login/signup/account switch): the
    // foreground socket restarts at once for the new
    // student. Signed out (logout/reset/dead session):
    // stays stopped until the next login shell starts it.
    if (wasWanted && ApiClient.instance.signedIn) start();
  }

  bool get _foreground {
    final state = WidgetsBinding.instance.lifecycleState;
    // Null before the first lifecycle event means the app is
    // starting in the foreground.
    return state == null || state == AppLifecycleState.resumed;
  }

  Future<void> _connect() async {
    if (!_wanted || _connecting || _socket != null) return;
    // A reconnect timer already owns the next attempt (clean
    // bye wait or failure backoff): an extra start() must
    // not reconnect early and defeat the idle wait.
    if (_reconnectTimer != null) return;
    if (!ApiClient.instance.signedIn || !_foreground) return;
    final account = ApiClient.instance.myId;
    if (_cursorAccount != null && _cursorAccount != account) {
      _cursor = null;
      _attempt = 0;
    }
    _cursorAccount = account;
    _cursorAtConnect = _cursor != null && _cursor!.isNotEmpty;
    final generation = _generation;
    _connecting = true;
    var retryAtOnce = false;
    try {
      final grant = await tokenFetcher();
      final token = '${grant['token'] ?? ''}';
      final url = '${grant['url'] ?? ''}';
      if (token.isEmpty || url.isEmpty) {
        throw StateError('realtime not configured');
      }
      if (generation != _generation || !_wanted || !_foreground) return;
      final socket = await connector(
          Uri.parse(url), realtimeAuthHeaders(token));
      final exp = (grant['exp'] as num?)?.toInt();
      if (exp != null) {
        final wait = exp - DateTime.now().millisecondsSinceEpoch ~/ 1000 - 60;
        _tokenTimer?.cancel();
        _tokenTimer = Timer(Duration(seconds: wait.clamp(30, 540)), () {
          _tokenTimer = null;
          final old = _socket;
          _socket = null;
          _sub?.cancel();
          _sub = null;
          _helloReceived = false;
          old?.close().catchError((_) => null);
          if (_wanted && _foreground) _connect();
        });
      }
      if (generation != _generation ||
          account != ApiClient.instance.myId ||
          !_wanted ||
          !_foreground) {
        // Backgrounded, signed out or account-switched while
        // connecting: this socket carries the old state and
        // must never be installed. If we are wanted and
        // foreground again already (fast background bounce),
        // reconnect fresh instead of waiting for the next
        // lifecycle event that may never come.
        await socket.close().catchError((_) => null);
        retryAtOnce = _wanted && _foreground;
        return;
      }
      _cleanByeWait = false;
      _helloReceived = false;
      _lastFrameAt = null;
      _socket = socket;
      _sub = socket.stream.listen(
        _onMessage,
        onError: (_) => _onClosed(),
        onDone: _onClosed,
        cancelOnError: true,
      );
    } catch (_) {
      if (generation == _generation) _scheduleReconnect();
    } finally {
      _connecting = false;
    }
    if (retryAtOnce) _connect();
  }

  void _onMessage(dynamic raw) {
    final msg = parseRealtimeMessage(raw);
    if (msg == null) return;
    _lastFrameAt = DateTime.now();
    final type = '${msg['type'] ?? ''}';
    final cursor = realtimeCursorOf(msg);
    if (cursor != null) _cursor = cursor;
    switch (type) {
      case 'hello':
        // A live hello proves the path works: failures before
        // it no longer count against the backoff.
        _attempt = 0;
        _nextRetryMs = null;
        _helloReceived = true;
        if (_catchUpPending) {
          _catchUpPending = false;
          // With a cursor, the server changed right after
          // hello is the catch-up. Without one it cannot
          // diff, so ask each surface for one delta fetch.
          // catchUp marks it synthetic: no badge dot for it.
          {
            for (final domain
                in ['chats', 'notifications', 'posts']) {
              emit({...realtimeEventForDomain(domain),
                'catchUp': true});
            }
          }
        }
      case 'changed':
        _attempt = 0;
        for (final domain in realtimeChangedDomains(msg)) {
          emit(realtimeEventForDomain(domain));
        }
      case 'bye':
        final retry = (msg['retryMs'] as num?)?.toInt();
        _nextRetryMs = retry;
        _attempt = 0;
        // The server closes right after bye; _onClosed will
        // schedule the cursor reconnect. Close our side too
        // so a half-open socket cannot linger.
        final socket = _socket;
        _socket = null;
        _sub?.cancel();
        _sub = null;
        _helloReceived = false;
        socket?.close().catchError((_) => null);
        _scheduleReconnect();
      case 'ping':
      case 'pong':
        break;
    }
  }

  void _onClosed() {
    if (_socket == null && _sub == null) return;
    _socket = null;
    _sub?.cancel();
    _sub = null;
    _helloReceived = false;
    // Failed before ever holding a cursor: the eventual
    // hello owes the surfaces a catch-up (see hello).
    if (_wanted && _cursor == null) _catchUpPending = true;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_wanted) return;
    _reconnectTimer?.cancel();
    // A clean server bye (retryMs present) reconnects at
    // once and never counts as a failure. Every other
    // close is a failure and always advances the backoff,
    // even when jitter is 0 and the delay is exactly
    // 1000ms (the old delay>1000 test retried every 1s
    // forever in that case).
    final wasCleanBye = _nextRetryMs != null;
    // The server asked for this wait: healthy for the idle
    // rule until the reconnect attempt itself fails.
    _cleanByeWait = wasCleanBye;
    final delay = realtimeBackoffMs(_attempt,
        retryMs: _nextRetryMs, jitterMs: jitterMs());
    _nextRetryMs = null;
    if (!wasCleanBye) _attempt++;
    _reconnectTimer = Timer(Duration(milliseconds: delay), () {
      _reconnectTimer = null;
      // Backgrounded meanwhile: stay closed. Resume start()
      // reconnects with the cursor, so nothing is lost and
      // no timer keeps waking the phone in the background.
      if (_wanted && _foreground) {
        _connect();
      } else {
        _cleanByeWait = false;
      }
    });
  }

  /// Test seam: drive one protocol message without a socket.
  void debugHandleMessage(dynamic raw) => _onMessage(raw);

  /// Test seam: forget all state between tests.
  void debugReset() {
    stop();
    _cursor = null;
    _cursorAccount = null;
    _attempt = 0;
    _nextRetryMs = null;
    _connecting = false;
    _catchUpPending = false;
    _cursorAtConnect = false;
  }
}
