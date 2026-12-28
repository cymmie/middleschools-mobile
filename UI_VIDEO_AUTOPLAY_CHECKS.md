# Video autoplay / avatar / Lite data checks (v0.3.30+33, not deployed, not released)

## Rule restored
Every video autoplays UNMUTED with no tap while properly in view
(60 percent visible, or covering half the viewport), legacy
no-poster and Data Saver included. The v0.3.28/29 legacy
"Tap to play - saves data" gate is removed everywhere (post,
promoted, story, chat plain/legacy/encrypted, fullscreen).
Avatar/cover loops autoplay muted with no tap, exactly like the
PWA (muted loop playsinline): a profile picture must not talk
over the one audible video. Tap now only pauses/resumes a
playing video, or retries after automatic retries failed.

## Root causes found
1. Legacy no-poster + Data Saver tap gate in PostVideo.
2. Profile-tab post videos could NEVER autoplay: PostCard scope
   defaulted to home, so tabIndex 0 while shellTab was 4
   (Profile) and the route was first, so wrongTab was always
   true. Fixed generically: shell pages are TickerMode-gated,
   every video surface uses the shared MsVideoVisibility mixin
   (scroll, covered route, hidden tab, lifecycle, metrics,
   layout-shift re-evaluate from build). tabIndex removed.
3. Every MsLoopingVideo avatar/cover loaded and played on build,
   including offscreen cacheExtent items and hidden IndexedStack
   tabs: parallel downloads, decoder exhaustion, buffering burn,
   starving the post video. Now visible-only (half on screen),
   pause partly away, dispose fully offscreen/covered/hidden/
   backgrounded, reload from disk cache at zero data.
4. Chat videos initialized every bubble on build (buffer burn)
   and needed a tap; legacy chat video left the app to an
   external browser. Now one _ChatVideo: visible-only unmuted
   autoplay, dispose offscreen, in-app always.
5. Story video: no explicit volume, error swallowed to black,
   and the 5 second timer advanced before a slow video ever
   played. Now volume 1, cache-first, auto-retry once by
   streaming, timer arms only when ready (max of 5s/duration).
6. One audible video was only enforced inside PostVideo. Now
   MsAudibleArbiter covers post, story, chat and fullscreen;
   claiming pauses the previous owner.
7. Cache burn bugs: oversize clips were fully drained then
   streamed again (double data); a stalled download hung the
   avatar forever; a failed download stayed in the in-flight
   map for 2 minutes serving stale failure; no validation, so
   an HTML error page could poison the cache. Now abort without
   draining, 25s idle timeout, in-flight dedupe only while
   running, content-type + container-magic validation, at most
   2 concurrent downloads, 96MB LRU total cap.
8. Data Saver explicit choice now has a real Lite effect that
   does not gate autoplay: audible clips play from cache if
   already downloaded, otherwise Range-stream (scrolling past
   early only spent the buffered part) instead of downloading
   the whole clip up front. Avatar cache-once stays, it is the
   data saver there.

## URL / headers / Range / codec investigation
- URL: mediaUrl hardened. Bare key, media/<key>, /media/<key>,
  uploads/<key>, protocol-relative and rooted site assets
  (/promote-avatar.jpg) all normalise correctly; path segments
  encoded. No more /media/media/... 404 black boxes.
- Headers: /media requires the session cookie (401 without,
  executed check). Download, stream and Range requests all
  carry it; matching is by host, not string prefix.
- Range: worker already correct (build 135): 206 with
  content-range/content-length/accept-ranges, suffix range for
  moov-at-end, 416 unsatisfiable, HEAD, content-type by
  extension even when stored type is image/jpeg. Executed
  against the worker in tool/test-video-autoplay.mjs.
- Codec: MP4/H.264 plays everywhere; MOV/HEVC and WebM/VP9 can
  error black on Android decoders. Mobile upload now prefers
  the compressed MP4 for MOV/WebM originals even when not
  smaller. Legacy/PWA-uploaded MOV/WebM already on the server
  can still fail on some phones: automatic stream retry, then
  failed state. Server-side normalisation is the remaining fix
  and is a backend decision, not done here (no deploy).
- Caps: post video 6MB, club 8MB, avatar/cover 5MB, promote
  creative 15MB server-side; cache caps 8MB looping, 16MB
  audible cover all of them. Oversize streams with Range.

## Lite data
Load only when properly in view, one audible playing, dispose
offscreen (buffering and decoder released), download once per
device then file playback, dedupe same clip, 2-download
concurrency cap, abort oversize, LRU prune. First view of an
uncached clip downloads it (poster/spinner, then unmuted
autoplay); every later view is zero data. That is the
cache-once trade: no re-download on re-scroll.

## Tests / evidence
- node tool/test-video-autoplay.mjs: 43/43 PASS (source gates
  over lib + executed worker /media Range/HEAD/auth checks).
- test/lite_video_test.dart rewritten for the new rule
  (autoplay legacy/poster/Data Saver, visibility, arbiter,
  cache key/magic/caps, URL normalisation, source gates);
  already in the CI test list. No local Flutter/Dart in this
  VM, so Dart compile/test is CI proof, not run here.
- tool/test-feed-media.mjs is stale (expects seqprob-v1,
  worker is seqprob-v3) and fails before its media section;
  its /media assertions are covered by the new script.
- Version 0.3.30+33 in pubspec, drawer, Settings, CI evidence
  zip and release names. NOT deployed, NOT released, no push.

## Still needs real-phone proof after approval/release
Scroll feed (legacy + Lite video unmuted autoplay, one at a
time), profile tab video, story video with sound, chat video,
video avatar/cover visible, scroll away/back (no re-download),
hidden tab silence, data use, killed-app notifications and
calls unchanged.
