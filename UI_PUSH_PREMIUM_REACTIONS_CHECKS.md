# Correction 5 + 6 checks (2026-12-28)

Prepared, tested offline, not deployed/released. PWA build 133
(carries undeployed builds 129-132), mobile v0.3.27+30 (carries
undeployed v0.3.25-v0.3.26).

## Correction 5: comment long-press reactions Premium only
- Zenas: only Premium users can pull up the long-press reaction
  picker on comments. Tap Like/Love stays free for everybody.
- Server enforced: `/api/comments/:id/react` returns 403
  `premiumRequired` for any reaction other than love from a
  non-premium student, so no client can bypass it. Removing your
  own reaction is always allowed (expired Premium included).
- Mobile: long-press by a non-premium student opens a Premium
  upsell sheet (Get Premium - ₦1,000 / 30 days), not the picker.
- PWA: picker blocked for non-premium comments with a Premium
  toast; post reactions unchanged (Zenas named comments only).

## Correction 6: mobile notifications not coming
- Root cause: non-call FCM was data-only, so delivery waited for
  the app background isolate to post the notification. Android
  Doze and OEM battery killers defer or drop that isolate, so
  alerts never appeared background/killed. Failures were also
  completely silent (return 0, no trace).
- Fix: non-call FCM now carries a notification payload
  (title/body) with Android channel `middleschools_messages`,
  default sound, high priority, tag = event id. Android itself
  displays it foreground-adjacent/background/killed; tap routes
  via the data payload (Chats for messages, Notifications for
  the rest); foreground still shows in-app. Web tokens get the
  webpush notification + tag, so no duplicate PWA alert.
- Calls unchanged: data-only, app owns ringing loop/full-screen.
- Notification switches sync from mobile with the FCM token
  (platform + prefs columns on fcm_tokens) and the server
  honours them before sending, since Android displays the
  payload itself. Settings toggle re-syncs immediately.
- PushCalls.init listeners wired once (login + shell double-init
  stacked duplicate foreground alerts).
- Failure visibility: missing FCM secret, OAuth failure, no
  registered token, and per-token HTTP errors now log to
  App-errors kind `push`, sanitised and throttled, token never
  logged. Next failed test shows the exact reason.

## Tests
- New executed `tests/push-premium-reactions.test.js` 12/12:
  real worker, in-memory D1, stubbed OAuth/FCM fetch, real RSA
  JWT signing. Free wow/like 403, free love 200 with FCM
  notification payload + channel + tag, premium wow 200,
  expired-premium removal allowed and new picker reaction 403,
  prefs-off suppresses server-side, FCM 403 logged kind push,
  no-token logged, calls data-only, build133, zero em dashes.
- All 10 node suites: 168/168 PASS. Syntax PASS
  worker/app2/app3/sw. Stale build132 test markers updated.
- No local Flutter SDK: Dart compile/test is CI proof still
  owed before release.
- Evidence: ui-evidence/push-premium-reactions-sheet.jpg

## Next after approval
One bulk deploy build133 changed files, bulk push mobile
v0.3.27 CI/release, then phone proof: killed-app message alert
with sound, tap opens Chats, like/friend alert opens
Notifications, switches off suppress, call still rings once,
comment long-press free upsell vs Premium picker. If an alert
still fails, App-errors kind `push` shows why.
