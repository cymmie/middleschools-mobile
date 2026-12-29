// Local integration test for the MiddleSchools worker Home feed
// algorithm (per-user rotating sequential probability) and /media
// Range support. Run: node tool/test-feed-media.mjs
// Uses an in-memory SQLite database behind a D1-shaped mock; no
// network, no live data. The worker lives in the sibling PWA repo.
import assert from "node:assert";
import { createHash } from "node:crypto";
import { DatabaseSync } from "node:sqlite";
import { existsSync } from "node:fs";
// Standalone clone (no sibling backend repo): skip backend
// checks instead of crashing on the import (problem 16).
const workerUrl = new URL("../../middleschools/worker.js", import.meta.url);
if (!existsSync(workerUrl)) {
  console.log("SKIP feed-media worker tests (no sibling middleschools/worker.js)");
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
    created_at INTEGER);
  CREATE TABLE posts (id TEXT PRIMARY KEY, user_id TEXT, type TEXT,
    text TEXT, image_key TEXT, created_at INTEGER, scope TEXT,
    class_level TEXT, pinned INTEGER DEFAULT 0);
  CREATE TABLE reactions (post_id TEXT, user_id TEXT, reaction TEXT);
  CREATE TABLE comments (id TEXT, post_id TEXT, user_id TEXT);
  CREATE TABLE post_views (post_id TEXT, user_id TEXT);
  CREATE TABLE friendships (requester_id TEXT, addressee_id TEXT,
    status TEXT);
