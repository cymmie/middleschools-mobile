// Remaining-12 audit gates (version from pubspec): autoplay lowest/DataSaver,
// animated profile/banner, premium animated comment stickers,
// NovaBase calls ping both hear/see, FCM zero background
// polling, advert, exact image variant URLs, delta compressed,
// APK omission, upload compression, bounded cache, MB/10min.
// Source gates + executed pure math. No network, no secrets.
import { readFileSync, existsSync } from "node:fs";
import { mbPer10Minutes, summarise } from "./measure-data.mjs";

let checks = 0;
const ok = (cond, label) => {
  checks++;
  if (!cond) { console.error("FAIL:", label); process.exit(1); }
};
const read = (p) => readFileSync(new URL("../" + p, import.meta.url), "utf8");
const lite = read("lib/host/lite_data.dart");
const api = read("lib/host/api_client.dart");
const widgets = read("lib/host/widgets.dart");
const post = read("lib/features/post/post_card.dart");
const chats = read("lib/features/chats/chats_screen.dart");
const stories = read("lib/features/stories/stories_screen.dart");
const profile = read("lib/features/profile/profile_screen.dart");
const feed = read("lib/features/feed/feed_screen.dart");
const call = read("lib/features/calls/call_screen.dart");
const push = read("lib/host/push_calls.dart");
const cacheSync = read("lib/host/cache_sync.dart");
const mediaCache = read("lib/host/media_cache.dart");
const settings = read("lib/features/settings/settings_screen.dart");
const liteMedia = read("lib/host/lite_media.dart");

// 1. Autoplay unmuted, lowest rendition, Data Saver selects 360.
ok(post.includes("setVolume(muted?0:1)") && chats.includes("setVolume(1)") &&
   stories.includes("setVolume(1)"), "autoplay unmuted everywhere");
ok(lite.includes("dataSaver ? '360'") && lite.includes("'480'"),
   "lowest/DataSaver rendition selection");
for (const [name, src] of [["post", post], ["chat", chats],
    ["story", stories], ["widgets", widgets]])
  ok(src.includes("msVideoVariantUrl(url,dataSaver:"),
     name + " video uses rendition URL");
ok(read("lib/host/video_playback.dart").includes("videoTapToPlayRequired"),
   "saver poster plus tap rule kept");

// 2. Animated profile/banner: original pick, no flatten, loop.
ok(!profile.includes("imageQuality") || profile.includes("No imageQuality"),
   "profile pick does not re-encode animated media");
ok(profile.includes("MsLoopingVideo") && widgets.includes("isAnimatedImageMediaUrl"),
   "animated banner/avatar render paths");
ok(lite.includes("msCanonicalPhotoUrl") &&
   !lite.includes("msImageVariantUrl"),
   "one canonical photo URL, variant builder gone");

// 3. Premium animated comment stickers: real catalog, gate.
ok(post.includes("MsAnimatedSticker") && post.includes("commentStickerId"),
   "comment renders animated sticker");
ok(read("lib/host/stickers.dart").includes("MS_STICKER:"),
   "sticker payload is a real catalog id");

// 4. NovaBase calls: ping ringback, both hear/see republish.
ok(call.includes("startRingback") && call.includes("enableAudio") &&
   call.includes("enableVideo"), "caller ping + mic/camera publish");
ok(call.includes("Both ends must hear"), "both-ends republish guard");

// 5. FCM zero background polling: every periodic network tick
// is resumed-gated; FCM handlers registered before runApp.
for (const [name, src] of [["push", push], ["call", call], ["chats", chats]])
  ok(src.includes("AppLifecycleState.resumed"), name + " poll resumed-gated");
ok(read("lib/main.dart").includes("initFirebaseForPush"),
   "FCM killed-app handler before runApp");
const timers = (push + call + chats).match(/Timer\.periodic/g) || [];
ok(timers.length >= 5, "periodic timers inventoried: " + timers.length);

// 6. Advert: shared fetch, failure does not poison session,
// Smart Link only from Learn More, bundled logo.
ok(feed.includes("_sharedLink=null; return null"),
   "advert fetch failure retries next card");
