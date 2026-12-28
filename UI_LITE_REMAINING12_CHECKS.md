# Remaining 12 audit - v0.3.33+36 (2026-12-28, not pushed)

## Already correct, re-verified
- Animated profile/banner: original-file pick, GIF/WebP mime kept,
  no resize re-encode, muted visible-only looping video, animated
  decode without cacheWidth still-frame.
- Premium animated comment stickers: shared 83-id catalog,
  Emoji/Characters tabs, Premium gate, MS_STICKER:<real id>,
  animated render in comment and picker.
- NovaBase calls: caller ping ringback from Calling, Ringing only
  on server ringing, mic/camera republish so both ends hear/see,
  join gate, group tiles, minimise overlay.
- Advert: Sponsored card unconditional, bundled logo/artwork,
  Smart Link only from Learn More tap, one shared /api/ad/like
  fetch per session.

## Gaps found and fixed
1. Autoplay lowest/DataSaver: Data Saver selected nothing. New
   lib/host/lite_data.dart msVideoVariantUrl asks msv=360 under
   Data Saver, msv=480 normal mobile autoplay, msv=720 explicit
   fullscreen. Used by post, story, chat, fullscreen and looping
   players. Autoplay stays unmuted, visible-only, no tap gate.
2. FCM zero polling: DM/group 4s, incoming-call 2s and call-status
   2s ticks ran while backgrounded. All network ticks are now
   resumed-only; off-app ringing is FCM. Foreground realtime
   cadence unchanged.
3. Advert: a failed shared /api/ad/like fetch poisoned the whole
   session. It now clears so the next card retries. Advert bytes
   metered as their own category.
4. Exact image variant URLs: msImageVariantUrl (bucketed msw
   96/192/360/540/720/1080, msq 72 or 55 Data Saver, msf=webp)
   now used for avatar, post image/poster, story, profile and
   school covers, Promote media, chat thumb/image, notification
   thumb, menu thumb and fullscreen viewer. Animated GIF/WebP/
   HEIC, external and signed URLs untouched.
5. Delta compressed: API sends Accept-Encoding gzip (never br,
   Dart cannot decode Brotli), bounded 32-entry ETag conditional
   GET cache reuses the decoded body on 304, cleared on account
   change. Feed since+known delta kept.
6. APK omission: tool/audit-apk-omission.mjs. Bundled assets and
   fonts total about 1.17MB (art 647KB, icon-512 185KB, fonts
   326KB, past questions 14KB). One unreferenced bundled file:
   assets/art/giveaway-rocket.png (omission candidate, kept for
   approval). icon-1024, presentation art, ui-approved and
   ui-evidence confirmed not bundled. split-per-abi on.
   --no-tree-shake-icons and R8-off remain: enabling either needs
   const-icon audit / device proof with realtimekit and firebase,
   not a blind flip.
7. Upload compression: Data Saver now lowers picker quality to
   55 and caps at 960px (story 720x1280) on post/chat/story;
   oversize static images refused on the phone in lite_media.
   Video stays LowQuality 24fps with audio.
8. Bounded cache: LocalCache capped 768KB per value (list tail
   kept) and 4MB total oldest-first. Settings measured and
   cleared the wrong directory; it now measures and clears the
   real ms-media-cache (64MB LRU) and scans app support. Stale
   .part downloads pruned. Encrypted-media bytes cache 80 to 24.
9. MB/10min measurement: MsDataMeter counts real API, advert,
   upload and media-cache bytes by category; Storage and Data
   shows session MB and MB per 10 minutes. tool/measure-data.mjs
   computes the same rate from bytes/seconds, JSON or stdin.
   Streamed video bytes are platform-reported, so this is a
   measured floor, not the carrier bill.

## Backend contract still owed (mobile ready, safe no-op today)
The worker reads only the pathname for /media/, so msw/msq/msf
and msv are ignored until the backend serves exact-size WebP
variants and 360/480/720 renditions (including legacy uploads).
No client change will be needed then. ETag/304 likewise starts
saving the day the worker sends ETags.

## Tests
- node tool/test-lite-remaining.mjs: 48/48 PASS (new).
- node animated-media 38/38, lite-audit 70/70, lite-call-advert
  20/20, video-autoplay 43/43 PASS.
- node tool/test-feed-media.mjs FAILS 3/3 in this VM on the
  backend worker feed draw (friend slice got 2, wants 3). It
  executes ../../middleschools/worker.js, untouched by this
  mobile task; pre-existing or parallel-worker state.
- flutter analyze changed files: no errors, 17 pre-existing infos.
- flutter test lite_remaining + lite_video + lite_call_advert +
  animated_media + novabase_call + notification_push +
  email_linking: 46/46 All tests passed.
- Zero em dashes in lib. Not pushed, not released, no secrets.

## Still needs real-phone proof after approval/release
Unmuted autoplay data rate with Data Saver on/off, animated
profile/banner and comment stickers, caller ping and both
hear/see, killed-app FCM ring with zero background polling,
advert display, Storage meter reading after 10 minutes use.
