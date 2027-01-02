import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../features/calls/call_screen.dart';
import 'api_client.dart';
import 'theme.dart';

/// Native push + phone-style ringing (Zenas 2026-12-27).
///
/// Incoming premium calls ring like a phone call, never as a quiet
/// notification:
/// - FCM is data-only + Android high priority (worker), so a killed
///   or backgrounded app wakes in the background handler below and
///   posts a full-screen-intent call notification whose sound and
///   vibration loop (FLAG_INSISTENT) until answer/decline/timeout,
///   with Accept and Decline actions. Accept opens the call screen
///   and answers; Decline ends the call on the server from the
///   background isolate without opening the app.
/// - With the app open, the incoming poll / FCM foreground message
///   opens the incoming call screen directly, which rings the system
///   ringtone + vibration natively (MainActivity) over the lock
///   screen until answer, decline, caller hang-up or 45s timeout.
const _callNotificationId = 771001;
const _callChannelId = 'middleschools_calls_v2';
const _msgChannelId = 'middleschools_messages';

AndroidNotificationDetails _callDetails(int timeoutMs) =>
    AndroidNotificationDetails(
      _callChannelId, 'Incoming calls',
      channelDescription: 'MiddleSchools Premium incoming calls',
      importance: Importance.max, priority: Priority.max,
      category: AndroidNotificationCategory.call,
      fullScreenIntent: true, ongoing: true, autoCancel: false,
      visibility: NotificationVisibility.public,
      playSound: true, enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 700, 400, 700, 1200]),
      audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
      // FLAG_INSISTENT (4) loops sound + vibration until dismissed;
      // FLAG_NO_CLEAR (32) keeps it until answer/decline/timeout.
      additionalFlags: Int32List.fromList([4, 32]),
      timeoutAfter: timeoutMs,
      actions: [
        AndroidNotificationAction('accept', 'Accept',
            showsUserInterface: true, cancelNotification: true),
        AndroidNotificationAction('decline', 'Decline',
            showsUserInterface: false, cancelNotification: true),
      ],
    );

Future<void> _initLocal(FlutterLocalNotificationsPlugin local,
    {bool background = false}) async {
  await local.initialize(
    const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher')),
    onDidReceiveNotificationResponse: background
        ? null
        : PushCalls._onNotificationResponse,
    onDidReceiveBackgroundNotificationResponse:
        _onBackgroundNotificationResponse,
  );
  final android = local.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(AndroidNotificationChannel(
    _callChannelId, 'Incoming calls',
    description: 'MiddleSchools Premium incoming calls',
    importance: Importance.max, playSound: true, enableVibration: true,
    vibrationPattern: Int64List.fromList([0, 700, 400, 700, 1200]),
    audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
  ));
  await android?.createNotificationChannel(const AndroidNotificationChannel(
    _msgChannelId, 'Messages and notifications',
    description: 'Messages, likes, comments, friend requests and updates',
    importance: Importance.high, playSound: true, enableVibration: true,
  ));
}

Map<String, dynamic> _callData(Map<dynamic, dynamic> d) => {
      'meetingId': '${d['meetingId'] ?? ''}',
      'kind': '${d['callKind'] ?? d['kind'] ?? 'voice'}' == 'video'
          ? 'video'
          : 'voice',
      'callerName': '${d['callerName'] ?? 'Premium call'}',
      if ('${d['callerId'] ?? ''}'.isNotEmpty)
        'callerId': '${d['callerId']}',
      if ('${d['callerAvatar'] ?? ''}'.isNotEmpty)
        'callerAvatar': '${d['callerAvatar']}',
      if ('${d['groupId'] ?? ''}'.isNotEmpty)
        'groupId': '${d['groupId']}',
      'ringUntil': int.tryParse('${d['ringUntil'] ?? ''}') ??
          DateTime.now().millisecondsSinceEpoch + 45000,
      if (d['createdAt'] != null)
        'createdAt': int.tryParse('${d['createdAt']}') ??
            DateTime.now().millisecondsSinceEpoch,
    };

