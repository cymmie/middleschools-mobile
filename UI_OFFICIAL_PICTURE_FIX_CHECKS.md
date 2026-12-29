# Official profile / cover / post pictures fix
Mobile v0.3.35+38 (prepared, not pushed) + PWA build140
(prepared, not deployed). No em dash.

## Root cause (live checked 2026-12-29, authenticated HEAD)
Server media is present and shrunk variants exist:
- Official avatar PNG original 36,865 bytes; ?v=avatar
  2,258 bytes WebP.
- Official cover WebP original 363,770 bytes (2736x912,
  static); ?v=feed 25,544 bytes, ?v=still thumb 7,780.
- Official post WebP original 349,000 bytes; ?v=feed
  35,808 bytes. Post JPG original 398,996; feed 46,116.
Phone failed because:
1. Mobile canonical photo URL stripped every variant, so
   it downloaded the huge originals on slow data
   (screenshot shows 73.8KB/s) and timed out / starved.
2. One failed download was permanent: MsCachedImage kept
   the failed future, so initials, broken-image icon and
   "This picture could not load" stayed until restart.
3. v0.3.34 cache validation rejected image downloads
   (per-kind validation already fixed in v0.3.35).
4. ?v=anim on a static WebP cover fell back to the huge
   original server-side.

## Fix
- msPhotoVariantUrl: avatar 96 / thumb 320 / feed 720 /
  full 1280 server-shrunk variant per surface; Data Saver
  steps one bucket smaller.
- Animated profile/cover/advert/post (correction 10):
  Data Saver OFF downloads the compressed shrunk animated
  companion ?v=anim (768KB cap) and decodes shrunk;
  Data Saver ON downloads ?v=still only. Post pictures
  now pass shrinkAnimated + stillWhenDataSaver.
- Worker build140: ?v=anim with no animated companion on
  a static picture serves feed, then thumb variant, never
  the huge original. GIF keeps animated original fallback.
  Variant label now matches the served bucket.
- MsCachedImage retries a failed picture up to 4 attempts
  (2s, 5s, 10s backoff); Data Saver toggle and URL change
  reset attempts. Variant cache entries never collide
  (avatar/thumb/feed/full/still/anim separate).
- Ordinary animated pictures, Premium stickers, explicit
  viewer, external/signed/site assets and video posters
  keep their existing behaviour.

## Tests
- test/official_picture_fix_test.dart: 9/9, three runs.
- Full Flutter suite excluding screenshot goldens:
  211/211 passed.
- flutter analyze on changed files: 0 errors, 0 warnings
  (pre-existing info lints only).
- Backend: all 17 test files PASS; lite-media-variants
  40/40 three runs, including new anim-static-feed check.
- Build140 zip: 115 files, 6,408,065 bytes, SHA-256
  4f2c0aba90849d0cd81929285b9ee73abbb13862b2919fa34b04f3165197055f,
  integrity PASS, zero em dashes in shipped files.

## Owed
Browser deploy build140 + release v0.3.35 approval, then
real-phone proof: official avatar, cover viewer and post
pictures load on slow data; animated profile/cover plays
shrunk with Data Saver OFF and still with ON.
