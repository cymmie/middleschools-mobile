# Lite video / FCM secret / call poll checks (2026-12-28)

Prepared PWA build134 + mobile v0.3.28+31. Tested offline,
NOT deployed, no quota burned.

## 1. Old video Tap to retry + data (Mercy 15d screenshot)
Root causes: legacy video uploaded before Lite compression
has no poster and is uncompressed; it auto-downloaded at
60 percent visible, initialize timed out at 25s on slow data
(181KB/s in screenshot) into black Tap to retry, retry
restarted the download; scrolled-past controllers were only
paused, ExoPlayer kept buffering them.
Fix: `videoAutoplayAllowed` - no poster or Data Saver on
means tap-to-play only ("Tap to play - saves data"), zero
download on scroll. New Lite videos with poster keep
unmuted autoplay. Fully offscreen controller disposed so
buffering stops. Initialize timeout 25s -> 90s (feed and
fullscreen player).

## 2. FCM_SERVICE_ACCOUNT missing
Worker now accepts FCM_SERVICE_ACCOUNT plus
FIREBASE_SERVICE_ACCOUNT, FIREBASE_SERVICE_ACCOUNT_JSON,
FCM_SERVICE_ACCOUNT_JSON, GOOGLE_SERVICE_ACCOUNT,
FIREBASE_ADMIN_SDK, FCM_SERVER_ACCOUNT; value plain JSON or
base64 JSON; escaped private-key newlines handled. Truly
missing logs every known name in App-errors kind push.
Note: if the Cloudflare secret exists under none of these
names, parent browser must check the exact name in
Cloudflare Pages settings and rename/add it; code cannot
read a name it does not know.

## 3. Call poll 401
Server /api/call/incoming with stale/no session answers
200 {call:null}, never 401, no D1 touch. PWA poll: any 401
sets callPollAuthDead, 60s backoff, no App-errors spam.

## Tests
- New tests/lite-video-fcm-callpoll.test.js 10/10 executed
  worker (alias+base64 FCM send, alias plain send, missing
  logged, poll unauthenticated 200, source gates).
- Dart test/lite_video_test.dart added to CI test list
  (compile is CI proof, no local Flutter).
- All 11 node suites 176/176 PASS. The realtimekit suite
  was stale since the split-parts deploy; updated to parts
  join byte-exact + build134 and passes 9/9.
- node --check worker/app2/app3 PASS, zero em dashes.

Evidence: ui-evidence/lite-video-fcm-callpoll-sheet.jpg
Next after approval: one bulk deploy build134 changed files
+ bulk push v0.3.28 CI/release, then phone proof: scroll
Mercy old video (no download, tap plays), data use, killed
notification, call poll App-errors clean.