/// Persisted cancelled meetings (audit 17): a delayed ring
/// push arriving after its cancel must never resurrect.
Future<void> rememberCancelledMeeting(String meetingId) async {
  if (meetingId.isEmpty) return;
  cancelledMeetings.remember(
      meetingId, DateTime.now().millisecondsSinceEpoch);
  try {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    final kept = <String>[];
    for (final e in prefs.getStringList('ms_cancelled_calls') ?? []) {
      final at = int.tryParse(e.split('|').last) ?? 0;
      if (now - at <= CancelledMeetings.ttlMs) kept.add(e);
    }
    kept.removeWhere((e) => e.startsWith('$meetingId|'));
    kept.add('$meetingId|$now');
    await prefs.setStringList('ms_cancelled_calls',
        kept.length > 20 ? kept.sublist(kept.length - 20) : kept);
  } catch (_) {}
}

Future<bool> meetingWasCancelled(String meetingId) async {
  if (meetingId.isEmpty) return false;
  final now = DateTime.now().millisecondsSinceEpoch;
  if (cancelledMeetings.isCancelled(meetingId, now)) return true;
  try {
    final prefs = await SharedPreferences.getInstance();
    for (final e in prefs.getStringList('ms_cancelled_calls') ?? []) {
      final parts = e.split('|');
      if (parts.first == meetingId &&
          now - (int.tryParse(parts.last) ?? 0) <=
              CancelledMeetings.ttlMs) {
        cancelledMeetings.remember(meetingId, now);
        return true;
      }
    }
  } catch (_) {}
  return false;
}

Future<void> _showCallNotification(
    FlutterLocalNotificationsPlugin local, Map<String, dynamic> call) async {
  final remaining = (call['ringUntil'] as int) -
      DateTime.now().millisecondsSinceEpoch;
  if (remaining <= 0) return;
  if (await meetingWasCancelled('${call['meetingId'] ?? ''}')) return;
  // Respect the student's call-notification switch (read straight
  // from prefs so it also holds in the background isolate).
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('notifications') == false ||
        prefs.getBool('notify_calls') == false) return;
  } catch (_) {}
  await local.show(
    _callNotificationId,
    '${call['callerName']} is calling',
    'Incoming ${call['kind']} call - MiddleSchools Premium',
    NotificationDetails(android: _callDetails(remaining)),
    payload: jsonEncode(call),
  );
}

/// Per-kind notification switches, read straight from prefs so the
/// gate holds in the background/killed isolate too (mirrors
/// AppSettings.allowsNotification).
Future<bool> _prefsAllow(String kind) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('notifications') == false) return false;
    final k = kind.toLowerCase();
    bool on(String key) => prefs.getBool(key) != false;
    if (k.contains('call')) return on('notify_calls');
    if (k.contains('friend')) return on('notify_friend_requests');
    if (k.contains('like') || k.contains('reaction') ||
        k.contains('comment') || k.contains('mention')) {
      return on('notify_likes_comments');
    }
    if (k.contains('school') || k.contains('event') ||
        k.contains('announce') || k.contains('assignment') ||
        k.contains('badge') || k.contains('giveaway') ||
        k.contains('club')) return on('notify_school');
    return on('notify_messages');
  } catch (_) {
    return true;
  }
}

/// Stable id per event: an FCM redelivery replaces the same alert
/// instead of stacking a duplicate.
int notificationIdFor(Map<dynamic, dynamic> d) {
  final nid = '${d['nid'] ?? ''}';
  if (nid.isNotEmpty) return nid.hashCode & 0x7fffffff;
  return ('${d['kind']}|${d['actorId']}|${d['groupId']}|${d['title']}')
          .hashCode &
      0x7fffffff;
}

