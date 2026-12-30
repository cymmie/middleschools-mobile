# Safety items held build147 checks (2026-12-30)

Nothing pushed, deployed or released. Held with Corrections 1-7 +
Feature 5 for one deploy on Zenas's word.

Items from the daily safety check 10:27 Lagos:

1. Idowu joy friend-request notification x3: duplicate accounts
   (same name/school/class, different ids) each sent a request.
   Fix: a new friend_request/friend_accept replaces any earlier
   same-person notification row; the notifications list and the
   unread badge count collapse legacy duplicates to one. No
   account or friendship row is deleted; merge/remove of the
   duplicate live accounts still awaits Zenas.
2. Sender security email HTTP 400 recipient bounced (10:02,
   10:12): hard bounce is now terminal. The event is marked
   bounced (never reclaimed for retry) and the recipient hash is
   suppressed, so future Sender mail to that address skips
   silently instead of spamming App-errors. Changing email
   resumes mail. Brevo confirm/reset are user-initiated and not
   blocked. First bounce still logs once for admin visibility.
3. Push no registered device token (10:10): expected for
   PWA-only students, notifications off, or app never opened.
   Silent now for non-call push; a call that cannot ring still
   logs. Stale UNREGISTERED tokens are deleted silently; other
   FCM rejections still log.
4. Segz feed HTTP 500 (09:44-10:01): post_views was read by
   every feed query but no DDL path ever created the table (only
   an index group that fails alone when absent), so a missing
   table 500s the whole feed. ensurePostViews now creates it
   idempotently before feed/view reads, and /api/posts falls
   back to a core-columns answer (same shape, views/shares 0)
   with a throttled sanitised App-errors log instead of 500.

Prepared:
- middleschools-build147.zip: 115 files, 6,457,662 bytes,
  SHA-256 bf3dcf0beae1cd261a10eda40b7c401dd9f70b3d6a1dc9d94b5bc144ee596569
- Markers inside zip: Build 2026-12-30.147, asset query
  20261230147, service worker middleschools-v147, old 146
  markers absent, zero em dashes.

Tests:
- New tests/safety-build147.test.js: 19/19 PASS.
- Updated call-push-fix and push-premium-reactions to the new
  silent stale/no-token behaviour.
- Full backend/PWA suite: 28 test files PASS, three
  consecutive runs.

Owed after approval + joint deploy: live proof Idowu shows
once, no repeat Sender bounce errors, App-errors push noise
gone, feed loads for Segz. Offline pass is not live proof.
Blocked Eze and Zenas school verification pending were watch
items only, untouched (Zenas decides).
