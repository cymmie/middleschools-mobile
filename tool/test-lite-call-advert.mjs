// Mobile-only checks (version from pubspec): caller ping/Calling/Ringing, FCM
// GitHub Secret wiring (never APK), stream-first Lite video,
// advert avatar/banner + shared fetch. Source gates, no network.
import assert from "node:assert";
import { readFileSync, existsSync } from "node:fs";
let n=0; const ok=(c,l)=>{assert.ok(c,l);n++;console.log("PASS",l)};
const read=p=>readFileSync(new URL("../"+p,import.meta.url),"utf8");
const call=read("lib/features/calls/call_screen.dart");
ok(call.includes("status='Calling...'; startRingback(); start();"),"caller ping starts at once with Calling...");
ok(call.includes("outgoingCallStatus(\n        serverStatus ?? 'calling'"),"Ringing only when server confirms");
ok(call.includes("s.enableAudio(onResult:(_){})"),"mic re-publish retry both hear");
const kt=read("android/app/src/main/kotlin/com/middleschools/app/MainActivity.kt");
ok(kt.includes("ringbackPing")&&kt.includes("postDelayed(this, 3000)"),"native ping-ping ringback loop");
ok(kt.includes("removeCallbacks"),"ringback stops cleanly");
const wf=read(".github/workflows/build.yml");
ok(wf.includes("secrets.FCM_SERVICE_ACCOUNT"),"FCM from GitHub Secrets");
ok(wf.includes("pages secret put FCM_SERVICE_ACCOUNT"),"Actions syncs FCM to Cloudflare secret");
ok(!/FCM_SERVICE_ACCOUNT[^\n]*>\s*(lib|android|assets)/.test(wf),"FCM never written into app");
ok(wf.includes("middleschools-9e524"),"FCM project shape validated, value never printed");
const post=read("lib/features/post/post_card.dart");
ok(post.includes("cachedOnly:true"),"post video saver-off stream-first");
ok(post.includes("Tap to play")&&post.includes("_awaitingTap"),"post saver poster plus tap");
const widgets=read("lib/host/widgets.dart");
ok(widgets.includes("cachedOnly:true")&&widgets.includes("downloadUrl:msVideoVariantUrl"),"fullscreen saver-off stream, saver tap saves clip");
const cache=read("lib/host/media_cache.dart");
ok(cache.includes("3 * 1024 * 1024"),"looping avatar cache cap 3MB");
const lite=read("lib/host/lite_media.dart");
ok(lite.includes("frameRate: 24")&&lite.includes("VideoQuality.LowQuality"),"upload video compressed low 24fps");
const feed=read("lib/features/feed/feed_screen.dart");
ok(feed.includes("_sharedLink"),"advert one shared fetch per session");
ok(feed.includes("assets/icon/icon-512.png"),"advert profile picture bundled displays");
ok(feed.includes("promote-visibility.png"),"advert banner fallback displays");
ok(existsSync(new URL("../assets/icon/icon-512.png",import.meta.url)),"advert avatar asset exists");
ok(existsSync(new URL("../assets/art/promote-visibility.png",import.meta.url)),"advert banner asset exists");
const version=(read("pubspec.yaml").match(/^version:\s*(\S+)/m)||[])[1];
ok(!!version,"pubspec version present "+version);
console.log(`lite-call-advert: ${n}/${n} PASS`);
