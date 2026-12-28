# Lite video/avatar/advert + FCM workflow audit (2026-12-28)

Audit of the v0.3.31 work only. No push, no deploy, no PWA
backend change, no version bump (0.3.32 is a parallel worker),
call_screen.dart untouched, no secret values anywhere.

## Verified already correct in v0.3.31

- Post video and fullscreen player: autoplay unmuted, no tap,
  60 percent visible or half viewport, one audible arbiter,
  pause partly away, dispose fully offscreen/hidden/covered/
  backgrounded, stream-first Range with cached file only when
  already on disk.
- Avatar/cover: muted loop, visible-only, dispose offscreen,
  download once into disk cache, 3MB looping cap, 64MB total.
- Sponsored advert: bundled profile logo, drawn banner always
  displays, Smart Link only from Learn More tap, one shared
  /api/ad/like fetch per session, Sponsored card unconditional
  in feed slots (ads ON).
- Notifications: token register with retry, onTokenRefresh,
  prefs sync, message + call channels, manifest default
  channel matches, killed handler registered before runApp.
- FCM workflow: secrets.FCM_SERVICE_ACCOUNT read only in the
  deploy-backend job, build job never sees it, never repo/APK,
  shape and project middleschools-9e524 validated, value never
  printed, wrangler pages secret put via stdin (the
  noninteractive form) to production project middleschools.

## Real gaps found and fixed

1. Story and chat video still downloaded the whole clip before
   first frame unless Data Saver was on. Now stream-first
   Range like PostVideo, cached file only when already on disk.
2. Story advance timer armed even when covered/backgrounded
   during load, skipping the story unseen. Now arms only
   while visible; vpEvaluate re-arms on return.
3. Chat and Assistant video uploaded the camera original, and
   chat rejected over about 6MB before compression. Now both
   compress on phone (LowQuality 24fps MP4, no poster upload),
   size checked after compression, payload mime follows the
   compressed file.
4. Avatar/cover video uploaded the camera original. Now
   compressed the same way, so the looping clip other students
   cache once is small.
5. Lite upload fallback uploaded a large original when
   compression failed, despite its own comment. Now a video
   still over about 6MB after compression is refused on the
   phone with a clear message instead of burning data.
6. A cachedOnly stream-first lookup could register in the
   media cache in-flight map, making a looping avatar for the
   same clip join it, get null, and stream instead of caching
   once. CachedOnly lookups no longer register.
7. Promote advert profile was still the network avatar that
   blanks on Lite. Now the bundled logo, same as Sponsored.
   Banner image failure already fell back to bundled artwork;
   a text-only promo still shows no banner by design.
8. Killed/background duplicate alerts: Android tokens get a
   notification payload the system displays itself, and the
   background handler also posted a local copy, so every
   message/like showed twice. Handler now posts locally only
   for data-only messages; calls stay data-only and ring as
   before. Foreground still posts locally.
9. Logout and account deletion left the FCM token live, so a
   signed-out student's alerts kept arriving on a shared
   phone. Now the token is invalidated on sign-out and the
   next login mints and registers a fresh one.
10. Uncapped image decodes: fullscreen picture viewer,
    encrypted chat picture viewer, premium sticker grid. Now
    cacheWidth 1080 / 1080 / 192. Every network/memory image
    in lib now carries a decode cap.
11. FCM workflow: missing CLOUDFLARE_ACCOUNT_ID would make
    wrangler prompt for an account in CI; now a loud early
    failure. Shape validation also checks client_email and
    the private key header, still printing nothing. Failure
    hint and comments now state the token scope caveat
    (Account > Cloudflare Pages > Edit on that account; a
    Workers-only token fails with Authentication error
    [code: 10000]; Pages permission is account-wide) and the
    redeploy caveat (a Pages secret change applies to the
    next deployment, syncing alone does not restart the
    running production deployment).

## Tests, each run once

- node tool/test-lite-audit.mjs: 70/70 PASS (new, gaps above).
- node tool/test-lite-call-advert.mjs: 20/20 PASS.
- node tool/test-video-autoplay.mjs: 43/43 PASS (includes
  executed worker /media Range/HEAD/auth checks, read-only).
- node tool/test-feed-media.mjs: PASS.
- Dart: test/lite_call_advert_test.dart extended with audit
  source gates; already in the CI test list. No local
  Flutter/Dart in this VM, so Dart compile is CI proof.
- Zero em dashes in every touched file. Workflow YAML parses.

## Still needs real-phone proof after approval/release

Feed/story/chat video unmuted autoplay and data rate, avatar
loop cache-once, advert display, one killed-app message alert
(not two), logout stops alerts, compressed chat/avatar upload.
FCM secret itself still must exist in GitHub Secrets and the
Cloudflare token must carry Pages Edit; after the first sync,
one Pages deployment is needed before it takes effect live.
