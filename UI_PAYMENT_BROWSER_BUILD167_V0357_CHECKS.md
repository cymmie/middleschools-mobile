# In-app payment browser - build167 + v0.3.57 checks

- Premium Get Verified and Promote now open Flutterwave inside
  the app (webview_flutter, system WebView, no Expo).
- Redirect to middleschools.pages.dev/?verified=return or
  ?promote=return is intercepted; window closes by itself.
- Success: auto-confirm with backend; backend re-verifies exact
  tx_ref with Flutterwave before Premium/Promotion activates.
- Cancel/close/back: returns unverified, no charge message.
- Recovery: tx_ref saved per account (Premium build166, Promote
  now too); Check payment / reopen Promote confirms already-paid.
- Backend build167: promote checkout returns tx_ref.
- Bank app/USSD deep links hand to phone, window stays open.
- Tests: backend 47/47 files incl payment-browser-build167 5/5;
  mobile payment_browser_v0357 5/5 + full CI list; analyze 0 errors.
- Held for Zenas approval. Phone proof decides rectified.
