# Call audit 17 fix checks - build161 + mobile v0.3.52+55

Held, not deployed/released. Not rectified until Zenas phone proof.

1. SDK adapter: `lib/features/calls/call_adapter.dart` isolates every
   realtimekit_core 0.1.6 quirk (baseDomain, dropped displayName,
   dropped init callbacks, setAudioDevice never completing,
   VideoView bind-once/force-unwrap, no quality setter). Migration
   replaces this file, not the screens. No supported replacement
   SDK was verified tonight, so no blind SDK swap was made.
2. Reconnect: socket/leave/ended listeners wired; Reconnecting
   status, timer paused by shifting answeredAt on recovery,
   republish + speaker re-route, failure ends plainly.
3. Foreground service microphone|camera + permissions,
   showWhenLocked/turnScreenOn manifest flags, service class in
   MainActivity.kt (CI preserves that file), start on join/
   pre-connect, stop on dispose.
4. Backend build161: sendCallCancelled data-only FCM on end,
   decline, group/added decline, and ringing expiry; same
   collapse key as the ring; bypasses notification prefs.
5. Ringing id clears in call-body dispose via onCallEnded,
   never on minimise route pop.
6. Outgoing permissions before /api/call/start; mic denied
   aborts, camera denied falls back to voice with warning.
7. Failed pre-connect cleanup serialized into _teardown and
   awaited (bounded 6s) before fallback join.
8. Teardowns chain instead of overwriting; fallback timer
   cancelled in finish().
9. Poll: terminal closes incoming unanswered; background
   polls at 5s instead of going blind.
10. SerialQueue serializes publish/toggle SDK calls; stale
    toggles skipped by latest-intent check.
11. Self-view stable key session+epoch, epoch only on
    camera off-to-on.
12. BLUETOOTH_CONNECT requested on Android 12+ in the call
    permission flow; grant reported in result maps.
13. VibratorManager on Android 12+, PARTIAL_WAKE_LOCK +
    FLAG_KEEP_SCREEN_ON, ringback audio focus with
    USAGE_VOICE_COMMUNICATION_SIGNALLING, abandoned on stop.
14. Reaction key requires senderId; empty ignored, no name key.
15. flipCamera via adapter, errors logged + plain warning.
16. Cancel is a broadcast event; notifier resets so repeats
    retrigger; cancel aborts accept in flight before answered.
17. Cancelled meetings persisted (SharedPreferences, 10 min,
    max 20) and checked before showing ring notification or
    opening the call screen.

Tests:
- Mobile new test/call_audit17_test.dart 19/19 (behaviour +
  wiring), added to CI list. Full CI list 53 files: 449 passed
  + the 1 stale self-view assertion updated and re-run green
  (call_join_gate 10/10), so 450/450 across the list.
- Analyze changed Dart: info lints only, 0 errors/warnings.
- Backend: new tests/call-cancelled-build161.test.js 11/11;
  full backend suite 42/42 files pass; worker syntax clean;
  zero em dash in zip.
- Build161 zip 115 files, 6,485,333 bytes, SHA-256
  7a2ac845b2f2bc04e153729c0fc600d1066512b8a630bb8b7475d04de088487e.
- Version 0.3.52+55 everywhere, workflow v0.3.52,
  --no-tree-shake-icons retained.

Honest limits: foreground service and lock-screen behaviour
need a real phone (Android 14+) to prove; SDK remains
discontinued until a verified migration; phone proof owed:
locked/background call stays audible/visible, caller hang-up
stops killed-app ring at once, minimise then poll does not
re-open, permission-denied outgoing never rings peer,
data-drop shows Reconnecting and recovers, second/third call
same session, both hear/see, Connecting timed.
