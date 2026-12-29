# Corrections 1-13 + Data Saver default (14) - integration finish
# Mobile v0.3.34+37, PWA build138 (2026-12-29, not deployed, not pushed)

## The 14, one by one
1. 200kbps video rendition. Native encode is exactly
   168kbps video + 32kbps mono audio (360p class, 24fps,
   middleschools/lite_media channel, same transcoder library
   the video_compress plugin already ships). Sent as the
   low200 companion in the same upload request with
   meta_duration and the measured low200_bitrate. Only a
   proven rate (240kbps ceiling) is called low200; over the
   ceiling it goes honestly as legacy low. PWA encode is now
   168+32 too, with the same measured declaration.
2. Lazy tabs. Only Home builds at startup; School, Class,
   Chats and Profile build on first tap and stay alive.
3. One shared realtime connection. While foreground and
   signed in, exactly one WebSocket to /api/realtime
   (cursor in the query and in the hello, changed domains
   become push-equivalent events on the existing bus, feed
   and chat delta-refresh with since cursors, notifications
   refresh on their domain). Reconnect: server bye retryMs
   fast path, otherwise 1s doubling to 30s cap plus jitter.
   Socket stops when the app leaves the foreground. No
   polling added; the only timers left are the existing 60s
   open-chat delta reconcile, the incoming-call fallback
   that runs only when the FCM token never registered, the
   20s socket ping, and in-call status while a call rings.
4. Communities refresh loop fixed. One shared five-minute
   cached /api/communities, coalesced in flight, futures
   created once, never in build.
5. Notification mark-read guard. Mark-read is sent only
   when something is actually unread.
6. Dead syncOnOpen removed everywhere.
7. Test scripts no longer crash without the backend folder
   beside them. lite-delta, lite-video-fcm-callpoll and
   video-call-state resolve paths from the test file and
   skip mobile checks when the sibling repo is absent;
   backend checks still run and decide the exit code.
   Closed app remains FCM only with zero background
   polling, under item 3.
8. Disk cache once, voice 24kbps. Photos, stickers, chat
   files, voice notes, legacy ciphertext and video cache
   once in one bounded 64MB LRU; voice notes record at
   24kbps mono.
9. One-user posts endpoint. GET /api/users/:id/posts with
   cursor pagination and since delta; profile and Promote
   use it first, graceful fallback while undeployed.
10. Animated profile, banner and advert. Animation
    preserved and decoded way down with Data Saver OFF;
    still first frame with it ON. Animated uploads now send
    a still companion (first frame, at most 540px JPEG) in
    the same request, mobile and PWA. Premium stickers
    always animate.
11. Video poster plus tap under Data Saver. Poster (or a
    plain play surface for legacy clips), nothing loads
    until the tap, the tap saves the compressed clip to
    disk and rewatch is zero data. Poster now rides as a
    companion in the same upload request.
12. One photo URL everywhere. Variant parameters removed;
    avatar, feed, chat, story, banner, advert, poster and
    fullscreen share one canonical URL and one cache entry,
    decode caps at every surface.
13. Real TrafficStats meter. Native Android UID rx/tx
    baseline at startup, session MB and MB per 10 minutes
    in Storage and Data, category breakdown as floor.
14. Data Saver default ON. Unset means ON for new
    students; an explicit choice is kept.

## Backfill (own/official old media)
- GET /api/media/meta needsBackfill is honoured on device:
  own avatar/cover on Profile and own/official post media
  in the feed trigger a check, but companions are generated
  only from a file already on the phone (disk cache or an
  explicit owner pick) and posted to
  POST /api/upload/lite-companions. A huge original is
  never downloaded on mobile data just to backfill it; no
  local file means no request at all. One key at a time,
  once per session, remembered when done.
- Static-image variant backfill is not faked: the phone
  ships no image resizer for variant buckets yet, so those
  keys stay honestly needsBackfill and serve the original
  decode-capped until a resizer or the PWA owner flow
  covers them.

## Honest limits
- The Worker cannot transcode old arbitrary video or
  resize old images (no Images binding, no Stream, no zone
  resizing on pages.dev). Legacy media without companions
  serves the original, labelled needsBackfill, until an
  owner device backfills it. No server transcode is claimed.
- WebSocket on Pages: no Durable Object, so each
  connection watches D1 sync_versions itself and is capped
  at 55 seconds (bye max-duration). The client reconnects
  with its cursor and the server reports anything that
  changed in the gap, so nothing is missed, but it is a
  reconnecting socket, not a hibernating one.
- Kotlin (MainActivity lite_media channel) could not be
  compiled in this VM (no Java/Android SDK); it compiles
  in CI. The transcoder API was verified against the
  0.10.5 sources jar. Real-phone proof of the low200
  encode, still frame, socket reconnect on mobile data,
  and backfill is still owed after approval and release.
- Screenshot goldens are generated in CI
  (flutter test --update-goldens); the goldens folder is
  empty locally, so that one suite is excluded from the
  local full run and stated here, not hidden.

## Tests, three consecutive runs, identical counts
Run 1, run 2 and run 3 each:
- Backend: 16 suites, 317 PASS, 0 FAIL
  (backend-corrections 31, call-audio 8, call-push-fix 33,
  chat-reconnect 28, email-confirmation 17,
  email-failure-logging 28, email-linking 28,
  feed-algorithm 16, lite-delta 14, lite-media-variants
  39, lite-video-fcm-callpoll 10, notification-push 15,
  push-premium-reactions 12, realtimekit-comment-reactions
  9, security-login 19, video-call-state 10).
- Mobile tool: 9 suites, all exit 0
  (animated-media 38/38, core-corrections 28,
  feed-media PASS, integration14 42/42, lite-audit 59/59,
  lite-call-advert 20/20, lite-remaining 49/49,
  media-corrections 47/47, video-autoplay 43/43).
- flutter analyze: 0 errors, 7 pre-existing warnings,
  375 pre-existing infos (382 issues, none in the new
  realtime/lite_media/integration14 files).
- flutter test, every suite except screenshot goldens:
  190 passed, 0 failed, All tests passed.
- Zero em dashes in shipped PWA files, mobile lib and
  native code (checked by the suites above).
- Stale tests fixed to intended behaviour along the way:
  version markers 0.3.34+37/build138, canonical photo URL
  (item 12), disk-cache image widget, FilledButton.icon
  finder, profile load mock, chat viewer pump.

## Versions and deploy package
- Mobile v0.3.34+37 (pubspec, drawer, settings, CI
  workflow release names).
- PWA build138: Build 2026-12-29.138 markers in
  index.html, app2.js and worker build field, service
  worker cache middleschools-v138, asset queries
  v=20261229138 in index.min.html and realtimekit loader.
- Deploy zip: middleschools-build138.zip in
  ~/workspace/middleschools (same 115-file list as
  build137, _worker.js from worker.js). Hash recorded in
  the integration report. Not deployed, not pushed.
