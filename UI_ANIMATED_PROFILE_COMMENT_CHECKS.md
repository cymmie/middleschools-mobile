# Animated profile/banner + Premium comment stickers + Lite video (v0.3.32+35, not pushed)

## Gaps found and fixed
1. Premium comment stickers were fake: the comment sheet showed
   plain emoji characters and sent MS_STICKER:<emoji>, so nothing
   animated ever showed in comments. Now comments share the one
   real catalog in lib/host/stickers.dart with chat and the PWA:
   43 Emoji + 40 Characters animated WebP at /stickers/<id>.webp
   (verified locally: 83/83 files contain the ANIM chunk),
   Emoji/Characters tabs, Premium gate with lock and upsell,
   sends MS_STICKER:<real id>, renders MsAnimatedSticker 96px in
   the comment and 64px in the picker. Legacy emoji comments
   still render as text.
2. Animated profile picture/banner upload was flattened: the
   profile picker used imageQuality 72 + maxWidth/maxHeight,
   re-encoding GIF/animated WebP to a still. Now the original
   file is picked with no resize re-encode, GIF/WebP/HEIC/HEIF
   mime preserved, 5MB Lite guard on the phone, server Premium
   gate and 5MB cap unchanged. Video picture/banner still
   compresses LowQuality 24fps on the phone before upload.
3. Animated decode: GIF/WebP avatar, both profile banners and
   the full-screen viewer now decode without cacheWidth resize
   (isAnimatedImageMediaUrl), and MsAnimatedSticker never
   resizes, so animation shows instead of a still frame. Static
   images keep their Lite decode caps.

## Lite video autoplay audit (already correct, re-verified)
Every audible video (post, promoted, story, chat, fullscreen)
autoplays unmuted with no tap at 60 percent visible or half
viewport, legacy no-poster and Data Saver included, one audible
arbiter app-wide, stream-first Range with cached file only when
already on disk, dispose fully offscreen/hidden/covered/
backgrounded, compressed LowQuality 24fps uploads. Avatar and
banner loops autoplay muted like the PWA, visible-only,
download once into disk cache, dispose offscreen. No tap-to-play
gate anywhere in lib.

## Tests
- New tool/test-animated-media.mjs and
  test/animated_media_test.dart (added to CI test list).
- Node suites run three times each in this task; counts in the
  handoff. No local Flutter/Dart in this VM, Dart compile/test
  is CI proof after approval.
- Zero em dashes in lib. Not pushed, not released, PWA backend
  untouched.

## Still needs real-phone proof after approval/release
Premium comment sticker picker animates, send shows animated in
comment; GIF/WebP/video profile picture and banner animate on
own and other profiles; feed/story/chat video unmuted autoplay
and data rate; avatar loop cache-once on re-scroll.
