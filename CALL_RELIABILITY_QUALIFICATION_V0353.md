# Call Reliability Qualification v0.3.53

Date: 2027-01-01 Africa/Lagos. Held, not pushed/released/deployed.
Not production-ready until real-phone qualification passes.

## Confirmed issues and fixes
1. Foreground service silently swallowed failure and always
   reported success to Flutter; started microphone|camera
   regardless of grants. Fix: permission-aware native start
   (mic denied cannot start; camera denied video starts
   microphone-only degraded), real started/degraded/error
   result, callServiceState, service state in service class,
   Flutter ensureCallService logs service-started/failed and
   retries after permission grant, on join, and on video-on.
   Manifest already had FOREGROUND_SERVICE,
   FOREGROUND_SERVICE_MICROPHONE, FOREGROUND_SERVICE_CAMERA,
   microphone|camera type, showWhenLocked/turnScreenOn.
2. Prepare could consume 25s of 45s ring window. Fix: 6s
   prepare timeout, serial Accept fallback unchanged.
3. Concurrent incoming call during live call could init SDK
   twice on singleton. Fix: activeCallMeetingId registry;
   different meeting declined busy + remembered cancelled,
   never opened. Same meeting reopens existing.
4. Background/killed Decline did not remember cancelled
   meeting, delayed ring push could resurrect. Fix: remember
   before server decline.
5. Reconnect could no-op: confirmed flags stayed true, no
   deadline, no video rebind. Fix: reset confirmed flags,
   self epoch bump, remote rebind schedule, 30s reconnect
   deadline then plain failure + server end, timer pause
   preserved from v0.3.52.
6. Speaker apply not serialized, rapid toggle could repeat
   same route. Fix: SerialQueue + optimistic target flip.
7. Join gate retry/stall did not re-check held/init-failed.
   Fix: both refuse while held or init failed.
Preserved v0.3.52: 11-channel clean, serialized teardown,
prepare during ringing, Accept releases prepared, cancel
push backend build161, reconnect listeners, permissions
before outgoing ring, busy/ringing-id dispose clearing.

## SDK decision
realtimekit_core 0.1.6 is discontinued (pub output:
"1 package is discontinued"; Cloudflare Flutter UI Kit
release notes state Flutter SDKs discontinued). No blind
swap in v0.3.53. Migration plan: native Android
RealtimeKit Core behind call_adapter.dart boundary,
preserve UI/signalling/backend/history, qualify second/
third call, background service, audio routing, VideoView
binding on real phones before replacing. Adapter isolation
is partial: screen still uses localUserApis/audio devices/
VideoView directly, so migration touches screen; do not
claim drop-in.

## Backend
Inspected worker.js: start/invite/incoming/status/prepare/
join/joined/end/decline, prepare marks nothing answered,
auth + premium + participant gates, caller rejoin does not
mark answered, end/decline sends call_cancelled to peer/
caller/ringing invitees, group/added decline clears own
invite + cancel. Build161 deployed live 2026-12-31
(production 91e30612.middleschools.pages.dev per browser
report in parent context). No backend change in v0.3.53,
no new deploy. Live FCM delivery still phone proof.

## Tests executed
- New test/call_reliability_v0353_test.dart: 11 tests
  (service plan/retry, busy, gate guards, background
  decline, reconnect wiring, prepare timeout, five
  consecutive 11-channel teardown cycles).
- Call suites: 75/75 passed.
- Full CI test list locally: 475/475 passed.
- flutter analyze changed Dart: 0 errors, 0 warnings,
  21 info lints.
- Backend: worker syntax ok; call-cancelled 11/11,
  hardening 33/33, history 20/20, latency 18/18,
  prepare 8/8, video-call-state 10/10, audio/push pass.
- Android build/CI: not run (held, no push). Screenshot
  goldens are CI-only.

## Device qualification: NOT established
Owed on real phones, signed minified APK: voice/video
both directions mobile-mobile and PWA-mobile, both hear,
both see, caller camera on, Connecting timed, second/
third/fifth call same session no force-stop, foreground/
background/killed incoming, caller hang-up stops ring,
notification Accept/Decline, speaker/earpiece/Bluetooth/
wired, mute/flip/camera recovery, minimise/lock/return,
WiFi-mobile switch + temporary loss recovery, group
voice/video, permission denied/granted mid-flow,
foreground service locked/background audible+visible.

## Remaining blockers
Discontinued SDK migration; phone qualification above;
adapter incomplete; forced media-ready after 2.5s can
start caller timer before audio proof; teardown clean
failure still proceeds after bounded wait; group snapshot
rebind only first video tile; preset quality dashboard
check owed. Assessment: release candidate held for
approval, not production-ready.

## Audit follow-up fixes
Async service failure verified via callServiceState 700ms
after enqueue with retry; duplicate body dispose no longer
stops live call service; end() stops service directly.
Backend joined resurrection fixed: expireRinging before
joined and status/ended predicate on UPDATE. This backend
change is held, not deployed; needs next build deploy.
Remaining backend gaps documented by audit: broad
callParticipant, group caller membership, prepare token
full join token/no revocation, duplicate-start race,
poll-driven expiry, Web Push cancel absent, token
rebinding/logout cleanup, no call sync domain.
