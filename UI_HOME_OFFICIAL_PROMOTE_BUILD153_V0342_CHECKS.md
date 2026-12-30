# Home official Promote + Premium Get Verified + admin email

Held batch: PWA/backend build153 + mobile v0.3.42+45.
Nothing deployed, pushed, or released in this task.

## Root cause

- The Mercy creator promotion and the MiddleSchools Premium
  promotion were suppressed in Home because their pinned
  original posts were already on the page. That suppression
  was correct for student promotions and duplicate copies,
  but it made the official Promote promotions invisible.
- The Premium seed promotion was owned by the Premium
  account instead of being carried by the official Promote
  account, and the promoted card had no Get Verified button.
- Sender security mail for the official account was sent to
  admin@middleschools.pages.dev, which has no mailbox, so it
  soft-bounced. Zenas directed delivery to
  ayiijumo@gmail.com.

## Fix

- Backend `/api/promoted` returns `official_promotion` and
  `premium_promotion`, official promotions first, owner
  identity hidden from students. The Premium seed is
  re-carried by the Promote account on ensure.
- PWA and mobile exempt official house promotions from
  original-on-page suppression. Each appears once in its
  separated Promote slot. Student promotions whose original
  is on the page stay suppressed. Promote copy posts stay
  dropped; no post data is deleted.
- Premium promoted card, PWA and mobile: gold Get Verified
  active for basic students, disabled Verified for
  Premium/admin/official viewers, in the counts row instead
  of the comments count. Like and Share only, no Comment
  action, exactly like the Premium post.
- PWA promoted card DOM ids are unique per promotion;
  reaction, share and comment counts sync across the pinned
  original and the Promote card by data attributes. Liking
  never replaces the Get Verified button with comments.
- Admin mail routing: account identity stays
  admin@middleschools.pages.dev for login and admin checks.
  Outbound Brevo and Sender mail addressed to it is
  delivered to ayiijumo@gmail.com. VAPID contact updated to
  the same real inbox.
- Markers build153 / middleschools-v153 / 20261230153.
  Mobile v0.3.42+45 everywhere, `--no-tree-shake-icons` kept,
  new mobile test added to the CI list.

## Tests

- Web/backend: 34/34 test files pass, 3 consecutive runs.
  New `tests/home-official-promote.test.js` 8/8 executed
  against the real worker. Promote duplicate 30/30, Promote
  sponsored card 59/59, security login and email
  deliverability pass with admin recipient checks.
- Mobile: full CI list 43 files, 348 tests pass. New
  `test/home_official_promote_test.dart` covers official
  eligibility, student suppression, basic Get Verified and
  Premium disabled Verified at 390x844.
- Analyze changed Dart files: 0 errors (pre-existing info
  lints and 2 pre-existing unused-import warnings in app.dart).
- JS syntax clean on worker/app/app2/app3/sw. Zero em dash
  in changed shipped files.

## Prepared

- `middleschools-build153.zip`: 115 files, 6,475,650 bytes,
  SHA-256
  `3f163d6ac5a3f05ebb8988a0bf7a905493dfd965dc62d91c7257821fa7ef3105`,
  build153 markers verified inside, build152 markers absent.
- Evidence:
  `ui-evidence/home-official-promote-build153-v0342-evidence.png`

## Owed after approval

- Browser deploy build153 and bulk release v0.3.42 with the
  same permanent signing, together.
- Live PWA check: Home Mercy Promote card visible once,
  Premium promotion visible with Get Verified (basic) /
  Verified disabled (Zenas), Like count syncs original and
  card, School/Class/Clubs no split or adjacent sponsored
  cards, console pass/fail per section.
- Real-phone proof on v0.3.42 for the same Home cards.
- Sender/Brevo proof: official-account security/reset mail
  arrives at ayiijumo@gmail.com and no new soft bounce to
  admin@middleschools.pages.dev appears.
- Offline pass is not live or phone proof.
