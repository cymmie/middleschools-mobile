# Home post loop checks (mobile v0.3.39+42, 2026-12-30)

Prepared only. Not pushed, released or phone-proven. PWA, backend,
calls and Advertisement serving were not changed.

## Exact video

The 16.6 second screen recording starts on the tall Mercy
Ogunyinka creator poster in Home, with Advertisement and Kemi
below it. Scrolling down reaches the same Mercy poster again in
the Promote card. Repeated attempts to scroll back up bounce
around the boundary between the organic Mercy post and the
Promote duplicate instead of returning cleanly to the top.

## Root causes

1. Internal Promote eligibility did not exclude a promoted post
   already present in the organic feed, so the same post rendered
   twice near the top.
2. One promotion rotating into several feed slots reused the
   same PromotedCard sibling key in one ListView.
3. A pending silent feed order was applied when scroll offset
   reached 60, while the student was still scrolling up. Silent
   updates could also apply at offsets 61 to 120. Reordering or
   prepending tall cards there can bounce the viewport.
4. Promote media had a zero-height loading placeholder and post
   media reserved only 220px before a tall portrait poster
   loaded, so card height could jump mid-scroll.

## Fix

- `msEligiblePromoted` suppresses an internal promotion whose
  `post_id` is already in the organic feed, collapses duplicate
  promotion rows, and lets the next eligible promotion fill the
  slot. External promotions remain eligible. If the only
  promotion is the duplicate, that Promote card is omitted and
  the Advertisement Sponsored card remains.
- The eligible Promote sequence is frozen for the scroll session
  and recomputed only on first load, an empty-feed retry, or
  explicit pull-refresh at the top. Silent sync cannot insert or
  remove a tall Promote card under the student's finger.
- Promote and Advertisement slot keys include the slot position,
  so a rotating promotion never shares a sibling key.
- Silent feed order is held anywhere below the exact top and
  while scrolling. Pending order applies only after scroll end
  at offset 0. Explicit load no longer animates scroll to top;
  only pull-refresh does.
- Post and Promote portrait media reserve a 4/5 placeholder
  while loading or on error, matching the Mercy poster shape and
  preventing a loading-to-loaded height jump.
- Version prepared as v0.3.39+42 everywhere, workflow release
  v0.3.39, same permanent CI signing route, installs over
  v0.3.38. The `--no-tree-shake-icons` flag remains.

## Evidence

- `ui-evidence/home-post-loop-v0339-evidence.png`: labelled
  sheet using frames from the exact video, with root causes and
  fix summary. It is not a phone screenshot of the fixed build.
- `test/home_post_loop_test.dart`: duplicate Mercy promotion
  suppression, next eligible promotion, duplicate promotion row
  collapse, silent-order deferral at offsets 20/60/800, settled
  exact-top application, unique slot keys, frozen Promote
  sequence, portrait placeholders and version wiring.

## Test evidence

- Analyze changed Dart files: exit 0, 0 errors, 20 pre-existing
  info issues.
- Targeted Home loop + feed order + corrections16 tests:
  57 passed, three consecutive runs.
- Full CI Flutter test list including the new Home loop test:
  226 passed, three consecutive runs.
- Zero em dashes in changed shipped/check files.

## Owed

Approval, bulk push/release, then one clean real-phone Home
test: scroll down past Mercy/Promote/Advertisement, scroll back
to stories/top without bounce, pull-refresh rotates once, and
confirm Advertisement still shows. Offline tests are not phone
proof.