/// Real notification alert (message, like, comment, mention, friend
/// request, giveaway, badge, event, club): heads-up with sound and
/// vibration, tap opens Chats for messages or Notifications for
/// the rest. Works foreground, background and killed because the
/// worker sends data-only high-priority FCM and this posts it.
Future<void> _showMessageNotification(
    FlutterLocalNotificationsPlugin local, Map<dynamic, dynamic> d) async {
  final kind = '${d['kind'] ?? 'notification'}';
  if (!await _prefsAllow(kind)) return;
  await local.show(
    notificationIdFor(d),
    '${d['title'] ?? 'MiddleSchools'}',
    '${d['body'] ?? 'New notification'}',
    const NotificationDetails(
        android: AndroidNotificationDetails(
            _msgChannelId, 'Messages and notifications',
            channelDescription:
                'Messages, likes, comments, friend requests and updates',
            importance: Importance.high, priority: Priority.high,
            category: AndroidNotificationCategory.message,
            visibility: NotificationVisibility.public,
            playSound: true, enableVibration: true, autoCancel: true)),
    payload: jsonEncode(
        d.map((k, v) => MapEntry('$k', '$v'))),
  );
}

Future<void> _declineOnServer(String meetingId) async {
  if (meetingId.isEmpty) return;
  try {
    await ApiClient.instance.restore();
    await ApiClient.instance
        .postJson('/api/call/decline', {'meetingId': meetingId});
  } catch (_) {}
}

/// FCM background/killed-app entry point. Must stay top-level.
@pragma('vm:entry-point')
Future<void> _onBackgroundMessage(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  ui.DartPluginRegistrant.ensureInitialized();
  final d = message.data;
  try {
    final local = FlutterLocalNotificationsPlugin();
    await _initLocal(local, background: true);
    if (isCallCancelKind('${d['kind']}')) {
      await rememberCancelledMeeting('${d['meetingId'] ?? ''}');
      await local.cancel(_callNotificationId);
    } else if ('${d['kind']}' == 'call') {
      await _showCallNotification(local, _callData(d));
    } else if (message.notification != null) {
      // The worker sends Android tokens a notification payload
      // plus data: Android itself already displays that payload
      // in the background/killed state (channel
      // middleschools_messages, tap routes through
      // onMessageOpenedApp/getInitialMessage). Posting a local
      // copy here as well showed every message/like twice.
      // Calls stay data-only, so the ring above is ours alone.
      return;
    } else {
      // Data-only (legacy token row, or no notification
      // payload): post the alert ourselves so text/message
      // and every other real notification still arrives
      // off-app. Foreground onMessage always posts locally,
      // because Android does not display the payload there.
      await _showMessageNotification(local, d);
    }
  } catch (_) {}
}

/// Notification action entry point for a backgrounded/killed app.
/// Decline ends the call on the server without opening the app;
/// Accept opens the app (showsUserInterface) and the foreground
/// response handler routes it to the call screen.
@pragma('vm:entry-point')
Future<void> _onBackgroundNotificationResponse(
    NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  ui.DartPluginRegistrant.ensureInitialized();
  if (response.actionId != 'decline') return;
  try {
    final payload = jsonDecode(response.payload ?? '{}') as Map;
    final local = FlutterLocalNotificationsPlugin();
    await _initLocal(local, background: true);
    await local.cancel(_callNotificationId);
    await rememberCancelledMeeting('${payload['meetingId'] ?? ''}');
    await _declineOnServer('${payload['meetingId'] ?? ''}');
  } catch (_) {}
}

/// Register the killed/background-app FCM handler. Called from
/// main() before runApp (Firebase requires registration before the
/// app starts for the callback handle to be stored natively), and
/// again from PushCalls.init as a no-op re-register if main could
/// not initialise Firebase. The handler itself stays top-level.
void registerPushBackgroundHandler() {
  FirebaseMessaging.onBackgroundMessage(_onBackgroundMessage);
}

