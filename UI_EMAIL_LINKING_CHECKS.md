# Email linking checks (2026-12-28)

Evidence: `ui-evidence/email-linking-sheet.jpg`

## Routing (Zenas decision)
- Brevo `No Reply <noreply@mail.middleschools.vodrond.space>`:
  forgot/reset password ONLY. 8 digit code for mobile, one-time
  link for PWA, 30 minute expiry, hashed token/code, rate limits
  (3/hour per email, 10/hour per IP), generic response that never
  reveals whether an account exists. Sessions killed on reset.
  Encryption keys/backups untouched.
- Sender `MiddleSchools <noreply@mail.middleschool2.vodrond.space>`:
  security (new sign-in connection, password changed, password
  reset), Premium expiry reminders, Weekly Giveaway win and
  PIN-arrived (PIN itself never in email), payment validation
  (Premium confirm/webhook, Promote internal/external after
  server-side Flutterwave verification, advert approved/rejected
  with private tracking link). Failed/cancelled payment sends
  nothing. External payer email now stored at checkout.
- No-reply: no mailbox, no replies expected. Zoho was only the
  receiving mailbox that unlocked Sender domain ownership.

## Secrets and limits
- `BREVO_API_KEY` and `SENDER_API_TOKEN` are Cloudflare secrets
  only. Never chat, repository, PWA or mobile APK. Browser must
  generate each key and paste it directly into Cloudflare Pages
  production secrets for project `middleschools`.
- D1 `email_events` idempotency refs: confirm + webhook cannot
  email twice. Counters cap Brevo 290/day and Sender 14,500/month,
  inside free limits (300/day, 15,000/month). Sender subscriber
  list is not used for transactional sends.
- Zero background requests. Email only on named events.

## Surfaces
- Worker build 122, service worker v122, zero em dashes.
- PWA login: Forgot password, send code, reset with code or
  emailed link (`?reset=` token moved to sessionStorage, URL
  cleaned), new + confirm password.
- Mobile v0.3.21+24: Forgot password dialog sends code, then
  code + new + confirm password resets in app. Feature-host
  component spec added to SPEC.md. Same permanent signing path.
- Ads on, keys untouched.

## Tests run
- `node --check worker.js app2.js app3.js sw.js` PASS
- `node tests/email-linking.test.js` 21/21 PASS
- `node tests/notification-push.test.js` PASS
- `node tests/call-audio.test.js` PASS
- Mobile `test/email_linking_test.dart` added for CI.

## Still needs approval / browser / phone proof
1. Zenas approval of evidence before deploy/release.
2. Browser: generate Brevo API key (messiogunyinka account) and
   Sender API token (Forever), paste each directly into Cloudflare
   Pages production secrets, never show values in chat/report.
3. Bulk deploy build 122 (changed files only), bulk push mobile
   single commit, CI release v0.3.21.
4. Live proof: forgot-password email arrives from Brevo sender,
   code resets on mobile and link resets on PWA, security email
   arrives from Sender sender, signed-in Home/School/Class/Chats/
   Friends + console/App-errors pass/fail, quota watch.

## Email confirmation added (2026-12-28, build 123 / v0.3.22)
Evidence: `ui-evidence/email-confirmation-sheet.jpg`
- Brevo now also sends new-account email confirmation from
  No Reply <noreply@mail.middleschools.vodrond.space>. Sender
  routing unchanged (security/Premium/giveaway/payment).
- Signup records source. Mobile signup link
  `/confirm-email?source=mobile&token=...` deep-links back into
  the mobile app (`middleschools://confirm-email`, Android
  intent filter + MainActivity channel, no new plugin) and
  validates in the distinct in-app Confirm your email section.
  PWA signup link `source=pwa` confirms on the distinct
  worker-served `/confirm-email` page in the web app.
- Distinct sections both sides: mobile ConfirmEmailScreen
  (after signup, after unconfirmed login, unverified banner,
  deep link) and PWA auth-modal Confirm mode + Settings card +
  `/confirm-email` page. Resend on every surface.
- Token: hashed at rest, one-time atomic claim, 48 hour expiry,
  button press never bare page load (mail scanners cannot burn
  it), resend 3/hour per email + 10/hour per connection,
  generic resend answer, old link invalidated on resend.