`);
const sha = (s) => createHash("sha256").update(s).digest("hex");
const now = Date.now();
const OLD = now - 30 * 86400e3; // not new users
function addUser(id, name, school, klass) {
  db.prepare("INSERT INTO users VALUES (?,?,?,?,?,?,NULL,'',?,NULL,NULL,NULL)")
    .run(id, name, id + "@example.test", school, klass, null, OLD);
  db.prepare("INSERT INTO sessions VALUES (?,?,?)")
    .run(sha("tok-" + id), id, now);
}
addUser("me", "Me Student", "School A", "JSS1");
addUser("other", "Other Student", "School B", "JSS2");
addUser("friend", "Friend Student", "School C", "JSS1");
db.prepare("INSERT INTO friendships VALUES ('me','friend','accepted')").run();
// 200 newest posts from strangers, then older friend + own posts:
// the old newest-60 pool would never reach the friend/own posts.
for (let i = 0; i < 200; i++) {
  addUser("s" + i, "Stranger " + i, "School Z", "SSS1");
  db.prepare("INSERT INTO posts VALUES (?,?, 'School Life', ?, NULL, ?, 'home', 'SSS1', 0)")
    .run("p" + i, "s" + i, "post " + i, now - i * 60000);
}
db.prepare("INSERT INTO posts VALUES ('friend-old','friend','School Life','friend old',NULL,?,'home','JSS1',0)")
  .run(now - 12 * 3600e3);
db.prepare("INSERT INTO posts VALUES ('my-old','me','School Life','my old',NULL,?,'home','JSS1',0)")
  .run(now - 12 * 3600e3);
// More friend posts outside the newest-140 slice: sequential
// probability does not guarantee any single post a slot in one
// epoch, but with the friend slice in the pool several of these
// must land in the 60; without the slice, exactly zero can.
for (let i = 0; i < 20; i++) {
  db.prepare("INSERT INTO posts VALUES (?, 'friend', 'School Life', ?, NULL, ?, 'home', 'JSS1', 0)")
    .run("friend-" + i, "friend " + i, now - 12 * 3600e3 - i * 60000);
}
db.prepare("INSERT INTO posts VALUES ('pinned1','s0','School Life','pinned',NULL,?,'home','SSS1',1)")
  .run(now - 5 * 86400e3);

const env = {
  DB: {
    prepare(sql) {
      return {
        args: [],
        bind(...a) { this.args = a; return this; },
        async all() {
          return { results: db.prepare(sql).all(...this.args) };
        },
        async first() {
          return db.prepare(sql).get(...this.args) ?? null;
        },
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
  MEDIA_KV: {
    async getWithMetadata() { return { value: null, metadata: null }; },
  },
};

async function getPosts(user) {
  const res = await worker.fetch(new Request(
    "https://middleschools.pages.dev/api/posts?scope=home",
    { headers: { cookie: "ms_session=tok-" + user } }), env);
  assert.equal(res.status, 200);
  return res.json();
}

const a1 = await getPosts("me");
const a2 = await getPosts("me");
const b1 = await getPosts("other");
const ids = (d) => d.posts.map((p) => p.id);
assert.equal(a1.feedAlgorithm, "seqprob-v3");
assert.equal(typeof a1.feedEpoch, "number");
assert.equal(a1.posts.length, 60);
// Same student, same epoch: identical sequence (PWA and mobile).
assert.deepEqual(ids(a1), ids(a2), "same user must get same sequence");
// Different student: different draw.
assert.notDeepEqual(ids(a1), ids(b1), "different users must differ");
// Pinned stays first, outside the draw.
assert.equal(ids(a1)[0], "pinned1");
// Friend/own older posts are in the candidate pool and, with
// affinity weight, reach the returned 60 despite 200 newer posts.
const friendHits = ids(a1).filter((id) => id.startsWith("friend-")).length;
assert.ok(friendHits >= 2,
  "friend slice must reach the draw, got " + friendHits);
// No author twice in a row where avoidable.
for (let i = 1; i < a1.posts.length; i++) {
  assert.notEqual(a1.posts[i].author.id, a1.posts[i - 1].author.id);
}

// Sequential probability, measured: extract the pure ranking
// block and run 3000 epochs. A friend post (weight 3.2x) against
// two equal strangers must take first place about
// 3.2 / (3.2 + 1 + 1) = 61.5 percent of epochs, each stranger
// about 19.2 percent. That is the definition of sequential
// probability sampling without replacement.
{
  const { readFileSync } = await import("node:fs");
  const src = readFileSync(new URL("../../middleschools/worker.js",
    import.meta.url), "utf8");
  const block = src.slice(src.indexOf("const FEED_EPOCH_MS"),
    src.indexOf("/* __FEED_MEDIA_PURE_END__"));
  const { rankHomePosts } = eval(block + "; ({ rankHomePosts })");
  const wins = { a: 0, b: 0, c: 0 };
  for (let epoch = 0; epoch < 3000; epoch++) {
    const mk = (id, uid) => ({ id, uid, school: "X", class_level: "J",
      created_at: 0, like_count: 0, comment_count: 0, image_key: null });
    const ranked = rankHomePosts([mk("a", "u1"), mk("b", "u2"), mk("c", "u3")],
      { meId: "me", school: "A", classLevel: "J1",
        friendSet: new Set(["u1"]), epoch, isNewUser: false });
    wins[ranked[0].id]++;
  }
  assert.ok(Math.abs(wins.a / 3000 - 0.615) < 0.03, JSON.stringify(wins));
  assert.ok(Math.abs(wins.b / 3000 - 0.192) < 0.03, JSON.stringify(wins));
  assert.ok(Math.abs(wins.c / 3000 - 0.192) < 0.03, JSON.stringify(wins));
}

// /media Range: ExoPlayer-style ranged request on a video avatar
// stored with a wrong content type.
async function getMedia(headers) {
  return worker.fetch(new Request(
    "https://middleschools.pages.dev/media/uploads/x/avatar-1.mp4",
    { headers: { cookie: "ms_session=tok-me", ...headers } }), env);
}
let res = await getMedia({ range: "bytes=900-999" });
assert.equal(res.status, 206);
assert.equal(res.headers.get("content-range"), "bytes 900-999/1000");
assert.equal(res.headers.get("content-length"), "100");
assert.equal(res.headers.get("accept-ranges"), "bytes");
assert.equal(res.headers.get("content-type"), "video/mp4");
assert.equal((await res.arrayBuffer()).byteLength, 100);

res = await getMedia({ range: "bytes=-50" }); // suffix (moov tail)
assert.equal(res.status, 206);
assert.equal(res.headers.get("content-range"), "bytes 950-999/1000");

res = await getMedia({ range: "bytes=5000-" });
assert.equal(res.status, 416);
assert.equal(res.headers.get("content-range"), "bytes */1000");

res = await getMedia({});
assert.equal(res.status, 200);
assert.equal(res.headers.get("content-length"), "1000");
assert.equal(res.headers.get("content-type"), "video/mp4");

console.log("feed-media worker tests: PASS",
  { epoch: a1.feedEpoch, first5: ids(a1).slice(0, 5) });