/// Initialise Firebase once (main and PushCalls.init both call
/// this; a second initializeApp would throw duplicate-app and
/// skip token/foreground wiring), then register the background
/// handler.
Future<void> initFirebaseForPush() async {
  if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  registerPushBackgroundHandler();
}

/// Incoming-call watch decision: FCM push is the ring path.
/// The slow foreground fallback poll runs only for Premium
/// students whose push token never registered on this phone,
/// so a broken push setup can never silently stop ringing,
/// and a healthy phone never polls at all. It is deliberately
/// NOT gated on realtime socket health: calls have no
/// realtime domain, so a healthy socket says nothing about
/// ringing. Socket health gates chat reconcile only.
bool incomingFallbackPollNeeded(
        {required bool premium, required bool pushHealthy}) =>
    premium && !pushHealthy;

class PushCalls {
  /// Foreground realtime bus: FCM arrival wakes open chats to sync
  /// silently, no manual refresh and no spinner.
  static final events = StreamController<Map<String, dynamic>>.broadcast();
  static final _local = FlutterLocalNotificationsPlugin();
  static const _native = MethodChannel('middleschools/calls');
  static Timer? _poll;
  static bool _pollInFlight = false;
  static String? _ringingId;
  static BuildContext? _context;
  static Map<String, dynamic>? _pendingCall;
  static bool _pendingAutoAccept = false;
  static bool _listenersWired = false;

  /// Notification switches synced to the server with the token:
  /// Android displays the notification payload itself when the
  /// app is background/killed, so the server must honour the
  /// student's switches before sending (Zenas 2026-12-28).
  static Map<String, bool> _prefsPayload() {
    final a = AppSettings.instance;
    return {
      'notifications': a.notifications,
      'notifyMessages': a.notifyMessages,
      'notifyCalls': a.notifyCalls,
      'notifyFriendRequests': a.notifyFriendRequests,
      'notifyLikesComments': a.notifyLikesComments,
      'notifySchool': a.notifySchool,
    };
  }

  static String? _lastToken;
  static bool _tokenRegistered = false;

  static Future<void> _registerToken(String? token) async {
    if (token == null || token.isEmpty) return;
    _lastToken = token;
    if (!ApiClient.instance.signedIn) return;
    // Retry with backoff: one silent failure used to leave the
    // server with no token for this phone, so notifications never
    // arrived and nothing anywhere said why (2026-12-28).
    for (final wait in [Duration.zero, Duration(seconds: 2),
        Duration(seconds: 6)]) {
      if (wait != Duration.zero) await Future.delayed(wait);
      if (!ApiClient.instance.signedIn) return;
      try {
        await ApiClient.instance.postJson('/api/fcm/token', {
          'token': token,
          'platform': 'android',
          'prefs': _prefsPayload(),
        });
        _tokenRegistered = true;
        // Push is healthy now: the fallback ring poll stands down.
        _poll?.cancel();
        _poll = null;
        return;
      } catch (_) {}
    }
    _tokenRegistered = false;
    _reportPushProblem('fcm token registration failed after retries');
  }

  /// Sanitised trace to the admin App-errors card (kind push).
  /// Never the token itself.
  static void _reportPushProblem(String message) {
    if (!ApiClient.instance.signedIn) return;
    ApiClient.instance.postJson('/api/client-errors', {
      'errors': [
        {'kind': 'push', 'message': message,
         'source': 'mobile/push', 'view': 'push'},
      ],
    }).catchError((_) => null);
  }

