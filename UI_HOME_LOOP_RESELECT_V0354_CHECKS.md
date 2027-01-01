# Home loop + Home second tap v0.3.54+58 checks

Held for Zenas approval. Not pushed, not released. Phone proof owed.

## Root cause
Offscreen feed cards are disposed and recreated on scroll-back at
loading height: unknown picture aspect defaults to a 4/5 frame,
unknown video aspect to 16/9, Promote/Advertisement media likewise.
When media loads the card grows or collapses to real height, shifting
every offset below it, so scrolling back up traps around the same
posts. The earlier remembered-aspect fix was session-only, never
learned when a card was scrolled past before its picture arrived, and
did not cover video/Promote/Advertisement cards.

## Fix
- MsStableFeedItem: tallest measured height per feed item (post,
  Promote, Advertisement) per card width, reserved as minimum height
  on recreation, persisted on device bounded 300, zero network.
- Picture aspect learned even when download finishes after disposal,
  persisted on device bounded 300.
- Feed cacheExtent 1600 keeps neighbouring cards alive.
- Home second tap: shellTabReselect signal (same-value shellTab never
  notifies), scroll animate to top plus pull-refresh load (Home latest
  front/reshuffle, School/Class latest first). First tap from another
  section only switches. Pushed-section bottom nav same behaviour.
- No backend/PWA change, calls untouched, ads ON untouched.

## Tests
- New test/home_loop_reselect_test.dart 5 behavioural/wiring tests:
  recreated item holds 600px, scroll down past tall items then back up
  reaches post 0, reselect signal, wiring, version.
- Full CI test list: 480/480 pass.
- flutter analyze: 0 errors, 5 pre-existing warnings.
- Zero em dashes in changed files (checked).

## Owed
Zenas approval, bulk push/release same signing, real-phone proof:
scroll down Home past tall New Year cards then back up repeatedly to
post 1, second Home tap from middle/bottom returns top + refreshes,
School/Class same, restart app and scroll-back again.
