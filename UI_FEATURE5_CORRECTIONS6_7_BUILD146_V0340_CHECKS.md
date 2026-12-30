# Feature 5 + Corrections 6-7 held build146 v0.3.40

Held batch only. Nothing pushed, deployed or released. Mobile stays
v0.3.40+43 (same permanent signing route), PWA/backend markers bumped
to build146. Joint deploy/release with Corrections 1-5 after Zenas
approval; live PWA and real-phone proof still owed.

## Feature 5 - delete own comment/reply within 24 hours
- Backend: DELETE /api/comments/:id (+ POST .../delete alias),
  DELETE /api/club-comments/:id (+ alias). Author only (403),
  unauthenticated 401, missing 404, older than 24h 410
  "Comments can only be deleted within 24 hours." Exactly 24h allowed.
- Top-level delete cascades replies (incl. legacy descendants),
  reactions, likes, notifications. Reply delete removes only itself.
- GET comments (post + club) include canDelete per comment.
- PWA: red Delete beside Like/Reply/time when canDelete, confirm
  first, DOM remove + count update, 410 toast + button removed.
  Club comments same. Mirrored index.html -> app3.js late block.
- Mobile: red Delete beside Like/Reply in post_card.dart (long-press
  reactions untouched), confirm dialog, in-flight lock, list/count
  update, 410 handling. Club comments sheet same.

## Correction 6 - mobile post views, PWA exact
- Backend owner-only views everywhere mobile renders a post card:
  feed, profile/user posts (already), one-post GET (was always null,
  fixed), search, saved, feed delta, user-posts delta. Non-owner
  always null; no count leaks.
- Mobile display: eye icon + bold count + "views · only you can see
  this" under counts row (own posts only, including 0). Wraps to its
  own line so exact text fits 390px; PWA keeps it in the counts row.
- Recording: existing MsVideoVisibility infrastructure, at least 50%
  visible (or covering 50% of viewport for tall cards), one
  fire-and-forget POST /api/posts/:id/view per post per session,
  deduped across sections, seed posts skipped, own posts recorded
  (PWA parity), no local count increment, failures silent, no polling.
- Club posts and promoted cards: no views, same as PWA.

## Correction 7 - mobile School verification
- Settings row "School verification" after Privacy, cap icon, opens
  SchoolVerificationScreen mirroring PrivacyScreen patterns.
- Exact PWA texts: verified / pending ("Your school verification is
  pending - a teacher or class rep of your school will confirm
  you.") / request ("Confirm you truly belong to your school." +
  gold "Request school verification"), toasts, Students awaiting
  verification list, Verify/Reject only when canVerify.
- Backend fix: canVerify now includes class rep of the school,
  matching who approve/reject already accepted.
- Error state with Try again, pull-to-refresh, in-flight locks.

## Prepared
- Build146 zip: workspace/middleschools/middleschools-build146.zip,
  115 files, 6,455,696 bytes,
  SHA-256 c401373a48ac525ecc57c4d6f0d555589da5f62b15f9ec278d9e27907d089679.
  Markers Build 2026-12-30.146 / middleschools-v146 / 20261230146
  verified inside zip, old build145 markers absent, zero em dashes
  in shipped text files.
- Evidence: ui-evidence/feature5-corrections6-7-build146-v0340-evidence.png
  (labelled summary sheet, not phone screenshots).

## Tests
- Backend/PWA: 27 test files PASS, 3 consecutive runs. New:
  comment-delete-24h 33 checks, post-views 20 checks.
- Mobile: full CI list 38 files, 297/297 passed (final run after all
  three items landed). New: comment_delete_24h 5, correction6
  post_views 11 (3 runs), correction7 school_verification 7 (3 runs).
- Flutter analyze changed files: 0 errors. Zero em dashes changed
  shipped files.
- One stale assertion in club_invite_comment_tag_test.dart updated
  (Correction 3 send-lock shape), suite green after.

## Honest limits
- Offline/stub/fake proof only. Live PWA check and real-phone proof
  owed: delete fresh comment/reply, 24h lock, own post views line +
  recording, School verification pending/request/verify flow.
- Views line wraps under counts row on mobile (390px fit), PWA same
  row. Count refreshes on next fetch/delta, not instantly.
