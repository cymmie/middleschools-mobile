# Call deep audit - v0.3.47+50 + build157

Held, not pushed, deployed or released. Phone proof owed.
Supersedes held v0.3.46 media-delay fix (never released).

## Zenas phone proof on v0.3.45 (2026-12-31)
Calls connected, no lag once flowing. Bugs: no caller/receiver
colour; about 30s after timer before both hear; mic/camera
permission said off after he allowed both; receiver hears and
sees Zenas, Zenas cannot see receiver. He ordered exceedingly
deeper audit, every nook.

## Headline root cause (missed by v0.3.44 and v0.3.46 rounds)
Second-call listener death in realtimekit_core 0.1.6: native
exiting events disposeListeners() while Dart attached-flags
stay true, so a repeat call in one app session gets NO
init-completed, self or participant events. Join only via 10s
long-stop, publish flags stale, remote video never appears,
permission state stale. Fix: teardown leaveRoom, then awaited
cleanNative room/participants/self listeners inside the
serialized _teardown future; next init re-registers. release()
never called (disposes once-created native client).

## Every-nook fixes, mobile v0.3.47+50
1. Publish: intent vs self-listener CONFIRMED state, never the
   stale localUser snapshot (defaults false call 1, stale-true
   later). Single-flight + 700ms min interval. Direct
   localUserApis futures with catchError logging: void wrappers
   dropped futures, native PlatformExceptions were unhandled
   and onResult never fires on success or native error.
2. Joined: /api/call/joined posts on media-ready (chosen tracks
   confirmed), 6s bounded force fallback. Caller timer waits
   for real publish, not Accept tap or room join.
3. Remote video: participants-stream snapshot merged, never
   wholesale replace; known videoEnabled/audioEnabled survive
   stale snapshots; active copy wins dedupe; listener-known
   participants survive snapshot absence; isEnabled argument
   stamped authoritative; rebind on every video-on transition,
   per-participant epoch, schedule to 30s.
4. Colour: white removed from palette (Ogunyinka Mercy hashed
   white = no colour), mini-pill name coloured, header/avatar
   ring/self border kept.
5. Permission: native requests serialized in a queue (racing
   toggle-video manufactured false/false), actual camera grant
   returned, missing Dart keys are unknown not denial, warn
   once per call per device.
6. Speaker: applied only when verified via
   getSelectedAudioDevice (native setAudioDevice never
   completes); audio-device change events re-apply route.
7. Identity: callerId/callerAvatar/groupId through FCM and
   incoming poll into CallScreen peerId/avatar/group.
8. Logs: stage logs carry session counter + meeting suffix;
   remote logs transitions only (quota).
9. Display name set explicitly (RtkMeetingInfo.toMap drops it).
10. Toggles optimistic with revert on native error, warnings
    gated on native grant.

## Backend build157
See middleschools checks from backend batch: RTK timeout +
failure logging, ensureCalls before RTK, duplicate ringing
reuse, group invite rows, caller self-answer guard, expiry
grace, duration from joined_at, status expiry throttle,
participant picture, FCM caller identity payload.

## Tests
- New test/call_deep_audit_test.dart 11/11, in CI list.
- Full CI list 48 files, 390/390 passed locally.
- Analyze changed Dart: info lints only, 0 errors/warnings.
- Zero em dashes. Version 0.3.47+50 everywhere, workflow
  v0.3.47, --no-tree-shake-icons retained.

## Honest limits / owed
- Offline proof only. Not rectified until real-phone proof:
  voice and video both directions mobile-to-mobile and
  PWA-to-mobile, both hear, both see, caller camera on,
  media delay timed from answer, no false permission warning,
  peer colour visible, and CRITICALLY second and third call
  in the same app session without force-stop.
- SDK 0.1.6 discontinued; preset quality/simulcast is
  dashboard-only (parent browser check owed): publish and
  subscribe on, video at most 640x360/24 equivalent,
  simulcast off or low layer, waiting room and stage off.
- If delay persists, App-errors stage elapsedMs + session +
  meeting suffix decides the layer.
- Foreground-service mic/camera for backgrounded calls and
  BLUETOOTH_CONNECT runtime request remain open gaps.
