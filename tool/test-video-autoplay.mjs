// Video autoplay evidence (version from pubspec): source gates over the
// mobile lib plus executed worker /media checks (Range, HEAD,
// content type, auth) against the sibling PWA worker with an
// in-memory mock. No network, no live data, no quota.
// Run: node tool/test-video-autoplay.mjs
import assert from "node:assert";
import { readFileSync, readdirSync, statSync, existsSync } from "node:fs";
import { createHash } from "node:crypto";
import { DatabaseSync } from "node:sqlite";

let checks = 0;
const ok = (cond, label) => {
  assert.ok(cond, label);
  checks++;
  console.log("PASS", label);
};
const read = (p) => readFileSync(new URL("../" + p, import.meta.url), "utf8");
function dartFiles(dir) {
  const out = [];
  for (const name of readdirSync(new URL("../" + dir, import.meta.url))) {
    const rel = dir + "/" + name;
    const st = statSync(new URL("../" + rel, import.meta.url));
    if (st.isDirectory()) out.push(...dartFiles(rel));
    else if (name.endsWith(".dart")) out.push(rel);
  }
  return out;
}
const lib = dartFiles("lib").map(read).join("\n");

// Tap gate only under Data Saver (poster plus tap);
// Data Saver OFF autoplays unmuted when visible.
ok(lib.includes("Tap to play") && lib.includes("_awaitingTap"),
  "tap to play is the Data Saver poster gate");
ok(!lib.includes("_tapLoaded"), "no tap-loaded state in lib");
ok(!lib.includes("posterUrl.isNotEmpty && !dataSaver"),
  "legacy poster/data-saver gate removed");
ok(read("lib/host/video_playback.dart").includes(
  "bool videoAutoplayAllowed({required String posterUrl,"),
  "autoplay rule named in host");
ok(/videoAutoplayAllowed[\s\S]{0,200}=>\s*\n?\s*!dataSaver;/.test(
  read("lib/host/video_playback.dart")),
  "autoplay only with Data Saver off");

// Every audible surface: visibility mixin + arbiter + unmuted.
for (const path of [
  "lib/features/post/post_card.dart",
  "lib/features/stories/stories_screen.dart",
  "lib/features/chats/chats_screen.dart",
  "lib/host/widgets.dart",
]) {
  const src = read(path);
  ok(src.includes("MsVideoVisibility"), path + " visibility-gated");
  ok(src.includes("MsAudibleArbiter.claim"), path + " one audible");
  ok(src.includes("MsMediaCache.videoFile") ||
     src.includes("MsMediaCache.loopingVideoFile"),
     path + " cache-once");
}
ok(read("lib/features/stories/stories_screen.dart")
  .includes("setVolume(1)"), "story unmuted");
ok(read("lib/features/chats/chats_screen.dart")
  .includes("setVolume(1)"), "chat video unmuted");
ok(read("lib/features/post/post_card.dart")
  .includes("setVolume(muted?0:1)"), "post unmuted by default");
ok(read("lib/host/widgets.dart").includes("setVolume(0)"),
  "avatar/cover muted loop like PWA");

// Dispose offscreen / hidden tab / covered.
ok(read("lib/features/post/post_card.dart").includes("fraction==0 || !vpSurfaceVisible"),
  "post disposes fully offscreen");
ok(read("lib/host/app.dart").includes("TickerMode(enabled:index==i"),
  "hidden shell tabs stop video tickers");
ok(read("lib/host/video_playback.dart").includes("route.isCurrent"),
  "covered route pauses/disposes");
ok(read("lib/host/video_playback.dart")
  .includes("didChangeAppLifecycleState"), "lifecycle handled");

// Cache: abort oversize, validate, dedupe, concurrency, LRU.
const cache = read("lib/host/media_cache.dart");
ok(!cache.includes(".drain"), "oversize aborted, never drained");
ok(cache.includes("looksLikeVideoBytes"), "container magic validated");
ok(cache.includes("kMediaDownloadConcurrency"), "download concurrency cap");
ok(cache.includes("cachedOnly") && cache.includes("downloadUrl"), "check disk first, saver tap saves compressed clip");
ok(cache.includes("media download stalled"),
  "stalled download times out");

// Version (dynamic from pubspec, never goes stale).
const version = (read("pubspec.yaml").match(/^version:\s*(\S+)/m) || [])[1];
const semver = (version || "").split("+")[0];
ok(!!version, "pubspec version present " + version);
ok(read("lib/host/app.dart").includes("v" + semver), "drawer v" + semver);

