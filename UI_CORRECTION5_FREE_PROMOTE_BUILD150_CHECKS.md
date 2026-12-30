# Correction 5, free Promote for Zenas's own account, build150 checks

Held locally. Nothing pushed, deployed or released. This joins the held
Corrections 1-4 batch: PWA build150 + mobile v0.3.41+44.

## What Zenas asked
His own account (Zenas Ayansipe) should be able to promote for free.

## Backend (worker.js)
- `isZenasOwnAccount`: authenticated name Zenas Ayansipe at his
  admin-affiliation school, the same identity the app-admin check
  already uses. No other account gets the free path, including the
  official MiddleSchools account and Mercy.
- `/api/me` (and login) payload carries `freePromote` true only for
  that account. Clients only read the flag; the backend decides.
- `POST /api/promote/checkout` for Zenas: no Flutterwave call, no
  payment email. Promotion recorded amount 0, status active,
  starts now, ends after the chosen 7/10/12/15/30 days, chosen
  purpose and link kept, tracking link returned. Response
  `{ok, free, status:"active", amount:0, days, message, track_url}`.
- Guards unchanged: own post only, real duration only.
- Everybody else unchanged: internal students pay the normal price
  through Flutterwave (pending until verified payment), external
  advertisers pay double and wait for approval.

## PWA (index.html + app3.js)
- Advertise screen behind `me.freePromote`: "Your account promotes
  free", Duration instead of Price / days, every duration shows
  Free, button "Promote free".
- Submit locks while sending, free/active response toasts
  "Promotion is live free for your account." and reloads promoted
  cards with no redirect. Paid accounts keep prices and
  "Pay with bank transfer".

## Mobile (v0.3.41+44, same held version)
- `ApiClient.freePromote` reads the backend flag, defaults false.
- Promote screen behind the flag: "Free for your account", every
  duration Free with no naira prices, no Save more chip,
  "Promote free" button, "No payment needed for your account."
- Free/active response shows the live message and launches no
  payment link. Student accounts keep prices, "Promote now" and
  the Flutterwave link flow.
- Footer text made flexible so the longer free wording fits a
  390px phone without overflow.

## Tests
- Backend/PWA: 31/31 test files pass, three consecutive runs.
  New tests/promote-free-zenas.test.js 26/26 executed against the
  real worker: flag only for Zenas, free active amount 0 with zero
  Flutterwave calls for every purpose, own-post and duration
  guards, student/impostor/official/Mercy still pay 9000 for
  30 days, external still pays double.
- Mobile: new test/promote_free_zenas_test.dart 3/3 (free screen
  and live submit with no launch, student prices and payment
  launch, flag default false), added to the CI test list.
  Full CI list: 335/335 passed, three consecutive runs.
- Syntax clean on worker/app/app2/app3/sw. Analyze changed Dart
  files: 0 errors, 1 pre-existing unused-element warning, info
  lints only otherwise. Zero em dash in changed shipped files.
- Build150 zip: 115 files, 6,470,174 bytes, SHA-256
  a0824183705435f1c815ef3f11c07a1fcfc103677419733b99273da50ad4cc7a.
  Build150 markers verified inside, build149 markers absent.

## Owed
Approval, then browser deploy build150 + bulk release v0.3.41 same
signing together with Corrections 1-4, then live proof: Zenas
promotes his own post free on PWA and phone and it appears as the
Promote sponsored card; a student account still sees prices and
payment. Offline pass is not live or phone proof.
