# Home loop worse anywhere - diagnosis and held fix v0.3.40+43

## Exact evidence (code, v0.3.39)
- Home, School and Class all render through FeedScreen + PostCard, so one
  media-height fault hits all three scopes.
- v0.3.39 reserved a fixed tall 4/5 placeholder for every loading post
  photo and Promote creative (post_card.dart, feed_screen.dart).
- ListView disposes offscreen cards (default cacheExtent). Scrolling back
  recreates the card; MsCachedImage starts with no file, shows the tall
  4/5 placeholder, then the disk-cached picture arrives and the card
  collapses to the picture's real aspect (landscape/square much shorter).
- That height collapse above/at the viewport shifts scroll position and
  traps scrolling - at any photo post, not only the Mercy poster. This is
  why Zenas reported it worse and anywhere after v0.3.39.
- PostVideo had the same shape: 16/9 poster frame expanding to a portrait
  video's own aspect on scroll-back.

## Fix (held, not pushed/released)
- MsCachedImage reserveAspect: placeholder/error frame uses the picture's
  own remembered intrinsic aspect (learned on first decode, session
  registry keyed by canonical URL); 4/5 only before first ever decode.
- PostCard photo and PromotedCard creative use reserveAspect; Promote
  bundled artwork fallback kept inside the reserved frame.
- PostVideo poster/loading/failed frame uses remembered video aspect.
- Media stays uncropped at its own aspect; no design change; ads ON;
  calls untouched. Version v0.3.40+43 everywhere, same signing route.

## Honest limit
- First-ever view of a picture still reserves 4/5 until it decodes once;
  every scroll-back after that reserves the exact height. Server payload
  carries no media dimensions, so first-view exactness would need a
  backend dimensions field. Offline tests are not phone proof.

## Tests
- test/home_post_loop_test.dart: 9/9 including no-fixed-placeholder and
  aspect registry tests.
- Analyze changed files: 0 errors (22 pre-existing info issues).
- Full CI Flutter list: 255 passed, three consecutive runs.
