# Promote profile Posts - active promotions, no "No posts yet"

Held batch: mobile v0.3.43+46.
Nothing pushed, released or deployed in this task. No live API.

## Root cause

- The official Promote account carries other accounts'
  promotions; it does not author the promoted posts. Its
  `/api/users/:id/posts` answer is an empty list, which the
  profile treated as a real "no posts" answer, so Posts
  said "No posts yet" even while the Mercy creator
  promotion and the MiddleSchools Premium promotion were
  active in Home (build153 / v0.3.42).
- Posts embedded in `/api/users/:id` were also overwritten
  by that empty answer.

## Fix (mobile side, either backend contract)

- Promote profile Posts now shows the active promotions
  Promote carries, as the same PromotedCard used in feeds:
  Mercy creator first, MiddleSchools Premium second, then
  student/external promotions, each once.
- Source 1: promoted entries from `/api/users/:id/posts`
  (also posts/promoted/promotions embedded in
  `/api/users/:id`). Both shapes accepted: promo-shaped
  like `/api/promoted` (promo_id, post_id, kind, name,
  text, image/creative, likes, comments, shares,
  myReaction, official_promotion, premium_promotion,
  promote_account_id) and post-shaped (id, text, image,
  author, counts) flagged promoted/is_promoted or carrying
  promotion{...}. Another author's post under Promote's
  posts counts as a carried promotion.
- Source 2, merged fallback: GET `/api/promoted`, the
  active list the feeds already use, so Mercy and Premium
  show even while user-posts answers empty. Entries
  carried by a different promote_account_id are excluded,
  except official house promotions (an older backend
  carried the Premium seed on the Premium account).
- No duplicates: the same promotion from both sources, a
  Promote copy post and the pinned original collapse to
  one card by promo_id, post_id or content; gaps (name,
  counts, flags) fill from the duplicate, shown counts
  never regress. Ordinary Promote posts still show after
  the cards. Display only, no post data deleted.
- Correct cards/counts: real likes/comments/shares on the
  original; Premium card carries gold Get Verified for
  basic students, disabled Verified for Premium viewers,
  in the counts row instead of comments, Like/Share only.
  Expired/ended/paused/not-yet-started promotions and
  other-carrier entries never show. Card header tap on
  the Promote profile itself no longer pushes a second
  copy of the profile.
- Other profiles unchanged. Home-feed filter remains only
  as a last resort when both Promote sources answer
  nothing and the user-posts endpoint did not answer.
- Version v0.3.43+46 everywhere (pubspec, app, settings,
  workflow release/evidence names, version assertions),
  `--no-tree-shake-icons` kept, new test added to the CI
  list. Zero em dash in changed shipped files.

## Tests

- New `test/promote_profile_posts_test.dart` 9/9: merge
  helpers (empty user posts + /api/promoted order/dedupe/
  expired/other-carrier, post-shaped normalization with
  counts and duplicate merge, copy/original drop with own
  post kept, external + expiry) and widget renders of the
  real Promote profile (fallback cards Mercy/Premium/
  student with counts and Get Verified, user-posts entries
  winning without repeats, Premium viewer Verified,
  header tap no self-push) plus version/workflow gates.
- Full CI list: 44 files, 357 tests pass.
- Analyze changed Dart files: 0 errors, 0 warnings
  (info-level curly-brace lints only, same style as the
  surrounding pre-existing code).

## Evidence

- `ui-evidence/promote-profile-posts-v0343-evidence.png`:
  offline render of the real Promote profile with a fake
  API (user posts empty, /api/promoted carrying Mercy,
  Premium and a student promotion), labelled checks.
  Offline pass is not live or phone proof.

## Owed after approval

- Bulk push/release v0.3.43 with the same permanent
  signing, together with any backend batch that returns
  promoted entries from `/api/users/:id/posts` (mobile
  already accepts that shape; no backend change is
  required for the /api/promoted fallback to work).
- Live check: open Promote profile, Mercy and Premium
  cards visible once under Posts with correct counts,
  Get Verified for a basic student and Verified for
  Zenas/Premium, no "No posts yet", console pass/fail.
- Real-phone proof on v0.3.43 for the same profile.
