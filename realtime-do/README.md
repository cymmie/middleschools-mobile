# MiddleSchools realtime idle-sync Worker

A separate Cloudflare Worker with one SQLite Durable Object class
(`RealtimeHub`) that replaces polling with hibernating WebSockets.

Why separate: the Pages advanced-mode worker cannot bind Durable Objects,
so it cannot hold a hibernating socket or broadcast across isolates. This
Worker holds the sockets. Pages keeps owning data, auth sessions and delta
sync, and talks to this Worker over HTTPS.

Status: built and unit tested, NOT deployed, NOT wired into Pages or the
clients yet. See "Blockers before this is live" at the bottom.

## The idle contract

- Sockets are accepted with `ctx.acceptWebSocket()` (Hibernation API),
  never `ws.accept()`. Idle sockets stay open at the edge while the
  Durable Object is evicted from memory. Idle duration is not billed.
- No ping, no heartbeat, no timers, no alarms on the server. The object
  wakes only for a connect, a client message, a close, or an internal
  broadcast. The client's only timers are token refresh and reconnect
  backoff, and both are cancelled the moment the app hides.
- Per-socket state (user, rooms, expiry) lives in `serializeAttachment()`
  so it survives hibernation. Class fields are disposable.
- A broadcast sends only `{ type: "changed", domains, rooms, cursor }`.
  No message bodies, no names, no content ever crosses this Worker.
- The client then delta fetches only the named domains from Pages with
  its own stored cursor, and advances the cursor from the Pages response.
  Catch-up after hidden/offline time is the same Pages delta fetch, run
  once on every connect (`hello`). This Worker never serves history.
- Hidden tab / backgrounded app: the client closes the socket and runs
  nothing until visible again. Web Push / FCM stays the wake-up path.
  Reference implementation: `client/realtime-client.js`.

Quota shape: one Worker request + one Durable Object request per connect,
the same per broadcast per shard, zero while idle, zero while hidden.
The only recurring cost is the Pages delta fetch after a real change,
which already exists today.

## Rooms

One socket per student carries all of their rooms. Room names are
`<kind>:<id>`:

| Room | Meaning | Broadcast when |
|---|---|---|
| `user:<userId>` | that student's devices | DM arrives, notification, friend request, call signal, premium change |
| `school:<schoolId>` | whole school | school post, story, announcement |
| `class:<id>` | one class community, e.g. `class:school42:sss2` | class post or message |
| `group:<groupId>` | group chat / club | group message |
| `dm:<id>` | one DM thread, opaque id minted by Pages | DM message, receipt, typing-free updates |

Membership is decided by Pages when it mints the token. This Worker only
checks the signed claims. Pages must never mint a room the student is not
in. Rooms are capped at 128 per token.

Implementation note: `acceptWebSocket` allows at most 10 tags per socket,
but a student can be in more than 10 rooms, so sockets are tagged only
with `user:<id>`. User-room broadcasts use the tag lookup; shared-room
broadcasts scan the shard's sockets and match the attachment rooms. The
default shard is one global hub. If it ever gets hot, shard by school:
put `shard: "<schoolId>"` in the token and pass the same shard (or
`shards: [...]` for cross-school DMs) to broadcast/kick. No code change
needed, it is already supported.

## Auth: signed tokens

Token format: `v1.<base64url payload>.<base64url HMAC-SHA256>`, signed
with `REALTIME_SECRET`. Payload: `{ sub, rooms, iat, exp, shard? }`.
Lifetime is capped at 1 hour; mint 10 minute tokens. The token must
include the student's own `user:<sub>` room.

Transport, in order of preference:

1. `Authorization: Bearer <token>` (native app)
2. `X-Realtime-Token: <token>` (native app)
3. WebSocket subprotocols `ms-realtime-v1, token.<token>` (browser,
   which cannot set headers). The server echoes only `ms-realtime-v1`.

A token in the URL query string is refused with 400. URLs get logged.

Expiry enforcement: checked at connect, and again on every broadcast (an
expired socket is closed with code 4401 instead of notified). There is no
timer to close expired sockets, by design. The client refreshes and
reconnects before `exp`. For instant revocation (ban, school/class move,
group removal) Pages calls `/internal/kick` and the client reconnects
with a fresh token carrying the new rooms.

## Endpoints

| Route | Auth | Purpose |
|---|---|---|
| `GET /healthz` | none | liveness, touches no Durable Object |
| `GET /ws` | signed token | WebSocket upgrade |
| `POST /internal/broadcast` | `X-Internal-Secret` | notify rooms that domains changed |
| `POST /internal/kick` | `X-Internal-Secret` | close all sockets for one user |

Broadcast body:

```json
{
  "rooms": ["dm:thread-9", "user:student-2"],
  "domains": ["messages", "chats"],
  "cursor": 1735689600000,
  "eventId": "msg-481516-created",
  "excludeUserId": "student-1",
  "shard": "global"
}
```

- `domains`: what changed (`posts`, `stories`, `messages`, `chats`,
  `groups`, `friends`, `notifications`, `school`, `class`, `profile`,
  `premium`, `promote`, `calls`, ...). Names only.
- `cursor`: opaque Pages delta cursor, passed through untouched. Optional.
- `eventId`: optional but recommended. Retried broadcasts with the same
  id are deduped in SQLite for 24 hours, so Pages can safely retry.
- `excludeUserId` / `excludeSocketId`: skip the sender, who already has
  the change. The socket id is in the client's `hello` message; the
  client can send it with writes so Pages can pass it back here.
- Response: `{ ok, delivered, deduped, seqByShard }`. `delivered: 0` is
  normal when nobody is connected; their next connect catch-up covers it.

