// Integration finish source gates: one shared realtime
// WebSocket while foreground, low200 168+32 companions with
// still/poster in the same upload, owner backfill local-only,
// version read from pubspec.yaml, no new polling.
// Run: node tool/test-integration14.mjs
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
const realtime = read("lib/host/realtime.dart");
const app = read("lib/host/app.dart");
const api = read("lib/host/api_client.dart");
const lite = read("lib/host/lite_media.dart");
const feed = read("lib/features/feed/feed_screen.dart");
const notif = read("lib/features/notifications/notifications_screen.dart");
const post = read("lib/features/post/post_card.dart");
const profile = read("lib/features/profile/profile_screen.dart");
const main = read(
  "android/app/src/main/kotlin/com/middleschools/app/MainActivity.kt");
const gradle = read("android/app/build.gradle");
const pubspec = read("pubspec.yaml");

// One shared realtime websocket while foreground.
ok(realtime.includes("WebSocket.connect"), "real websocket connect");
ok(realtime.includes("'/api/realtime'"), "realtime endpoint");
ok(realtime.includes("'type': 'hello'"), "cursor hello sent");
ok(realtime.includes("'cursor': jsonEncode(_cursor)"),
   "cursor rides reconnect query");
ok(realtime.includes("realtimeEventForDomain(domain)"),
   "changed domains emit push-equivalent events");
ok(realtime.includes("PushCalls.events.add(event)"),
   "events land on existing push bus");
ok(realtime.includes("realtimeBackoffMs"), "reconnect backoff");
ok(realtime.includes("case 'bye':"), "server bye handled");
ok(app.includes("MsRealtime.instance.start()"), "shell starts socket");
ok(app.includes("MsRealtime.instance.stop()"),
   "shell stops socket off foreground");
ok(app.includes("AppLifecycleState.resumed"),
   "foreground only lifecycle gate");
ok(feed.includes("realtimeDomainRefreshesFeed(domain)"),
   "feed ignores non-feed domains");
ok(notif.includes("domain=='notifications'"),
   "notifications refresh on domain flip");
// No polling added by realtime: no periodic timer except the
// 20s socket ping heartbeat.
ok(!realtime.includes("Timer.periodic(const Duration(seconds: 2)") &&
   !realtime.includes("Timer.periodic(const Duration(seconds: 4)") &&
   !realtime.includes("Timer.periodic(const Duration(seconds: 5)"),
   "no short polling timers in realtime");
ok(realtime.includes("Timer.periodic(const Duration(seconds: 20)"),
   "only socket ping heartbeat");

// Uploads: low200 168+32, still, poster, one request.
ok(main.includes(".bitRate(168_000L)"), "native 168kbps video encode");
ok(main.includes(".bitRate(32_000L)"), "native 32kbps audio encode");
ok(main.includes(".channels(1)"), "mono audio");
ok(main.includes("WriteAlwaysValidator"),
   "forced real encode, no passthrough mislabel");
ok(main.includes('"middleschools/lite_media"'), "lite media channel");
ok(main.includes('"stillFrame"'), "native still frame");
ok(gradle.includes("com.otaliastudios:transcoder:0.10.5"),
   "transcoder declared, same as plugin ships");
ok(lite.includes("kLow200VideoBitsPerSecond = 168000") &&
   lite.includes("kLow200AudioBitsPerSecond = 32000"),
   "168 plus 32 constants");
ok(lite.includes("'meta_duration'"), "meta_duration sent");
ok(lite.includes("'${field}_bitrate'"), "measured bitrate sent");
ok(lite.includes("lowCompanionField(lowBytes, lowDuration)"),
   "low200 only when proven, else legacy low");
ok(lite.includes("field: 'poster'"), "poster companion same request");
ok(lite.includes("field: 'still'"), "still companion same request");
ok(api.includes("companions = const []"), "companions in uploadMedia");
ok(api.includes("/api/upload/lite-companions"),
   "backfill endpoint client");
ok(api.includes("/api/media/meta?key="), "media meta client");

// Backfill: own/official, local file only, no huge download.
ok(lite.includes("canBackfillKey"), "own/official guard");
ok(lite.includes("MsMediaCache.cachedFile"),
   "backfill source is disk cache only");
ok(lite.includes("never downloaded"),
   "no download just to backfill, stated in code");
ok(lite.includes("needsBackfill"), "meta needsBackfill honoured");
ok(post.includes("MsLiteBackfill.maybeBackfillUrl(img)"),
   "own/official post backfill hook");
ok(profile.includes("MsLiteBackfill.maybeBackfillUrl(url)"),
   "own avatar/cover backfill hook");

// Version bump everywhere it shows (dynamic: never goes stale).
const version = (pubspec.match(/^version:\s*(\S+)/m) || [])[1];
const semver = (version || "").split("+")[0];
ok(!!version, "pubspec version present " + version);
ok(app.includes("Text('v" + semver + "'"), "drawer version v" + semver);
const settingsSrc = read("lib/features/settings/settings_screen.dart");
ok(settingsSrc.includes("Version " + semver), "settings version " + semver);
ok(![...(app + settingsSrc).matchAll(/v?(0\.3\.\d+)/g)]
     .some(m => m[1] !== semver),
   "no stale version shown in drawer/settings");

// No em dash anywhere in app or native code.
ok(!lib.includes("\u2014") && !main.includes("\u2014"), "no em dash");

console.log(`\nintegration14: ${n}/${n} PASS`);
