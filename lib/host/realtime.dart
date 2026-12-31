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
/// in, exactly one WebSocket to GET /api/realtime replaces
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
/// Honest platform limit: the Pages worker caps a connection
/// at 55 seconds (bye, reason max-duration) because there is
/// no Durable Object hibernating socket. This client
/// reconnects with its cursor, so the server immediately
/// reports anything that changed while the socket was down
/// and nothing is missed. Reconnect uses exponential backoff
/// with jitter after a failure, and the short server retryMs
/// after a clean bye.
///
/// Foreground only: the shell stops the socket when the app
/// leaves the resumed state. Closed-app wake-up stays FCM.
/// No polling is added here. The only timers left in the app
/// are the existing 60s open-chat delta reconcile and the
/// incoming-call fallback that runs only when the FCM token
/// never registered (plus in-call status while a call rings).

/// Domains the worker can report in a changed message.
const Set<String> kRealtimeDomains = {
  'posts', 'stories', 'engage', 'friends', 'users',
  'verified', 'groups', 'timetable', 'chats', 'notifications',
  'promotions',
};

/// Push-equivalent kind for a realtime domain, matching the
/// kinds surfaces already handle from FCM. The domain itself
/// rides along so a surface can ignore domains it does not
/// show instead of refetching on every signal.
String realtimeKindForDomain(String domain) => switch (domain) {
      'chats' => 'message',
      'notifications' => 'notification',
      'friends' => 'friend_request',
      'groups' => 'group',
      'timetable' => 'timetable',
      'users' || 'verified' => 'user',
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
      'groups', 'timetable', 'promotions',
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
  final raw = msg['changed'];
  if (raw is! List) return const [];
  return [
    for (final d in raw)
      if (kRealtimeDomains.contains('$d')) '$d',
  ];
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
  // A dead network must surface as a close, not a silent
  // half-open socket that never reconnects.
  socket.pingInterval = const Duration(seconds: 20);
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

  bool _wanted = false;
  bool _connecting = false;
  int _attempt = 0;
  int? _nextRetryMs;
  RealtimeSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  Map<String, String>? _cursor;
  String? _cursorAccount;

  bool get connected => _socket != null;
  Map<String, String>? get cursor =>
      _cursor == null ? null : Map.unmodifiable(_cursor!);

  Uri get _uri {
    final base = Uri.parse(ApiClient.base);
    return Uri(
      scheme: base.scheme == 'http' ? 'ws' : 'wss',
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: '/api/realtime',
      queryParameters: {
        if (_cursor != null && _cursor!.isNotEmpty)
          'cursor': jsonEncode(_cursor),
      },
    );
  }

  /// Start (or keep) the one foreground socket. Idempotent:
  /// the shell calls this on open and on every resume.
  void start() {
    _wanted = true;
    _connect();
  }

  /// Stop the socket and any pending reconnect. Called when
  /// the app leaves the foreground and on sign-out/dispose.
  /// The cursor is kept for the next foreground connect.
  void stop() {
    _wanted = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _pingTimer?.cancel();
    _pingTimer = null;
    final socket = _socket;
    _socket = null;
    _sub?.cancel();
    _sub = null;
    socket?.close().catchError((_) => null);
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
    if (!ApiClient.instance.signedIn || !_foreground) return;
    final account = ApiClient.instance.myId;
    if (_cursorAccount != null && _cursorAccount != account) {
      _cursor = null;
      _attempt = 0;
    }
    _cursorAccount = account;
    _connecting = true;
    try {
      final socket = await connector(_uri, {
        if (ApiClient.instance.signedIn)
          'Cookie': ApiClient.instance.cookie!,
      });
      if (!_wanted || !_foreground) {
        await socket.close().catchError((_) => null);
        return;
      }
      _socket = socket;
      _sub = socket.stream.listen(
        _onMessage,
        onError: (_) => _onClosed(),
        onDone: _onClosed,
        cancelOnError: true,
      );
      // Cursor hello: tell the server the baseline we already
      // hold (it also rides in the query string, so a change
      // during the gap is reported straight after hello).
      socket.add(jsonEncode({
        'type': 'hello',
        'protocol': 1,
        if (_cursor != null) 'cursor': _cursor,
        if (_cursor != null) 'sigs': _cursor,
      }));
      if (_cursor != null) {
        socket.add(jsonEncode({'type': 'sigs', 'sigs': _cursor}));
      }
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 20),
          (_) {
        try {
          _socket?.add(jsonEncode({'type': 'ping'}));
        } catch (_) {
          _onClosed();
        }
      });
    } catch (_) {
      _scheduleReconnect();
    } finally {
      _connecting = false;
    }
  }

  void _onMessage(dynamic raw) {
    final msg = parseRealtimeMessage(raw);
    if (msg == null) return;
    final type = '${msg['type'] ?? ''}';
    final cursor = realtimeCursorOf(msg);
    if (cursor != null) _cursor = cursor;
    switch (type) {
      case 'hello':
        // A live hello proves the path works: failures before
        // it no longer count against the backoff.
        _attempt = 0;
        _nextRetryMs = null;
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
        _pingTimer?.cancel();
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
    _pingTimer?.cancel();
    _pingTimer = null;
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
    final delay = realtimeBackoffMs(_attempt,
        retryMs: _nextRetryMs, jitterMs: jitterMs());
    _nextRetryMs = null;
    if (!wasCleanBye) _attempt++;
    _reconnectTimer = Timer(Duration(milliseconds: delay), () {
      _reconnectTimer = null;
      if (_wanted && _foreground) _connect();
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
  }
}