// Worker /media: Range, suffix, 416, HEAD, content type, auth.
// Standalone clone (no sibling backend repo): source gates above
// already ran; skip backend checks instead of crashing.
const workerUrl = new URL("../../middleschools/worker.js", import.meta.url);
if (!existsSync(workerUrl)) {
  console.log("SKIP worker /media checks (no sibling middleschools/worker.js)");
  console.log(`video autoplay checks: ${checks}/${checks} PASS (backend skipped)`);
  process.exit(0);
}
const worker = (await import(workerUrl.href)).default;
const db = new DatabaseSync(":memory:");
db.exec(`
  CREATE TABLE users (id TEXT PRIMARY KEY, name TEXT, email TEXT,
    school TEXT, class_level TEXT, avatar_key TEXT, cover_key TEXT,
    bio TEXT, created_at INTEGER, verified_until INTEGER,
    public_key TEXT, privacy TEXT);
  CREATE TABLE sessions (token_hash TEXT PRIMARY KEY, user_id TEXT,
    created_at INTEGER);`);
const sha = (s) => createHash("sha256").update(s).digest("hex");
db.prepare("INSERT INTO users VALUES ('me','Me','me@example.test'," +
  "'School A','JSS1',NULL,NULL,'',?,NULL,NULL,NULL)").run(Date.now());
db.prepare("INSERT INTO sessions VALUES (?, 'me', ?)")
  .run(sha("tok-me"), Date.now());
const env = {
  DB: {
    prepare(sql) {
      return {
        args: [],
        bind(...a) { this.args = a; return this; },
        async all() { return { results: db.prepare(sql).all(...this.args) }; },
        async first() { return db.prepare(sql).get(...this.args) ?? null; },
        async run() {
          const r = db.prepare(sql).run(...this.args);
          return { meta: { changes: Number(r.changes) } };
        },
      };
    },
    async batch(stmts) { for (const s of stmts) await s.run(); },
  },
  ASSETS: { fetch: async () => new Response("asset") },
  MEDIA: {
    async head(key) {
      return key === "uploads/x/avatar-1.mp4"
        ? { size: 1000, httpMetadata: { contentType: "image/jpeg" } }
        : null;
    },
    async get(key, opts) {
      if (key !== "uploads/x/avatar-1.mp4") return null;
      const full = new Uint8Array(1000).map((_, i) => i % 251);
      const body = opts?.range
        ? full.slice(opts.range.offset, opts.range.offset + opts.range.length)
        : full;
      return { body, size: 1000, httpMetadata: { contentType: "image/jpeg" } };
    },
  },
  MEDIA_KV: { async getWithMetadata() { return { value: null, metadata: null }; } },
};
const media = (headers = {}, method = "GET") => worker.fetch(new Request(
  "https://middleschools.pages.dev/media/uploads/x/avatar-1.mp4",
  { method, headers: { cookie: "ms_session=tok-me", ...headers } }), env);

let res = await media({ range: "bytes=900-999" });
ok(res.status === 206, "range 206");
ok(res.headers.get("content-range") === "bytes 900-999/1000", "content-range");
ok(res.headers.get("content-length") === "100", "range content-length");
ok(res.headers.get("accept-ranges") === "bytes", "accept-ranges bytes");
ok(res.headers.get("content-type") === "video/mp4",
  "content-type by extension, not stored image/jpeg");
ok((await res.arrayBuffer()).byteLength === 100, "range body length");

res = await media({ range: "bytes=-50" });
ok(res.status === 206 &&
   res.headers.get("content-range") === "bytes 950-999/1000",
   "suffix range (moov tail)");

res = await media({ range: "bytes=5000-" });
ok(res.status === 416 &&
   res.headers.get("content-range") === "bytes */1000", "unsatisfiable 416");

res = await media({});
ok(res.status === 200 && res.headers.get("content-length") === "1000",
  "full GET with content-length (cache download)");

res = await media({}, "HEAD");
ok(res.status === 200 && res.headers.get("content-length") === "1000",
  "HEAD with content-length");

res = await worker.fetch(new Request(
  "https://middleschools.pages.dev/media/uploads/x/avatar-1.mp4"), env);
ok(res.status === 401, "no session cookie 401 (headers required)");

console.log(`video autoplay checks: ${checks}/${checks} PASS`);