- Unverified handling: no lockout. New accounts keep working
  (Continue for now, banner). Existing accounts grandfathered:
  `email_confirm_required` defaults 0, treated as confirmed,
  never asked. Password reset via emailed code/link also
  confirms the email. Keys/ads untouched, zero em dashes.
- Tests: `node tests/email-linking.test.js` 27/27 PASS,
  `node tests/email-confirmation.test.js` 16/16 PASS
  (mock D1: mobile/PWA source, confirm, replay, resend,
  expiry, unverified login, grandfather), notification-push
  and call-audio PASS. Mobile email_linking_test updated;
  screenshot golden `confirm-email` added for CI evidence.
- Still needs approval / browser / phone proof: Zenas approval
  of evidence, Brevo/Sender keys into Cloudflare secrets by
  browser, bulk deploy build 123, bulk push + CI release
  v0.3.22, real signup emails both sources, deep link opens
  app on a real phone, PWA page confirms, signed-in sections
  + console/App-errors, quota watch.

## Direct-click rectification (2026-12-28, build 124 / v0.3.23)
Zenas did not approve build 123 presentation: confirmation must
be direct click only, never copy/paste token, and forgot/reset
sections must be presented. Rectified, evidence only, NOT
deployed/released, approval first.
- Mobile signup: tapping Brevo email link opens the app
  (middleschools://confirm-email) and validates automatically
  inside the app. Web fallback "Confirm here instead" removed;
  the bridge page only opens the app.
- PWA signup: tapping Brevo email link opens /confirm-email on
  the web and validates automatically on arrival. The second
  "Confirm my email" button press is removed.
- No copy/paste token anywhere; email and screens say so.
- Existing accounts grandfathered, never asked. No lockout.
- Evidence: ui-evidence/email-confirmation-direct-sheet.jpg and
  ui-evidence/forgot-reset-sheet.jpg (mobile Forgot password /
  Reset password dialog, PWA Forgot / Reset password section).
- Tests: email-confirmation 16/16 incl. direct-click checks,
  email-linking PASS build 124 markers, notification-push and
  call-audio PASS, zero em dashes.

## 6-digit code rectification (2026-12-28, build 125 / v0.3.24)
Zenas simplified confirmation: 6-digit Brevo code both sides,
input code and validate, no link. Evidence only, NOT deployed
or released, approval first.
- Brevo email contains only the 6-digit code (no URL/link).
  Code hashed at rest, 30 minute expiry, 5 wrong attempts kill
  it, resend 3/hour per email + 10/hour per connection, generic
  resend answer, resend invalidates the old code.
- Mobile Confirm your email section: email field, big 6-digit
  code input, Confirm email, Resend code, Continue for now.
  Deep link, Android intent filter and MainActivity channel
  removed.
- PWA Confirm mode: email + 6-digit code input, Confirm email,
  Resend code, Continue for now. Settings card opens the code
  section or resends. Old /confirm-email links redirect home;
  no token is read.
- Existing accounts grandfathered fully verified, never asked.
  New unconfirmed accounts keep working, no lockout.
- Forgot/reset unchanged and presented in evidence: Brevo
  8-digit reset code + one-time link, 30 minutes, mobile dialog
  and PWA section.
- Evidence: ui-evidence/email-confirmation-code-sheet.jpg
  (mobile code section, PWA code section, forgot/reset both).
- Tests: email-confirmation 17/17 (mobile/PWA code, wrong
  attempt, resend invalidation, 5-try lock, expiry, unverified
  login, grandfather), email-linking 27/27 build 125,
  notification-push 15/15, call-audio 8/8, node --check
  worker/app2/app3/sw PASS, zero em dashes. Dart analyze/golden
  run in CI (no Flutter locally).
- Still needs: Zenas approval, browser Brevo/Sender keys into
  Cloudflare secrets only, bulk deploy build 125 changed files
  (worker.js, app2.js, app3.js, sw.js, index.min.html), bulk
  push mobile single commit + CI release v0.3.24 same signing,
  real signup code emails + validate both surfaces, forgot/
  reset live, signed-in sections + console/App-errors, quota.
