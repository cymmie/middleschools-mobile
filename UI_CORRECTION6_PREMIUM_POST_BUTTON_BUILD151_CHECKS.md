# Correction 6, MiddleSchools Premium post Get Verified button, build151 checks

Held locally. Nothing pushed, deployed or released. This joins the held
Corrections 1-5 batch: PWA build151 + mobile v0.3.41+44.

## What Zenas asked
The mobile app is missing the button that is on MiddleSchools Premium
posts in the PWA. A basic account sees it visible and active; an
already verified user does not have it active. It is the default
button on every MiddleSchools Premium official post.

## PWA exact behaviour checked in code
- `postHTML` counts row: when the author is MiddleSchools Premium,
  `verifiedBtnHTML()` replaces the comments count, between likes
  and shares.
- `verifiedBtnHTML`: Premium/admin/official viewer gets a disabled
  gold "Verified" button; a basic viewer gets active gold
  "Get Verified" calling `getVerified()`.
- Gold button: linear gradient #f6c453, #d4a017, #f9e08a, pill
  radius, shield icon, dark gold text #4a3200.
- Official posts have no Comment action in the PWA action bar.

## Mobile fix (v0.3.41+44, same held version)
- `PostCard` (`lib/features/post/post_card.dart`): every post whose
  author is MiddleSchools Premium now shows the gold pill in the
  counts/action row in place of the comment count/action, in the
  Home row and the School/Class labelled row, so it appears in
  feeds, profile timeline, search, saved and the exact-post header.
- Basic student: "Get Verified", active, tap opens the Premium
  screen (the mobile Get Verified checkout, same destination as
  the Premium profile button).
- Premium, admin and official viewer (`ApiClient.isPremium`, the
  same truth as Settings/Premium surfaces): "Verified", disabled,
  tap goes nowhere. Expired Premium is basic again and gets the
  active button.
- Ordinary posts are unchanged and keep their comment count.
- The Home bookmark icon is not shown on a Premium post (PWA bar
  is Like / Share only; Save stays in the three-dot menu), which
  also keeps the row inside a 390px card with no overflow.
- Premium screen price row now scales down on a narrow phone
  instead of overflowing, found by the 390px tap-through test.

## Tests
- New `test/premium_post_verified_button_test.dart` 7/7: author
  detection, label rule, basic active button in Home/School/Class
  with ordinary post keeping its comment count, basic tap opens
  Premium screen, paid Premium disabled, admin disabled, expired
  Premium active again, all at 390x844 with no overflow. Added to
  the CI test list in `.github/workflows/build.yml`.
- Backend/PWA: 31/31 test files pass, three consecutive runs
  (marker assertions updated to build151). Node syntax clean on
  worker/app/app2/app3/sw.
- Mobile full CI list: 342/342 passed, three consecutive runs.
- Analyze changed Dart files: 0 errors, 1 pre-existing
  unused-element warning in menu_screens, info lints otherwise.
  Zero em dash in changed files and shipped zip text files.
- Build151 zip: 115 files, 6,470,176 bytes, SHA-256
  bc2808e03ecd5da30475eb54e7bf3ae518d939884a0046b5d8c5bfbbac054077.
  Build151 markers verified inside, build150 markers absent.

## Owed
Approval, then browser deploy build151 + bulk release v0.3.41 same
signing together with Corrections 1-5, then live proof: basic
account sees active Get Verified on both Premium posts and taps
through to Premium; Zenas/Premium account sees disabled Verified;
ordinary posts unchanged. Offline pass is not live or phone proof.
