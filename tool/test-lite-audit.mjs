// Lite video/avatar/advert + FCM workflow audit checks
// (2026-12-28, after v0.3.31). Source gates, no network, no
// secret values. Run: node tool/test-lite-audit.mjs
import assert from "node:assert";
import { readFileSync, readdirSync, statSync } from "node:fs";
let n = 0;
const ok = (c, l) => { assert.ok(c, l); n++; console.log("PASS", l); };
const read = (p) => readFileSync(new URL("../" + p, import.meta.url), "utf8");
function files(dir, ext) {
  const out = [];
  for (const name of readdirSync(new URL("../" + dir, import.meta.url))) {
    const rel = dir + "/" + name;
    const st = statSync(new URL("../" + rel, import.meta.url));
    if (st.isDirectory()) out.push(...files(rel, ext));
    else if (name.endsWith(ext)) out.push(rel);
  }
  return out;
}
const lib = files("lib", ".dart").map(read).join("\n");

// Every audible surface: Data Saver OFF stream-first with
// no whole-file download before first frame; Data Saver ON
// poster plus tap, and the tap saves the compressed clip
// to disk for a zero-data rewatch.
for (const path of [
  "lib/features/post/post_card.dart",
  "lib/features/stories/stories_screen.dart",
  "lib/features/chats/chats_screen.dart",
  "lib/host/widgets.dart",
]) {
  const src = read(path);
  ok(src.includes("cachedOnly:true"), path + " saver-off stream-first Range");
  ok(src.includes("downloadUrl:msVideoVariantUrl"),
    path + " saver tap saves compressed clip to disk");
  ok(src.includes("_awaitingTap"), path + " saver poster plus tap");
}
ok(lib.includes("Tap to play"), "tap gate is the saver poster gate");
ok(read("lib/features/stories/stories_screen.dart")
  .includes("if(vpSurfaceVisible) _armTimer();"),
  "story timer never advances while covered");

// Avatar/cover muted loop, cache-once, visible-only dispose.
const widgets = read("lib/host/widgets.dart");
ok(widgets.includes("await c.setLooping(true);") &&
   widgets.includes("await c.setVolume(0);"),
  "avatar/cover muted loop");
ok(widgets.includes("MsMediaCache.loopingVideoFile"),
  "avatar/cover cache-once download");
ok(read("lib/host/media_cache.dart")
  .includes("if (cachedOnly) {"),
  "cachedOnly lookup cannot poison in-flight download map");

// Compressed uploads on every video path. Chat/assistant keep
// the default poster (chat video poster is shown); avatar/cover
// pass poster:false because no poster is displayed there.
const lite = read("lib/host/lite_media.dart");
ok(lite.includes("VideoQuality.LowQuality") &&
   lite.includes("frameRate: 24") &&
   lite.includes("includeAudio: true"),
  "upload compression low quality 24fps with audio");
ok(lite.includes("kLiteVideoUploadCapBytes"),
  "oversize uncompressed original refused on phone");
const chats = read("lib/features/chats/chats_screen.dart");
ok(chats.includes("maxBytes:5900000"),
  "chat video compressed before upload, poster kept");
ok(chats.includes("picked.path,'assistant',picked.mime)"),
  "assistant video compressed before upload, poster kept");
ok(!chats.includes("uploadMedia(m.path,'chat'"),
  "chat no longer uploads camera original");
ok(read("lib/features/profile/profile_screen.dart")
  .includes("uploadLiteMedia(f.path,kind,mime,poster:false)"),
  "avatar/cover video compressed before upload");
ok(read("lib/features/create_post/create_post_screen.dart")
  .includes("uploadLiteMedia(media!.path,"),
  "post video compressed before upload");
ok(read("lib/features/stories/create_story_screen.dart")
  .includes("uploadLiteMedia("),
  "story video compressed before upload");