Kick body: `{ "userId": "student-1", "shard": "global" }`.

## Pages integration (not done yet, this is the wiring guide)

Pages needs three new settings: `REALTIME_SECRET` and `INTERNAL_SECRET`
(the same values as this Worker) and `REALTIME_URL` (this Worker's URL).
`src/token.js` is dependency-free WebCrypto and can be copied into the
Pages worker as-is.

1. Token endpoint, session-authenticated, computes rooms server-side:

```js
import { mintToken } from "./realtime-token.js"; // copy of src/token.js

// POST /api/realtime/token  (existing session auth)
const rooms = [
  `user:${user.id}`,
  `school:${user.schoolId}`,
  `class:${user.schoolId}:${user.className}`,
  ...user.groupIds.map((id) => `group:${id}`),
  ...user.dmThreadIds.map((id) => `dm:${id}`),
];
const token = await mintToken(env.REALTIME_SECRET, {
  sub: user.id,
  rooms,
  ttlSeconds: 600,
});
return Response.json({ token, url: `${env.REALTIME_URL}/ws`, exp: ... });
```

2. Broadcast after writes, fire-and-forget with `waitUntil` so a realtime
   failure never fails the write itself:

```js
function notifyChanged(env, ctx, { rooms, domains, cursor, eventId, excludeUserId }) {
  ctx.waitUntil(
    fetch(`${env.REALTIME_URL}/internal/broadcast`, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-internal-secret": env.INTERNAL_SECRET,
      },
      body: JSON.stringify({ rooms, domains, cursor, eventId, excludeUserId }),
    }).catch(() => {}), // catch-up on next connect covers a lost notice
  );
}
```

Call it from every write path that today bumps `sync_versions`: posts,
stories, DMs, group messages, receipts, friends, notifications, premium,
promote, calls. Keep the existing delta endpoints exactly as they are;
they become the catch-up path instead of the polling path.

3. Client: implement `client/realtime-client.js`'s contract in the PWA
   and the mobile app. On `changed`, delta fetch the named domains. On
   `hello`, run one catch-up. On hidden, close. Only remove the current
   `/api/realtime` polling after this is proven live on real devices.

## Deploy

Nothing here is deployed yet. When Zenas gives the go-ahead:

Option A, Wrangler (recommended, handles the Durable Object migration):

```sh
cd realtime-do
npm install --save-dev wrangler
npx wrangler login
npx wrangler secret put REALTIME_SECRET   # long random value
npx wrangler secret put INTERNAL_SECRET   # a different long random value
npx wrangler deploy
```

`wrangler.toml` already declares the binding and the `v1` migration with
`new_sqlite_classes = ["RealtimeHub"]`, which is the SQLite backend the
Workers Free plan requires for Durable Objects. Never change it to
`new_classes`.

Option B, dashboard Git integration: Workers & Pages > Create > Worker >
connect the repository, root directory `realtime-do`, deploy command
`npx wrangler deploy`. Then add the two secrets under the Worker's
Settings > Variables and Secrets.

Option C, dashboard only: Workers & Pages > Create > Worker, paste
`src/index.js` with its imports bundled, then Settings > Bindings > add a
Durable Object binding named `REALTIME_HUB` with class `RealtimeHub`,
and add the two secrets. Warning: if the dashboard flow does not offer
the SQLite storage backend / `new_sqlite_classes` migration for the new
class, stop and use Option A or B. A key-value backed class will not work
on the Free plan and cannot be converted later.

After deploy:

1. `GET https://<worker>.workers.dev/healthz` returns `{ ok: true }`.
2. Set `REALTIME_SECRET`, `INTERNAL_SECRET`, `REALTIME_URL` in the Pages
   project settings (Production), with the same secret values.
3. Check `ALLOWED_ORIGINS` in `wrangler.toml` covers the PWA origin
   (add any custom domain). Native apps send no Origin and rely on the
   token alone.
4. Optional later: attach a custom domain/route. `workers.dev` is fine
   to start; a route on a zone also works and changes nothing in code.

Local development: copy `.dev.vars.example` to `.dev.vars`, fill in
throwaway values, `npx wrangler dev`. `.dev.vars` is gitignored.

## Tests

```sh
node --test
```

41 tests, no dependencies: token mint/verify/expiry/tamper, room and
broadcast validation, hub connect/broadcast/dedupe/sequence/expiry/kick
against a real SQLite database via `node:sqlite`, Worker routing and
auth transports, and the client hidden-close contract. They do not prove
the live Cloudflare behaviour; that needs a deploy plus a real browser
and phone test.

## Blockers before this is live

1. Not deployed. Needs Zenas's go-ahead, then Option A or B above.
2. Secrets do not exist yet. `REALTIME_SECRET` and `INTERNAL_SECRET`
   must be generated and set on both this Worker and Pages. Values must
   never be committed or pasted in chat.
3. Pages is not wired: no `/api/realtime/token` endpoint, no broadcast
   calls after writes, `src/token.js` not copied into the Pages worker.
4. Clients are not wired: PWA and mobile still poll `/api/realtime`.
   The hidden-close contract in `client/realtime-client.js` must be
   implemented in both, and polling removed only after live proof.
5. No live proof yet: hibernation, reconnect, hidden-close and quota
   behaviour must be verified in a real browser and on a real phone
   after deploy, including console/log checks.
6. Known limits, accepted for now: one global hub shard (school sharding
   is supported when needed); token rooms can be stale until expiry or
   kick; expired sockets are closed on next broadcast, not by a timer;
   a lost broadcast is covered by connect catch-up, not by replay.

<!-- Cloudflare Git build trigger: 2027-01-02 12:43:06 WAT -->
