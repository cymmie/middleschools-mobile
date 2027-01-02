// MiddleSchools realtime idle-sync Worker.
//
// Routes:
//   GET  /healthz              liveness, touches no Durable Object
//   GET  /ws                   WebSocket upgrade, signed token auth
//   POST /internal/broadcast   Pages only, X-Internal-Secret header
//   POST /internal/kick        Pages only, X-Internal-Secret header
//
// Secrets (Cloudflare secret bindings, never in this repo):
//   REALTIME_SECRET  HMAC key for client tokens. Pages holds the same
//                    value to mint tokens; this Worker only verifies.
//   INTERNAL_SECRET  shared secret for the /internal/* endpoints. Use a
//                    different value from REALTIME_SECRET.
//
// Vars:
//   ALLOWED_ORIGINS        optional comma list. When set, a browser Origin
//                          header must be in the list (native apps send no
//                          Origin and are admitted on token alone).
//   MAX_SOCKETS_PER_USER   optional, default 5.

import { RealtimeHub } from "./hub.js";
import { validateBroadcast, validateKick } from "./rooms.js";
import { secretsEqual, tokenFromHeaders, verifyToken } from "./token.js";

export { RealtimeHub };

const MAX_INTERNAL_BODY_BYTES = 16 * 1024;

function json(body, status = 200) {
  return Response.json(body, { status, headers: { "cache-control": "no-store" } });
}

function hubStub(env, shard) {
  return env.REALTIME_HUB.get(env.REALTIME_HUB.idFromName(shard));
}

async function readJsonBody(request) {
  const text = await request.text();
  if (text.length > MAX_INTERNAL_BODY_BYTES) throw new Error("body too large");
  try {
    return JSON.parse(text);
  } catch {
    throw new Error("body must be JSON");
  }
}

async function checkInternalSecret(request, env) {
  if (!env.INTERNAL_SECRET) return false;
  return secretsEqual(request.headers.get("x-internal-secret") || "", env.INTERNAL_SECRET);
}

function originAllowed(request, env) {
  const configured = (env.ALLOWED_ORIGINS || "").split(",").map((s) => s.trim()).filter(Boolean);
  if (configured.length === 0) return true;
  const origin = request.headers.get("origin");
  if (!origin) return true; // Native app: no Origin header, token decides.
  return configured.includes(origin);
}

async function handleConnect(request, env) {
  if (request.headers.get("upgrade")?.toLowerCase() !== "websocket") {
    return json({ error: "expected websocket upgrade" }, 426);
  }
  const url = new URL(request.url);
  if (url.searchParams.has("token") || url.searchParams.has("access_token")) {
    // Tokens in URLs end up in logs and history. Refuse loudly so a client
    // bug is found in testing, not in a log file.
    return json({ error: "token must be sent in a header or subprotocol, not the URL" }, 400);
  }
  if (!originAllowed(request, env)) return json({ error: "origin not allowed" }, 403);
  if (!env.REALTIME_SECRET) return json({ error: "realtime is not configured" }, 503);

  const { token, via } = tokenFromHeaders(request.headers);
  if (!token) return json({ error: "missing token" }, 401);
  let claims;
  try {
    claims = await verifyToken(env.REALTIME_SECRET, token);
  } catch (err) {
    return json({ error: "invalid token", code: err.code || "invalid" }, 401);
  }

  // Forward a fresh internal request. Client-supplied headers are not
  // passed through, so x-ms-* claims can only come from the verified token.
  const internal = new Request("https://hub.internal/connect", {
    headers: {
      upgrade: "websocket",
      "x-ms-user": claims.sub,
      "x-ms-rooms": JSON.stringify(claims.rooms),
      "x-ms-exp": String(claims.exp),
      "x-ms-subprotocol": via === "subprotocol" ? "1" : "0",
    },
  });
  return hubStub(env, claims.shard).fetch(internal);
}

async function handleBroadcast(request, env) {
  if (!(await checkInternalSecret(request, env))) return json({ error: "unauthorized" }, 401);
  let payload;
  try {
    payload = validateBroadcast(await readJsonBody(request));
  } catch (err) {
    return json({ error: err.message }, 400);
  }
  let delivered = 0;
  let deduped = false;
  const seqByShard = {};
  for (const shard of payload.shards) {
    const response = await hubStub(env, shard).fetch("https://hub.internal/broadcast", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(payload),
    });
    const result = await response.json();
    delivered += result.delivered || 0;
    deduped = deduped || Boolean(result.deduped);
    seqByShard[shard] = result.seq;
  }
  return json({ ok: true, delivered, deduped, seqByShard });
}

async function handleKick(request, env) {
  if (!(await checkInternalSecret(request, env))) return json({ error: "unauthorized" }, 401);
  let payload;
  try {
    payload = validateKick(await readJsonBody(request));
  } catch (err) {
    return json({ error: err.message }, 400);
  }
  let closed = 0;
  for (const shard of payload.shards) {
    const response = await hubStub(env, shard).fetch("https://hub.internal/kick", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ userId: payload.userId }),
    });
    closed += (await response.json()).closed || 0;
  }
  return json({ ok: true, closed });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    try {
      if (url.pathname === "/healthz" && request.method === "GET") {
        return json({ ok: true, service: "middleschools-realtime" });
      }
      if (url.pathname === "/ws" && request.method === "GET") return handleConnect(request, env);
      if (url.pathname === "/internal/broadcast" && request.method === "POST") {
        return handleBroadcast(request, env);
      }
      if (url.pathname === "/internal/kick" && request.method === "POST") return handleKick(request, env);
      return json({ error: "not found" }, 404);
    } catch (err) {
      // No internals in the response. Details go to Worker logs only.
      console.error("realtime worker error", err && err.message);
      return json({ error: "internal error" }, 500);
    }
  },
};
