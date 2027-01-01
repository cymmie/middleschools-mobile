# Premium payment mobile validation - build166 + v0.3.56

Held for Zenas approval. Nothing deployed, pushed or released.

## Incident (live evidence)
- Zenas paid Premium for a new account from mobile, Flutterwave
  receipt NGN 1,020 (NGN 1,000 + NGN 20 fee), bank transfer.
- Live D1 `badge_payments`: newest row for Zent Zad created
  2027-01-01 02:34 Lagos, status `pending`, `verified_until` 0.
  An earlier pending row 02:29 Lagos same account.
- So payment succeeded at Flutterwave but Premium never activated.

## Root cause
1. Mobile `PremiumScreen.buy()` opened Flutterwave externally;
   backend redirect_url lands on the web app (`?verified=return`).
2. Mobile `check()` only called `refreshMe()` - it never called
   `POST /api/verified/confirm`, so returning to mobile (or
   cancelling the web return page) never validated the payment.
3. Checkout response returned only `{link}`, no `tx_ref` for the
   phone to keep and confirm with.
4. Webhook alone did not activate this payment (row still pending),
   so there was no working recovery path on mobile.

## Fix
Backend build166 (`worker.js`):
- `/api/verified/checkout` returns `{link, tx_ref}`.
- `/api/verified/confirm` with no tx_ref recovers the signed-in
  student's own newest pending payments (max 5), re-verifies each
  exact tx_ref with Flutterwave (successful, NGN, >= 1000, exact
  reference via `verifyFlutterwave`), activates the paid one.
- Cancelled web return no longer blocks a payment Flutterwave
  says succeeded; unpaid cancelled still reports cancelled.
- `activateBadgePayment()` atomic claim pending->paid: only the
  winner extends `verified_until` by 30 days, sends notification
  and payment email. Webhook + confirm + web return racing cannot
  stack 60 days for one payment.
- Other student's / unknown tx_ref still 404, no activation.

Mobile v0.3.56+59 (`menu_screens.dart` PremiumScreen):
- Saves tx_ref per account in SharedPreferences at checkout.
- Check payment posts `/api/verified/confirm` with saved tx_ref
  (or empty for backend recovery), then refreshes profile;
  Subscribed shows at once. Saved tx clears once Premium active.
- Reopening Premium screen auto-confirms once if a saved tx_ref
  exists and Premium is not active. No polling.

## Tests
- Backend `tests/premium-payment-mobile-build166.test.js` 9/9:
  checkout tx_ref, no-tx recovery paid, replay no double stack,
  cancelled-but-paid activates, unpaid stays pending, webhook
  activates, webhook+confirm no double stack, unknown tx 404,
  build166 markers.
- Full backend suite 46/46 test files pass.
- Mobile `test/premium_payment_mobile_v0356_test.dart` 5/5
  (added to CI list); flutter analyze menu_screens 0 errors
  (1 pre-existing unused-element warning, info lints).
- Zero em dashes in shipped build166 zip (115 files).

## After approval / deploy
1. Browser deploy build166, bulk push/release v0.3.56 same signing.
2. On the paid Zent Zad account tap Check payment (old app also
   works for recovery once build166 is live, because confirm with
   no tx_ref recovers newest pending - but old app check() does
   not call confirm, so use new app or web return). Premium must
   activate without paying again; verify badge, Subscribed,
   valid-till about 30 days, payment email once.
3. Phone proof still decides rectified.
