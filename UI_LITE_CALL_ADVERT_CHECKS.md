# Mobile v0.3.31+34 checks (2026-12-28, mobile only, PWA backend untouched)

- Caller: Calling... with ping-ping ringback from the first second;
  Ringing... only when server confirms other phone ringing; ping
  stops on peer joined/decline/no-answer/end. Mic/video re-publish
  retries after join so both ends hear/see.
- FCM: GitHub Secret FCM_SERVICE_ACCOUNT wired in Actions
  deploy-backend job, shape-validated (service_account, project
  middleschools-9e524), synced to Cloudflare Pages production
  secret via wrangler. Never in repo, never in APK. Secret value
  itself still must be added in GitHub repo Settings by browser
  (Firebase service-account JSON); Cloudflare secret is write-only
  and cannot be read back. Until added, job warns and old
  Cloudflare secret stays.
- Video/avatar/picture Lite: autoplay unmuted no tap, visible
  only, one audible; stream-first Range play (no whole-file
  pre-download), looping avatar cache cap 3MB, total cache 64MB,
  upload LowQuality 24fps + small poster, image pickers 72 quality
  max 1280, feed/chat/notification image cacheWidth caps.
- Advert: profile picture bundled logo always displays, banner
  fallback bundled artwork, one shared /api/ad/like fetch per
  session instead of per card. Smart Link tap-only unchanged.
- Notifications: token register/retry, channels, killed-app
  handler unchanged from v0.3.30; delivery depends on FCM secret
  above plus real-phone proof.
- Tests x3: lite-call-advert 20/20, video-autoplay 44 PASS,
  feed-media PASS, each run 1/2/3. Zero em dashes. No secret
  value in app tree. Dart test test/lite_call_advert_test.dart
  added to CI (no local Flutter; CI compile owed).
- Not pushed, not released. Phone proof owed after approval:
  caller ping, both hear, video/avatar autoplay + data rate,
  advert display, killed-app notification.
