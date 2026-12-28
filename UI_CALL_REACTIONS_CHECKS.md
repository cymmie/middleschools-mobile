# Call loader + comment reactions checks (2026-12-28)

Prepared, tested offline, not deployed/released. PWA build 132 (carries
undeployed builds 129-131), mobile v0.3.26+29 (carries undeployed v0.3.25).

## PWA RealtimeKit
- Root cause from Zenas screenshots: dynamic import of
  `@cloudflare/realtimekit-ui@2.2.0/loader/index.es2017.js` failed, and
  Promise.all killed the call even though the custom WhatsApp overlay
  never uses RealtimeKit UI elements.
- Removed UI/Stencil loader entirely. Core client loads from jsDelivr
  with 8s timeout, then exact self-hosted
  `/realtimekit-browser.js` (official `@cloudflare/realtimekit@2.2.0`
  `dist/browser.js`, 684,563 bytes, SHA-256
  e5285921a8539ac6cc944be9a034487552b27421cebf0f2bd062c98d48e9785a).
- Apache licence shipped as `/realtimekit-LICENSE.txt`; both added to
  `deploy_bulk.py` manifest. Vendor bundle loads only when a call
  starts and CDN fails, so Lite first-load data is unchanged; service
  worker runtime-caches it after first fallback use.

## Comment reactions
- PWA: six reactions already existed; long-press/contextmenu now
  reliably opens picker (touchcancel handled), tap remains Love.
- Mobile: long-press comment Like opens Like/Love/Haha/Wow/Sad/Angry
  picker with drawn premium faces (no emoji icons), tap remains Love,
  optimistic update + server reconcile + rollback, chosen label/face
  shown beside Reply. Same `/api/comments/:id/react` endpoint.

## Tests
- All 9 node suites: 154/154 PASS, including new
  `tests/realtimekit-comment-reactions.test.js` 9/9 with executed
  loader simulation (CDN error -> self-hosted client, cached promise).
- Syntax PASS worker/app/app2/app3/sw/realtimekit-browser, deploy_bulk
  py_compile, zero em dashes in built files.
- New Dart `test/comment_reactions_test.dart` (six reactions, long-press
  picker returns Wow). No local Flutter SDK, so Dart compile/test is
  CI proof still owed before release.
- Evidence: ui-evidence/realtimekit-comment-reactions-sheet.jpg

## Next after approval
One bulk deploy build132 changed files incl. realtimekit assets, bulk
push mobile v0.3.26 CI/release, then live voice+video call proof and
comment long-press proof PWA + phone. Sender review outcome separate.
