# Facebook Lite research - merged and validated

Date: 2026-12-28 (Africa/Lagos)
Scope: architecture, data saving, video, images, cache, compression. No push made for this research.

## Honest scope note

Zenas asked for evidence from very many sources. This report does not claim 10,000 sources were read. It merges the strongest primary Meta engineering sources with independent reporting and current secondary checks, and it separates validated facts from weak or conflicting web claims. Quality beats padding: many low-quality pages repeat each other or invent figures.

## Validated core: how Facebook Lite was built

1. **Thin client + proxy server.** The phone app is a small virtual machine / rendering engine with OS capabilities (file, camera, SQLite, UI). Product code lives on Meta servers. The server fetches backend data and sends screens as a compressed UI tree similar to a DOM. Resources are sent on demand and cached, instead of bloating the APK.
   - Primary: Meta Engineering, How we built Facebook Lite (2016).
2. **Three launch goals:** APK below 1 MB, minimise data and work on 2G, run on Gingerbread / 2009-class device (example 290 MB RAM, 600 MHz, 180 MB storage).
3. **Custom wire protocol:** not HTTPS. Custom message protocol over TLS directly over TCP, one persistent connection for the session. Dynamic shared dictionary compression across the session. LZMA2 server-to-client, DEFLATE client-to-server.
4. **Diff / delta updates:** if a screen changes only slightly (like counts, one new comment), server sends only the diff over the existing screen, not the whole screen. Server can also push updates without client polling.
5. **Exact-size images:** Lite image servers know screen width, height and density. Server adjusts JPEG quality and formats images at exact size needed, rather than a few CDN sizes. Large images chunked. Image server provides caching and transcoding. Meta said most app data usage comes from images, so this was a main target.
6. **Small APK by omission:** translations, PNG resources and product code are not in the APK; sent on demand and cached. Unicode symbols used instead of some icon images. Animations and heavy UI avoided. Cache sizes kept in tens of MB. Memory released when backgrounded.
7. **Server-assisted origin:** Snaptu platform, acquired 2011, heavily server assisted, offloading heavy lifting from the phone. Lite later about 2 MB vs full app 51 MB in Meta 2020 account; current secondary listings put Lite under about 4 MB, size varies by device/version.
8. **Feature trade-off and downloadable modules:** rich features like live video were rebuilt economically. Advanced video player module plus downloadable live video module extends the app only for people who choose video, without affecting those who do not. Product adapts by intent; users can enable/disable heavier features.
9. **Simpler product surface:** fewer homepage items, stripped default settings, storage alerts. Less navigation waste means less data.
10. **Litho:** Meta declarative Android UI framework used across Facebook, Messenger, Facebook Lite and Workplace, up to 35 percent scroll improvement, background layout, incremental rendering. This is performance/memory, not directly data saving.

## Video: the part that matters most

Validated:
- At launch Lite had no video risk taken; video support added later.
- Facebook product lead Vijay Shankar: they call out the file size of the video, and make resolution slightly lower so it loads faster.
- Meta Data Saver lowers video resolution. Help documentation does not give a fixed MB saving.
- Meta general video system: adaptive bitrate (ABR) chooses quality by bandwidth; multiple resolutions such as 360p, 480p, 720p, 1080p; advanced codecs VP9 and later AV1 prioritised for highly watched videos because encoding everything advanced is too costly. AV1 about 30 percent better coding efficiency than VP9/HEVC in Meta account; multiple bitrate encodings, client selects fit for connection.
- Therefore Lite video saving is mainly: lower resolution/bitrate first, ABR, file-size warning, user intent/opt-in modules, and not treating video as free.

Arithmetic that cannot be escaped:
Data MB per minute = total bitrate kbps x 60 / 8 / 1000.
- 200 kbps total = 1.5 MB/min
- 400 kbps = 3.0 MB/min
- 700 kbps = 5.25 MB/min
- 1000 kbps = 7.5 MB/min
- 2500 kbps = 18.75 MB/min
So even a very compressed 400 kbps autoplay video burns 3 MB for every minute actually streamed, plus any prefetch of videos scrolled past. Compression reduces the rate; it never makes autoplay video zero-data. If every feed video autoplays unmuted, data use is controlled only by (a) lowest playable bitrate, (b) streaming only the seconds actually watched, (c) stopping instantly offscreen, (d) no prefetch of next videos, (e) cache-once for repeats/avatars, and (f) server-side transcoded low renditions for old uncompressed uploads. Client-only compression of new uploads cannot fix legacy server files.

## Images
Validated Lite method is exact-size + JPEG quality adjustment + transcoding/cache on image servers, plus user picture-quality choice reported at India launch. WebP generally 25-35 percent smaller than JPEG in cited tests, but claims about a specific 2024 Facebook WebP rollout in weak secondary pages were not validated here and should not be relied on.

## Cache and offline
Validated: resources cached on device, image/resource caches tens of MB, local cache avoids repeat requests. Not validated: full offline mode. Thin-client design means new screens need connection; cached screens/media can show, but Lite strength is weak signal, not no signal. Claims of aggressive prefetch conflict with other claims of minimal prefetch; primary Meta source supports server push/diff and caching, not indiscriminate media prefetch. For data saving, prefetch must be tiny, conditional, and never video on mobile data.

## Claims rejected or not proven
- Fixed figures such as under 50 MB/month, 5-10 MB per 30 min, 10x saving, 10-25 MB/hour: no primary Meta figure found; depends entirely on video minutes and bitrate.
- Simplified WebView architecture: contradicts primary thin-client VM/rendering engine account.
- Batched notification waves, separate Messenger protocol path, exact sync frequency settings, text-only mode, Lite Mode image toggle: not validated from primary sources in this research.
- No autoplay ever / autoplay always: settings and versions vary. Validated point is Data Saver lowers resolution and autoplay is controllable; Lite design intent is lower data, not free autoplay.