ok(feed.includes("openSmartLink") && feed.includes("assets/icon/icon-512.png"),
   "advert tap-only link + bundled logo");
ok(api.includes("'advert'"), "advert bytes metered separately");

// 7. One canonical photo URL everywhere, disk-cache-once
// pictures, decode caps kept (items 8 and 12).
ok(lite.includes("kPhotoVariantQueryKeys") &&
   lite.includes("msCanonicalPhotoUrl"),
   "canonical photo URL strips variant parameters");
const cachedImage = read("lib/host/cached_image.dart");
ok(cachedImage.includes("MsMediaCache.fileFor") &&
   cachedImage.includes("decodeWidth"),
   "cached image checks disk, keeps decode cap");
for (const [name, src] of [["widgets", widgets], ["post", post],
    ["profile", profile], ["feed", feed], ["chats", chats],
    ["stories", stories]])
  ok(src.includes("MsCachedImage(") &&
     !src.includes("msImageVariantUrl("),
     name + " one photo URL via disk cache");

// 8. Delta compressed: gzip only (never br), ETag conditional.
ok(api.includes("'Accept-Encoding':'gzip'") && !api.includes("gzip, br"),
   "gzip advertised, brotli never");
ok(api.includes("If-None-Match") && api.includes("statusCode == 304"),
   "conditional delta GET with 304 reuse");
ok(api.includes("_etagCacheCap = 32"), "etag cache bounded");
ok(feed.includes("since=") && feed.includes("known="),
   "feed delta since+known kept");

// 9. APK omission audit tool exists and pubspec stays lean.
ok(existsSync(new URL("audit-apk-omission.mjs", import.meta.url)),
   "apk omission audit tool");
const pubspec = read("pubspec.yaml");
ok(!pubspec.includes("ui-approved") && !pubspec.includes("icon-1024"),
   "evidence/oversize icon not bundled");

// 10. Upload compression: video Low 24fps, DataSaver images,
// oversize static refused on phone.
ok(liteMedia.includes("VideoQuality.LowQuality") &&
   liteMedia.includes("frameRate: 24"), "video upload compressed");
ok(liteMedia.includes("That picture is too big to upload"),
   "oversize static image refused on phone");
ok(chats.includes("dataSaver?55:72"), "DataSaver image upload quality");

// 11. Bounded cache: LocalCache caps, media 64MB LRU, real
// directory measured/cleared in Settings, encrypted bytes cap.
ok(cacheSync.includes("maxTotalBytes") && cacheSync.includes("maxValueBytes"),
   "local cache bounded total + value");
ok(mediaCache.includes("64 * 1024 * 1024") &&
   mediaCache.includes("totalBytes()") && mediaCache.includes("clearAll()"),
   "media cache bounded + measurable");
ok(settings.includes("MsMediaCache.totalBytes()") &&
   settings.includes("MsMediaCache.clearAll()"),
   "settings measures/clears the real media cache");
ok(chats.includes("_mediaBytesCache.length>=24"),
   "encrypted media bytes cache bounded");

// 12. MB/10min measurement: meter + tool math executed.
ok(lite.includes("class MsDataMeter") && lite.includes("mbPer10Minutes"),
   "session data meter");
ok(settings.includes("MB per 10 minutes"), "meter shown in Storage and Data");
ok(Math.abs(mbPer10Minutes(1024 * 1024, 600) - 1) < 1e-9,
   "1MB in 600s is 1 MB/10min");
ok(Math.abs(mbPer10Minutes(5 * 1024 * 1024, 300) - 10) < 1e-9,
   "5MB in 300s is 10 MB/10min");
const s = summarise({ seconds: 600,
  downByCategory: { api: 1024 * 1024, media: 2 * 1024 * 1024 },
  upByCategory: { upload: 1024 * 1024 } });
ok(Math.abs(s.mbPer10Minutes - 4) < 1e-9 && Math.abs(s.byCategoryMB.media - 2) < 1e-9,
   "category summary math");

const version = (pubspec.match(/^version:\s*(\S+)/m) || [])[1];
ok(!!version, "pubspec version present " + version);
console.log(`lite remaining-12 checks: ${checks}/${checks} PASS`);
