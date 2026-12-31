# Promote display fix - build159 + mobile v0.3.49 checks

Date: 2026-12-31 (Africa/Lagos). Status: HELD for Zenas approval.
Not deployed, not released, not phone-proven.

Report: Zenas promoted an account/post and it did not display
on PWA or mobile ("it doesn't show that it's actually
promoting... Both on PWA and mobile app", 2026-12-31 19:59-20:00
Lagos).

## Exact causes found (source-traced)

1. House promotions permanently held the first slots.
   `/api/promoted` ordered official Mercy/Premium first, so a
   promotion just made was slot 3: after post 12 on PWA Home,
   after post 10 on mobile, or absent in a short feed.
2. Organic suppression hid student sponsored cards. PWA
   `eligiblePromoted` and mobile `msEligiblePromoted` dropped a
   non-official internal promotion when its original post (or
   copy content) was already in the feed. A promoted own post
   is normally in the feed, so the card never displayed.
   Official house promotions were exempt since build153;
   student promotions were not.
3. Promote profile excluded student-owned promotions.
   Backend `promoteProfilePromotions` returned only
   Promote-carried/official rows; PWA fallback filtered
   `official_promotion===true`.
4. Stale lists across surfaces. PWA `loadPromoted` cached 5
   minutes; mobile fetched promoted once per feed state and
   silent sync never refetched, eligible list frozen for the
   scroll session.

## Fix

- Backend `/api/promoted` order: viewer's own newest promotion
  first, then newest other student/external, then house
  Mercy/Premium, then rest newest first. `starts_at` and
  `is_mine` added; owner identity still hidden. Canonical
  Mercy/Premium rows win dedupe over duplicate/copy rows.
- Organic suppression removed on PWA (`index.html`, `app3.js`)
  and mobile. Sponsored card displays once per promotion even
  with the organic original in the feed. Promote copy post
  still never shows. Dedupe by promo/post/content retained.
- Promote profile lists all active promotions, student and
  external included, newest first. `official_promotion` is
  truthful (false for student-owned). Expired/pending still
  excluded. Premium Get Verified unchanged.
- Realtime `promotions` sync domain with DB insert/update/
  delete triggers. PWA reloads promoted list on signal;
  mobile refetches on signal and on returning to a stale tab,
  applies at top, holds pending while scrolled down so the
  feed never bounces. No polling added.
- Premium seed update made conditional so the promotions
  trigger does not fire on every cold isolate.
- Versions: PWA/backend build159, mobile v0.3.49+52.

## Tests (offline, 2026-12-31)

- Web: all 40 test files pass, including new
  `tests/promote-display-build159.test.js` 13/13,
  `home-official-promote` 9/9 (own first, is_mine, starts_at),
  `promote-duplicate` 30/30, `promote-profile-posts` 29/29.
- Mobile Promote set: 39/39 pass (promote_display,
  promote_duplicate, home_official_promote,
  promote_profile_posts, home_post_loop).
- Mobile full CI list: 404 pass; 27 screenshot golden tests
  fail locally only because golden files do not exist in the
  tree (CI runs them with --update-goldens). No other failure.
- `flutter analyze` on changed files: 6 pre-existing style
  infos, no errors.
- JS syntax: worker.js, app2.js, app3.js pass `node --check`.
- Zero em dash in worker.js, index.html, app2.js, app3.js,
  sw.js, index.min.html.

## Build artifact

- `~/workspace/middleschools/middleschools-build159.zip`
  115 files, 6,483,704 bytes,
  SHA-256 069c72c27dc898c23300b25c539c06cedf821ff7ad2aa43bbae9393348e365c6.
  Build159 markers verified inside; zero em dash.

## Evidence

- `ui-evidence/promote-display-build159-v0349-evidence.png`
  labelled before/after diagram. It is a diagram, not phone
  screenshots.

## Honest limits

- Offline/source proof only. Not rectified until Zenas
  approves, build159 is browser-deployed, v0.3.49 is
  released, signed-in PWA check passes, and Zenas phone proof
  passes: promote a post, see sponsored card first slot on
  PWA and mobile, Promote profile newest first, appearance
  without manual refresh on the other surface.
- Official Mercy/Premium sponsored cards move to later slots
  when an own/newer promotion exists; pinned originals remain
  and official cards still appear later and on Promote profile.
- Sponsored card plus organic original both showing is the
  intended promotion display; the Promote copy post remains
  suppressed.
- With many active promotions, only the first slot is
  guaranteed own/newest; older promotions follow by recency.