## What MiddleSchools must copy, in order
1. Server does heavy lifting: exact-size image variants (avatar, feed, cover, story, chat thumb), quality by surface/network, WebP where safe, cache headers, delta sync only changed fields, compressed JSON, pagination, no polling.
2. Video renditions on server for every post/story/chat/avatar video, including legacy: poster, 240p/360p low rendition about 250-450 kbps total for feed autoplay, higher only on fullscreen/Wi-Fi/user choice. Stream Range segments, never whole-file download before play.
3. Autoplay discipline if Zenas keeps autoplay unmuted: one audible only, at least 60 percent visible, stop and cancel download immediately offscreen/hidden, no next-video prefetch, buffer cap a few seconds ahead, cache-once looping avatar/banner, file-size/data label on video.
4. Upload compression on phone plus server verification/transcode; reject or transcode oversize legacy-style files.
5. APK: split by ABI already; remove/defer heavy modules, downloadable feature modules where Play/direct-download route allows, bundled assets audit, R8/resource shrinking, no duplicate art/fonts.
6. Measure honestly: in-app data counter per session by category (feed images, video seconds x bitrate, chat, calls, ads), test on throttled network, report MB per 10 minutes scrolling. No claim Lite without that number.

## Sources
Primary Meta:
- https://engineering.fb.com/2016/03/09/android/how-we-built-facebook-lite-for-every-android-phone-and-network/
- https://tech.facebook.com/engineering/2020/8/facebook-lite-made-in-tel-aviv/
- https://engineering.fb.com/2017/04/18/android/open-sourcing-litho-a-declarative-ui-framework-for-android/
- https://engineering.fb.com/2021/04/05/video-engineering/how-facebook-encodes-your-videos/
- https://engineering.fb.com/2023/02/21/video-engineering/av1-codec-facebook-instagram-reels/
Independent / secondary used for corroboration and conflict checks:
- https://www.infoq.com/news/2016/03/facebook-emerging-market-app/
- https://www.gadgets360.com/apps/news/facebook-lite-clocks-100-million-monthly-active-users-811506
- https://www.business-standard.com/article/technology/facebook-launches-its-compressed-version-lite-in-india-115063000733_1.html
- https://www.business-standard.com/article/news-ians/facebook-launches-lite-to-get-2g-users-on-board-115063000809_1.html
- https://scoredapps.com/apps/facebook-lite/
- https://jaragram.com/blog/facebook-lite-vs-facebook-2026
- https://esimonline.asia/en/guides/how-much-data-facebook-abroad
- https://macmyths.com/how-to-enable-disable-facebook-data-saver-mode/

## Deep research addendum - 2026-12-28 afternoon

Validated additions:
- Current Lite is Android-focused; independent Dec 2026 AppBrain record about 3.54 MB, Android 8+, not historical under 1 MB. Builds vary.
- In-session server push over persistent connection is distinct from killed-app FCM notification wake-up.
- Litho/Components improves client rendering/scroll, not server-driven UI itself.
- Prefetch is a measured trade-off; unused prefetch wastes data/server/cache. Cache tens of MB, cache-assisted weak-network tolerant, not full offline.
- Messenger chats built into Lite; Messenger Lite shut down 2023. Current Lite listing does not promise one-to-one voice/video calls; historical Rooms and Messenger Lite calls must not be conflated. Treat MiddleSchools calls as heavy optional native primitive with lightweight FCM ringing.
- Meta media: viewport/exact-size images, WebP 25-35% vs JPG in Meta test, upload transcode, multiple H.264 renditions first, VP9/AV1 popularity/device gated. Data Saver lowers video resolution; independent in-app check reports up to 40% less claim, not guarantee. No validated standard MB file-size label in Lite front end.
- Lite is not privacy-lite; broad data collection reported. MiddleSchools must not copy tracking/ads/contact/location defaults for students.

MiddleSchools decisions for discussion, no push:
1. Thin client partial: feature-host declarations/data server-side, native host primitives for exact UI/chat/calls/video/navigation. Not pixel-by-pixel server layout.
2. Custom compressed connection: copy delta/diff/compression principle, not custom TCP on Cloudflare. HTTPS Brotli/gzip, cursors, conditional requests, foreground realtime, FCM wake-up, zero background polling.
3. Exact-size low-quality images: bucketed variants by surface/density/network to preserve cache/quota; WebP first, JPEG fallback, animated media preserved.
4. Small APK by omission: audit plugins/assets/fonts/native libs, ABI splits, dormant primitives. Player built in for MiddleSchools because autoplay/calls core; downloadable executable modules not suitable direct-download route and not proven original Lite architecture. Server declarations/resources on demand.
5. Video lowest/Data Saver default: poster, 360p about 350-500 kbps Data Saver, 480p about 700-900 kbps default mobile, 720p Wi-Fi/fullscreen/explicit. No MB label front end per Zenas; backend metadata only. Autoplay unmuted visible-only, one audible, instant cancel offscreen, no next-video prefetch mobile data.
6. PWA and mobile uploads both compressed before upload; server verifies/transcodes legacy/popular. Client compression alone cannot fix old uncompressed server videos. H.264 universal first; VP9/AV1 later popularity/device gated.
7. Notifications/calls: FCM wake-up plus delta fetch, coalesce low priority, privacy-safe previews, zero polling. Calls optional heavy primitive, lightweight ringing.
8. Offline: cache-first reading, offline outbox drafts/actions, bounded LRU caches, storage controls; stronger than Lite.
9. Measure MB/10-min by surface and rendition before claiming Lite; quota guard one bulk push/one clean test.
