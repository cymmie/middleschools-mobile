# Media corrections 8-12 (2026-12-29, not pushed, not deployed)

## 8. Disk cache once, voice 24kbps
- MsMediaCache now caches photos, Premium stickers, chat
  files, voice notes, legacy encrypted ciphertext and video
  in one bounded 64MB LRU directory. Every surface checks
  the disk before any download, downloads once, then serves
  from file at zero data on re-scroll, re-open and restart.
- Bytes are validated by kind (image, audio and video magic
  plus content type) so an error page never poisons the
  cache. Oversize downloads abort without draining.
- Chat files copy from the cache to a temp file for the
  external viewer. Encrypted legacy media caches ciphertext
  only; plaintext is never written to the disk cache.
- Voice notes record at 24kbps mono, 22050Hz AAC-LC, about
  3KB per second.

## 9. One-user posts endpoint
- Convention: GET /api/users/:id/posts answers
  {posts: [...]} in the /api/posts shape. Own profile,
  visiting profile and the Promote picker use it first.
- Graceful fallback: null on 404, error or unknown shape,
  then posts embedded in /api/users/:id, then the old
  home-feed filter. An empty list is a real answer.

## 10. Animated profile, banner and advert
- Data Saver OFF: animation preserved, decoded way down
  (avatar 192 wide, banner and advert 360 wide) through
  the image codec; looping video uses the 360p-class
  rendition saved to disk.
- Data Saver ON: still picture. Animated images show the
  still first frame at the shrink width from the cached
  file. A video loop shows its paused first frame when
  already cached, otherwise the plain fallback and
  nothing is downloaded for the animation.
- Premium stickers always animate, saver or not.

## 11. Video poster plus tap under Data Saver
- Data Saver ON: post, chat, story, fullscreen/viewer and
  advert video show poster (or a plain play surface for
  legacy no-poster clips) and load nothing until the tap.
  The tap saves the compressed 360p-class clip to the
  disk cache and plays from file; rewatch is zero data.
- Data Saver OFF: autoplay unmuted when properly visible,
  Range-streaming at once, from disk when a saved copy
  exists. Explicit fullscreen/viewer taps play at once
  and also save the compressed clip under Data Saver.

## 12. One photo URL everywhere
- Variant parameters (msw, msq, msf, w, v labels) are
  removed until the server really resizes. Avatar, feed,
  chat, story, banner, advert, poster and fullscreen all
  use the one canonical URL and one disk-cache entry.
- Decode caps stay at every surface, so memory stays Lite
  even though the stored file is the original. True byte
  shrink still needs server-side resized variants.

## Tests
- node tool/test-media-corrections.mjs: 47/47 PASS.
- Updated node gates: lite-remaining, animated-media,
  lite-audit, lite-call-advert PASS.
- Flutter tests: media 15/15, related suites 43/43, analyzer 0 errors.
- Zero em dashes in lib. Not pushed, not deployed, no
  secrets. Data Saver default ON was the sibling item and
  is intact; this task did not touch the default.

## Still needs real-phone proof after approval and release
- Animated avatar/banner/advert shrink and still swap,
  Premium sticker animation, saver poster tap saving and
  zero-data rewatch, saver-off unmuted autoplay, 24kbps
  voice note quality, and one-user posts once the backend
  endpoint lands.