  /// Logout / account deletion: invalidate this phone's FCM
  /// token so the signed-out student's messages and calls stop
  /// arriving on a shared phone. The server row is pruned when
  /// FCM reports the token unregistered, and the next login
  /// mints and registers a fresh token via init(). Never
  /// blocks sign-out on a network failure.
  static Future<void> unregisterToken() async {
    _tokenRegistered = false;
    _lastToken = null;
    try {
      await initFirebaseForPush();
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  /// Re-sync token + notification switches after the student
  /// changes Notification settings.
  static Future<void> syncTokenPrefs() async {
    try {
      await initFirebaseForPush();
      await _registerToken(await FirebaseMessaging.instance.getToken());
    } catch (_) {}
  }
  /// Set when a non-message notification is tapped; the shell
  /// listens and opens the Notifications screen.
  static final openNotifications = ValueNotifier<int>(0);

  static Future<void> init() async {
    try {
      await _initLocal(_local);
      final android = _local.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
      // App opened by tapping/accepting the ringing notification
      // while killed: route to the call screen once the shell (and
      // its context) is up; the incoming watch consumes the pending.
      final launch = await _local.getNotificationAppLaunchDetails();
      final resp = launch?.notificationResponse;
      if (launch?.didNotificationLaunchApp == true && resp != null) {
        _onNotificationResponse(resp);
      }
      await _maybeAskFullScreenIntent();
    } catch (_) {}
    try {
      // Killed-app ring handler: already registered in main()
      // before runApp; this re-registers (no-op) and initialises
      // Firebase only if main could not.
      await initFirebaseForPush();
      final msg = FirebaseMessaging.instance;
      final perm = await msg.requestPermission(
          alert: true, badge: true, sound: true);
      if (perm.authorizationStatus == AuthorizationStatus.denied) {
        // Token still registers (the student may allow later in
        // system settings), but Android will not display alerts
        // meanwhile: leave a trace instead of silent nothing.
        _reportPushProblem(
            'notification permission denied on this phone');
      }
      // init() runs at login and again in the shell: wire the
      // message listeners once or every foreground alert stacks
      // duplicate local notifications. Wire before getToken so a
      // token refresh during startup is never missed.
      if (_listenersWired) {
        // A token that never landed (offline at login) retries on
        // every later init instead of waiting for a refresh.
        if (!_tokenRegistered && _lastToken != null) {
          await _registerToken(_lastToken);
        } else {
          await _registerToken(await msg.getToken());
        }
        return;
      }
      _listenersWired = true;
      msg.onTokenRefresh.listen(_registerToken);
      await _registerToken(await msg.getToken());
      FirebaseMessaging.onMessage.listen((m) {
        final d = m.data;
        events.add(Map<String, dynamic>.from(d));
        if (isCallCancelKind('${d['kind']}')) {
          _local.cancel(_callNotificationId);
          final mid = '${d['meetingId'] ?? ''}';
          if (mid.isNotEmpty) {
            if (_ringingId == mid) _ringingId = null;
            if (_pendingCall?['meetingId'] == mid) {
              _pendingCall = null;
            }
            rememberCancelledMeeting(mid);
            emitCallCancelled(mid);
          }
        } else if ('${d['kind']}' == 'call') {
          // App open: the call screen rings natively. Posting
          // the insistent notification too raced _openCall's
          // cancel and could land after it, double-ringing.
          _openCall(_callData(d));
        } else {
          _showMessageNotification(_local, {
            ...d,
            'title': d['title'] ?? m.notification?.title ?? 'MiddleSchools',
            'body': d['body'] ?? m.notification?.body ?? 'New notification',
          });
        }
      });
      void opened(RemoteMessage? m) {
        if (m == null) return;
        events.add(Map<String, dynamic>.from(m.data));
        if ('${m.data['kind']}' == 'call') {
          _openCall(_callData(m.data));
        } else if (m.data.isNotEmpty) {
          _routeNotification(m.data);
        }
      }
      FirebaseMessaging.onMessageOpenedApp.listen(opened);
      opened(await msg.getInitialMessage());
    } catch (_) { /* FCM Android config pending; poll fallback below. */ }
  }

  /// Android 14+ only auto-grants full-screen intents to calling and
  /// alarm apps. If not granted, send the student to the system
  /// toggle once; the insistent heads-up notification still rings
  /// meanwhile, so calls are never silent either way.
  static Future<void> _maybeAskFullScreenIntent() async {
    try {
      final can = await _native.invokeMethod<bool>('canUseFullScreenIntent');
      if (can != false) return;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('ms_fsi_asked') == true) return;
      await prefs.setBool('ms_fsi_asked', true);
      await _native.invokeMethod('openFullScreenIntentSettings');
    } catch (_) {}
  }

  /// Tap on a message alert opens Chats; every other real
  /// notification opens the Notifications screen.
  static void _routeNotification(Map<dynamic, dynamic> d) {
    final kind = '${d['kind'] ?? ''}';
    if (kind == 'message' || kind == 'group_message') {
      shellTab.value = 3;
    } else {
      openNotifications.value++;
    }
  }

  static void _onNotificationResponse(NotificationResponse response) {
    Map payload;
    try {
      payload = jsonDecode(response.payload ?? '{}') as Map;
    } catch (_) {
      return;
    }
    if ('${payload['kind'] ?? ''}' != 'call' &&
        payload['meetingId'] == null) {
      _routeNotification(payload);
      return;
    }
    final meetingId = '${payload['meetingId'] ?? ''}';
    if (meetingId.isEmpty) return;
    if (response.actionId == 'decline') {
      _local.cancel(_callNotificationId);
      if (_ringingId == meetingId) _ringingId = null;
      rememberCancelledMeeting(meetingId);
      emitCallCancelled(meetingId);
      _declineOnServer(meetingId);
      return;
    }
    // Tap or Accept: open the call screen; Accept answers at once.
    _openCall(Map<String, dynamic>.from(payload),
        autoAccept: response.actionId == 'accept');
  }

  static Future<void> _openCall(Map<String, dynamic> call,
      {bool autoAccept = false}) async {
    final meetingId = '${call['meetingId'] ?? ''}';
    if (meetingId.isEmpty || meetingId == _ringingId) return;
    if (await meetingWasCancelled(meetingId)) return;
    if (busyCallDecision(activeMeetingId: activeCallMeetingId.value,
        incomingMeetingId: meetingId) == 'busy') {
      // Already in a call: decline busy, never second SDK init.
      await rememberCancelledMeeting(meetingId);
      await _declineOnServer(meetingId);
      return;
    }
    if (meetingId == _ringingId) return;
    final context = _context;
    if (context == null || !context.mounted) {
      _pendingCall = call;
      _pendingAutoAccept = autoAccept;
      return;
    }
    _ringingId = meetingId;
    _pendingCall = null;
    // The call screen rings natively; stop the notification loop.
    _local.cancel(_callNotificationId);
    final ringUntil = call['ringUntil'] as int?;
    final createdAt = call['createdAt'] as int? ??
        (ringUntil != null ? ringUntil - 45000 : null);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CallScreen(
          peerName: '${call['callerName'] ?? 'Premium call'}',
          peerId: '${call['callerId'] ?? ''}'.isEmpty
              ? null : '${call['callerId']}',
          groupId: '${call['groupId'] ?? ''}'.isEmpty
              ? null : '${call['groupId']}',
          peerAvatar: '${call['callerAvatar'] ?? ''}'.isEmpty
              ? null : '${call['callerAvatar']}',
          kind: '${call['kind'] ?? 'voice'}',
          meetingId: meetingId,
          incoming: true,
          autoAccept: autoAccept,
          createdAtMs: createdAt,
          // Ringing id clears only when the call body truly
          // disposes (audit 5): minimising pops this route
          // while the call lives in the overlay pill, and
          // clearing there let polls re-open the same call.
          onCallEnded: () {
            if (_ringingId == meetingId) _ringingId = null;
            _local.cancel(_callNotificationId);
          },
        ),
      ),
    ).whenComplete(() {
      _local.cancel(_callNotificationId);
    });
  }

  static Future<void> showNotification(String title, String body,
      {String kind = 'message'}) async {
    if (!AppSettings.instance.allowsNotification(kind)) return;
    try {
      await _showMessageNotification(
          _local, {'title': title, 'body': body, 'kind': kind});
    } catch (_) {}
  }

  /// Premium incoming-call watch while the app is open.
  /// FCM foreground push opens the ringing screen at once (see
  /// init); there is no 2s poll on a healthy phone. One single
  /// check on shell open catches a call that started ringing
  /// while the app was opening. Only when the FCM token never
  /// registered does a slow 5s foreground fallback poll run,
  /// so ringing is preserved even with broken push. Off-app
  /// ringing is the FCM full-screen notification above.
  /// Non-premium never checks or polls, protecting quota.
  static void startIncomingPoll(BuildContext context) {
    _context = context;
    _poll?.cancel();
    _poll = null;
    if (_pendingCall != null) {
      final pending = _pendingCall!;
      final auto = _pendingAutoAccept;
      _pendingCall = null;
      _pendingAutoAccept = false;
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _openCall(pending, autoAccept: auto));
    }
    if (!ApiClient.instance.isPremium) return;
    _checkIncomingOnce();
    if (!incomingFallbackPollNeeded(
        premium: true, pushHealthy: _tokenRegistered)) {
      return;
    }
    // Idle rule: fallback only (push unhealthy), and no-call
    // answers back off 5s,10s,20s,30s cap instead of asking
    // every 5s forever. FCM remains the instant path. The
    // ladder stops entirely in the background (no timer
    // waking a backgrounded phone); onResume re-arms it with
    // one catch-up check.
    var idleStep = 0;
    void scheduleFallback() {
      const ladder = [5, 10, 20, 30];
      _poll = Timer(Duration(seconds: ladder[idleStep]), () {
        if (WidgetsBinding.instance.lifecycleState !=
            AppLifecycleState.resumed) {
          _poll = null;
          return;
        }
        if (_pendingCall != null) {
          final pending = _pendingCall!;
          final auto = _pendingAutoAccept;
          _pendingCall = null;
          _pendingAutoAccept = false;
          _openCall(pending, autoAccept: auto);
          idleStep = 0;
        } else {
          _checkIncomingOnce();
          if (idleStep < ladder.length - 1) idleStep++;
        }
        scheduleFallback();
      });
    }
    scheduleFallback();
  }

  /// Back to foreground: only a phone whose FCM never
  /// registered needs a catch-up incoming check plus the
  /// fallback ladder re-armed. A push-healthy phone does
  /// zero extra requests on resume.
  static void onResume(BuildContext context) {
    if (!incomingFallbackPollNeeded(
        premium: ApiClient.instance.isPremium,
        pushHealthy: _tokenRegistered)) {
      return;
    }
    startIncomingPoll(context);
  }

  static Future<void> _checkIncomingOnce() async {
    if (_pollInFlight || _ringingId != null) return;
    _pollInFlight = true;
    try {
      final r =
          await ApiClient.instance.getJson('/api/call/incoming') as Map;
      final call = r['call'];
      if (call is Map && '${call['meetingId']}' != _ringingId) {
        final data = _callData({
          'meetingId': call['meetingId'],
          'callKind': call['kind'],
          'callerName': call['callerName'],
          'callerId': call['callerId'],
          'callerAvatar': call['callerAvatar'],
          'groupId': call['groupId'],
          'createdAt': call['createdAt'],
          'ringUntil': (int.tryParse('${call['createdAt']}') ??
                  DateTime.now().millisecondsSinceEpoch) +
              45000,
        });
        // App open: screen rings natively; no insistent
        // notification to race its cancel.
        _openCall(data);
      }
    } catch (_) {
    } finally {
      _pollInFlight = false;
    }
  }

  static void stop() {
    _poll?.cancel();
  }
}