// Image caps: no network image anywhere (one canonical URL
// through the disk cache); every memory image carries a
// decode cap. Animated stickers keep animating from the
// cached file with no resize still-frame.
for (const path of files("lib", ".dart")) {
  const src = read(path);
  for (const m of src.matchAll(/Image\.(network|memory)\(/g)) {
    const snippet = src.slice(m.index, m.index + 400);
    ok(snippet.includes("cacheWidth") ||
       path === "lib/host/stickers.dart",
      path + " image decode capped or animated at " + m.index);
  }
}
// Picker caps stay Lite on post/story/chat. Profile picture and
// banner deliberately pick without resize re-encode, which was
// flattening GIF/animated WebP Premium media to a still.
ok((lib.match(/dataSaver\?55:72/g) || []).length >= 3,
  "post story chat image pickers quality 72, DataSaver 55");
ok(read("lib/features/profile/profile_screen.dart")
  .includes("picker.pickImage(source:ImageSource.gallery);"),
  "profile animated picture banner picker preserves animation");

// Advert: profile/banner always display, Smart Link tap-only,
// ads ON unconditionally in feed slots.
const feed = read("lib/features/feed/feed_screen.dart");
ok(!feed.includes("imageUrl:'/promote-avatar.jpg'"),
  "promote advert profile not a blankable network avatar");
ok((feed.match(/assets\/icon\/icon-512\.png/g) || []).length >= 2,
  "promote + sponsored advert profiles bundled logo");
ok(feed.includes("promote-visibility.png"),
  "advert banner fallback bundled artwork");
ok((feed.match(/openSmartLink/g) || []).length === 2,
  "smart link only defined + Learn More tap");
ok(feed.includes("onTap:openSmartLink"),
  "smart link opens only from tap");
ok(feed.includes("SponsoredCard(key:ValueKey('sponsored-slot-"),
  "sponsored advert always in feed slot, ads ON");

// Notifications: token, channels, killed handler, no duplicate.
const push = read("lib/host/push_calls.dart");
ok(push.includes("onTokenRefresh.listen(_registerToken)"),
  "token refresh re-registers");
ok(push.includes("middleschools_messages") &&
   push.includes("middleschools_calls_v2"),
  "message + call channels created");
ok(push.includes("message.notification != null"),
  "killed handler does not duplicate system-displayed alert");
ok(push.includes("deleteToken()"),
  "logout invalidates FCM token");
ok(read("lib/main.dart").includes("initFirebaseForPush()"),
  "killed handler registered before runApp");
ok(read("android/app/src/main/AndroidManifest.xml")
  .includes("default_notification_channel_id"),
  "manifest default channel matches message channel");

// FCM GitHub Secret workflow: shape, project, stdin sync,
// never repo/APK, noninteractive guards, scope caveat.
const wf = read(".github/workflows/build.yml");
ok(wf.includes("secrets.FCM_SERVICE_ACCOUNT"),
  "FCM read from GitHub Secrets");
ok(wf.includes("middleschools-9e524") &&
   wf.includes("BEGIN PRIVATE KEY"),
  "FCM shape + project validated without printing value");
ok(wf.includes(
  "printf '%s' \"$FCM_SERVICE_ACCOUNT\" | npx --yes wrangler@4 pages secret put FCM_SERVICE_ACCOUNT --project-name=middleschools"),
  "wrangler pages secret put via stdin, production project");
ok(wf.includes("CLOUDFLARE_ACCOUNT_ID\" ]; then echo"),
  "account id required, no interactive prompt in CI");
ok(wf.includes("Cloudflare Pages > Edit"),
  "token scope caveat documented");
ok(wf.includes("next Pages deployment"),
  "secret redeploy caveat documented");
const buildJob = wf.split("deploy-backend:")[0];
ok(!buildJob.includes("FCM_SERVICE_ACCOUNT"),
  "build job never sees FCM secret, never in APK");
ok(!/FCM_SERVICE_ACCOUNT[^\n]*>\s*(lib|android|assets)/.test(wf),
  "FCM never written into repo/app tree");
ok(!lib.includes("FCM_SERVICE_ACCOUNT"),
  "app code holds no FCM service account");

// No em dash in anything this audit touched.
for (const path of [
  "lib/host/lite_media.dart", "lib/host/media_cache.dart",
  "lib/host/push_calls.dart", "lib/host/widgets.dart",
  "lib/features/chats/chats_screen.dart",
  "lib/features/profile/profile_screen.dart",
  "lib/features/stories/stories_screen.dart",
  "lib/features/feed/feed_screen.dart",
  ".github/workflows/build.yml",
]) {
  ok(!read(path).includes("\u2014"), path + " no em dash");
}
console.log(`lite-audit: ${n}/${n} PASS`);
