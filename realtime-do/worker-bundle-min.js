const ROOM_KINDS = new Set(["user", "school", "class", "group", "dm"]);
const MAX_ROOMS_PER_TOKEN = 128;
const MAX_ROOMS_PER_BROADCAST = 128;
const MAX_DOMAINS_PER_BROADCAST = 16;
const MAX_SHARDS_PER_BROADCAST = 16;
const ROOM_ID_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/;
const DOMAIN_PATTERN = /^[a-z][a-z0-9_-]{0,31}$/;
const SHARD_PATTERN = /^[a-z0-9][a-z0-9_-]{0,63}$/;
const EVENT_ID_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/;
function isValidRoom(room) {
  if (typeof room !== "string" || room.length > 160) return false;
  const sep = room.indexOf(":");
  if (sep <= 0) return false;
  const kind = room.slice(0, sep);
  const id = room.slice(sep + 1);
  if (!ROOM_KINDS.has(kind)) return false;
  if (!ROOM_ID_PATTERN.test(id)) return false;
  if (id.endsWith(":") || id.includes("::")) return false;
  return true;
}
function validateRooms(rooms, { max = MAX_ROOMS_PER_TOKEN } = {}) {
  if (!Array.isArray(rooms) || rooms.length === 0) throw new Error("rooms must be a non-empty array");
  if (rooms.length > max) throw new Error(`rooms must contain at most ${max} entries`);
  const seen = new Set();
  for (const room of rooms) {
    if (!isValidRoom(room)) throw new Error(`invalid room name: ${String(room).slice(0, 64)}`);
    seen.add(room);
  }
  return [...seen];
}
function validateDomains(domains) {
  if (!Array.isArray(domains) || domains.length === 0) throw new Error("domains must be a non-empty array");
  if (domains.length > MAX_DOMAINS_PER_BROADCAST) {
    throw new Error(`domains must contain at most ${MAX_DOMAINS_PER_BROADCAST} entries`);
  }
  const seen = new Set();
  for (const domain of domains) {
    if (typeof domain !== "string" || !DOMAIN_PATTERN.test(domain)) {
      throw new Error(`invalid domain name: ${String(domain).slice(0, 64)}`);
    }
    seen.add(domain);
  }
  return [...seen];
}
function validateShard(shard) {
  if (typeof shard !== "string" || !SHARD_PATTERN.test(shard)) throw new Error("invalid shard name");
  return shard;
}
function validateShards(body) {
  let shards;
  if (Array.isArray(body.shards)) shards = body.shards;
  else if (body.shard !== undefined) shards = [body.shard];
  else shards = ["global"];
  if (shards.length === 0 || shards.length > MAX_SHARDS_PER_BROADCAST) {
    throw new Error(`shards must contain between 1 and ${MAX_SHARDS_PER_BROADCAST} entries`);
  }
  return [...new Set(shards.map(validateShard))];
}
function validateBroadcast(body) {
  if (!body || typeof body !== "object" || Array.isArray(body)) throw new Error("body must be a JSON object");
  const rooms = validateRooms(body.rooms, { max: MAX_ROOMS_PER_BROADCAST });
  const domains = validateDomains(body.domains);
  const shards = validateShards(body);
  let cursor = null;
  if (body.cursor !== undefined && body.cursor !== null) {
    if (typeof body.cursor === "number" && Number.isFinite(body.cursor)) cursor = body.cursor;
    else if (typeof body.cursor === "string" && body.cursor.length <= 256) cursor = body.cursor;
    else throw new Error("cursor must be a number or a short string");
  }
  let eventId = null;
  if (body.eventId !== undefined && body.eventId !== null) {
    if (typeof body.eventId !== "string" || !EVENT_ID_PATTERN.test(body.eventId)) {
      throw new Error("eventId is invalid");
    }
    eventId = body.eventId;
  }
  let excludeUserId = null;
  if (body.excludeUserId !== undefined && body.excludeUserId !== null) {
    if (typeof body.excludeUserId !== "string" || body.excludeUserId.length === 0 || body.excludeUserId.length > 128) {
      throw new Error("excludeUserId is invalid");
    }
    excludeUserId = body.excludeUserId;
  }
  let excludeSocketId = null;
  if (body.excludeSocketId !== undefined && body.excludeSocketId !== null) {
    if (typeof body.excludeSocketId !== "string" || body.excludeSocketId.length > 128) {
      throw new Error("excludeSocketId is invalid");
    }
    excludeSocketId = body.excludeSocketId;
  }
  return { rooms, domains, shards, cursor, eventId, excludeUserId, excludeSocketId };
}
function validateKick(body) {
  if (!body || typeof body !== "object" || Array.isArray(body)) throw new Error("body must be a JSON object");
  if (typeof body.userId !== "string" || body.userId.length === 0 || body.userId.length > 128) {
    throw new Error("userId is required");
  }
  return { userId: body.userId, shards: validateShards(body) };
}
function matchedRooms(socketRooms, broadcastRoomSet) {
  const matched = [];
  for (const room of socketRooms) {
    if (broadcastRoomSet.has(room)) matched.push(room);
  }
  return matched;
}
const TOKEN_VERSION = "v1";
const MAX_TOKEN_LIFETIME_SECONDS = 3600;
const DEFAULT_TOKEN_TTL_SECONDS = 600;
const encoder = new TextEncoder();
const decoder = new TextDecoder();
function base64UrlEncode(bytes) {
  let binary = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
function base64UrlDecode(text) {
  if (!/^[A-Za-z0-9_-]+$/.test(text)) throw new Error("invalid base64url");
  const padded = text.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(text.length / 4) * 4, "=");
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}
async function hmacKey(secret) {
  if (typeof secret !== "string" || secret.length < 16) {
    throw new Error("REALTIME_SECRET must be set and at least 16 characters");
  }
  return crypto.subtle.importKey(
    "raw",
    encoder.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign", "verify"],
  );
}
async function mintToken(secret, { sub, rooms, shard, ttlSeconds = DEFAULT_TOKEN_TTL_SECONDS, nowSeconds } = {}) {
  const now = nowSeconds ?? Math.floor(Date.now() / 1000);
  if (typeof sub !== "string" || sub.length === 0 || sub.length > 128) throw new Error("sub is required");
  const cleanRooms = validateRooms(rooms);
  if (!cleanRooms.includes(`user:${sub}`)) {
    throw new Error("rooms must include the user's own user:<sub> room");
  }
  if (!Number.isInteger(ttlSeconds) || ttlSeconds < 30 || ttlSeconds > MAX_TOKEN_LIFETIME_SECONDS) {
    throw new Error(`ttlSeconds must be between 30 and ${MAX_TOKEN_LIFETIME_SECONDS}`);
  }
  const payload = { sub, rooms: cleanRooms, iat: now, exp: now + ttlSeconds };
  if (shard !== undefined) payload.shard = validateShard(shard);
  const body = `${TOKEN_VERSION}.${base64UrlEncode(encoder.encode(JSON.stringify(payload)))}`;
  const signature = await crypto.subtle.sign("HMAC", await hmacKey(secret), encoder.encode(body));
  return `${body}.${base64UrlEncode(new Uint8Array(signature))}`;
}
async function verifyToken(secret, token, { nowSeconds } = {}) {
  const fail = (code, message) => Object.assign(new Error(message), { code });
  if (typeof token !== "string" || token.length === 0 || token.length > 8192) {
    throw fail("malformed", "token missing or too large");
  }
  const parts = token.split(".");
  if (parts.length !== 3 || parts[0] !== TOKEN_VERSION) throw fail("malformed", "token format not recognised");
  const body = `${parts[0]}.${parts[1]}`;
  let signature;
  let payload;
  try {
    signature = base64UrlDecode(parts[2]);
    payload = JSON.parse(decoder.decode(base64UrlDecode(parts[1])));
  } catch {
    throw fail("malformed", "token is not decodable");
  }
  const ok = await crypto.subtle.verify("HMAC", await hmacKey(secret), signature, encoder.encode(body));
  if (!ok) throw fail("bad_signature", "token signature does not verify");
  const now = nowSeconds ?? Math.floor(Date.now() / 1000);
  if (!payload || typeof payload !== "object") throw fail("invalid_claims", "payload is not an object");
  const { sub, rooms, iat, exp, shard } = payload;
  if (typeof sub !== "string" || sub.length === 0 || sub.length > 128) throw fail("invalid_claims", "sub is invalid");
  if (!Number.isInteger(exp)) throw fail("invalid_claims", "exp is required");
  if (exp <= now) throw fail("expired", "token has expired");
  if (exp - now > MAX_TOKEN_LIFETIME_SECONDS) throw fail("invalid_claims", "token lifetime is too long");
  if (iat !== undefined && (!Number.isInteger(iat) || iat > now + 60 || exp - iat > MAX_TOKEN_LIFETIME_SECONDS)) {
    throw fail("invalid_claims", "iat is invalid");
  }
  let cleanRooms;
  try {
    cleanRooms = validateRooms(rooms);
    if (shard !== undefined) validateShard(shard);
  } catch (err) {
    throw fail("invalid_claims", err.message);
  }
  if (!cleanRooms.includes(`user:${sub}`)) throw fail("invalid_claims", "rooms must include user:<sub>");
  return { sub, rooms: cleanRooms, iat: iat ?? null, exp, shard: shard ?? "global" };
}
function tokenFromHeaders(headers) {
  const auth = headers.get("authorization");
  if (auth) {
    const match = /^Bearer\s+(.+)$/i.exec(auth.trim());
    if (match) return { token: match[1].trim(), via: "authorization" };
  }
  const headerToken = headers.get("x-realtime-token");
  if (headerToken) return { token: headerToken.trim(), via: "header" };
  const protocols = headers.get("sec-websocket-protocol");
  if (protocols) {
    for (const entry of protocols.split(",")) {
      const value = entry.trim();
      if (value.startsWith("token.")) return { token: value.slice("token.".length), via: "subprotocol" };
    }
  }
  return { token: null, via: null };
}
async function secretsEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length === 0 || b.length === 0) return false;
  const [da, db] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(a)),
    crypto.subtle.digest("SHA-256", encoder.encode(b)),
  ]);
  const va = new Uint8Array(da);
  const vb = new Uint8Array(db);
  let diff = 0;
  for (let i = 0; i < va.length; i++) diff |= va[i] ^ vb[i];
  return diff === 0;
}
const CLOSE_AUTH = 4401;
const CLOSE_TOO_MANY_SOCKETS = 4409;
const CLOSE_REVOKED = 4410;
const SEEN_EVENT_RETENTION_MS = 24 * 60 * 60 * 1000;
const MAX_CLIENT_MESSAGE_BYTES = 1024;
class SqlStore {
  constructor(sql) {
    this.sql = sql;
    this.sql.exec(
      `CREATE TABLE IF NOT EXISTS room_seq (
         room TEXT PRIMARY KEY,
         seq INTEGER NOT NULL,
         updated_at INTEGER NOT NULL
       );
       CREATE TABLE IF NOT EXISTS seen_events (
         event_id TEXT PRIMARY KEY,
         seen_at INTEGER NOT NULL
       );
       CREATE INDEX IF NOT EXISTS seen_events_seen_at ON seen_events (seen_at);`,
    );
  }
  nextSeq(room, nowMs) {
    const cursor = this.sql.exec(
      `INSERT INTO room_seq (room, seq, updated_at) VALUES (?, 1, ?)
       ON CONFLICT(room) DO UPDATE SET seq = seq + 1, updated_at = excluded.updated_at
       RETURNING seq`,
      room,
      nowMs,
    );
    const rows = cursor.toArray();
    return rows[0].seq;
  }
  claimEvent(eventId, nowMs) {
    const cursor = this.sql.exec(
      "INSERT OR IGNORE INTO seen_events (event_id, seen_at) VALUES (?, ?)",
      eventId,
      nowMs,
    );
    this.sql.exec(
      `DELETE FROM seen_events WHERE event_id IN (
         SELECT event_id FROM seen_events WHERE seen_at < ? LIMIT 100
       )`,
      nowMs - SEEN_EVENT_RETENTION_MS,
    );
    return cursor.rowsWritten > 0;
  }
}
function attachmentOf(ws) {
  try {
    return ws.deserializeAttachment() || null;
  } catch {
    return null;
  }
}
class RealtimeHub {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env || {};
    this.store = new SqlStore(ctx.storage.sql);
  }
  maxSocketsPerUser() {
    const value = Number.parseInt(this.env.MAX_SOCKETS_PER_USER, 10);
    return Number.isInteger(value) && value >= 1 && value <= 50 ? value : 5;
  }
  async fetch(request) {
    const url = new URL(request.url);
    if (url.pathname === "/connect") return this.handleConnect(request);
    if (url.pathname === "/broadcast" && request.method === "POST") {
      return Response.json(this.broadcast(await request.json()));
    }
    if (url.pathname === "/kick" && request.method === "POST") {
      const { userId } = await request.json();
      return Response.json({ closed: this.kick(userId) });
    }
    return new Response("not found", { status: 404 });
  }
  handleConnect(request) {
    if (request.headers.get("upgrade")?.toLowerCase() !== "websocket") {
      return new Response("expected websocket upgrade", { status: 426 });
    }
    const sub = request.headers.get("x-ms-user");
    const exp = Number.parseInt(request.headers.get("x-ms-exp"), 10);
    let rooms;
    try {
      rooms = JSON.parse(request.headers.get("x-ms-rooms") || "[]");
    } catch {
      return new Response("bad rooms", { status: 400 });
    }
    if (!sub || !Array.isArray(rooms) || rooms.length === 0 || !Number.isInteger(exp)) {
      return new Response("bad connect claims", { status: 400 });
    }
    const pair = this.env.__pairFactory ? this.env.__pairFactory() : new WebSocketPair();
    const client = pair[0];
    const server = pair[1];
    const existing = this.ctx.getWebSockets(`user:${sub}`);
    const excess = existing.length - (this.maxSocketsPerUser() - 1);
    for (let i = 0; i < excess; i++) {
      try {
        existing[i].close(CLOSE_TOO_MANY_SOCKETS, "replaced by a newer connection");
      } catch {
      }
    }
    const socketId = crypto.randomUUID();
    this.ctx.acceptWebSocket(server, [`user:${sub}`]);
    server.serializeAttachment({
      v: 1,
      sub,
      rooms,
      exp,
      socketId,
      connectedAt: Date.now(),
    });
    server.send(
      JSON.stringify({
        type: "hello",
        protocol: 1,
        socketId,
        rooms,
        exp,
        serverTime: Date.now(),
        catchup: "pages-delta",
      }),
    );
    const headers = {};
    if (request.headers.get("x-ms-subprotocol") === "1") {
      headers["Sec-WebSocket-Protocol"] = "ms-realtime-v1";
    }
    if (this.env.__upgradeResponse) return this.env.__upgradeResponse(client, headers);
    return new Response(null, { status: 101, webSocket: client, headers });
  }
  broadcast(payload) {
    const nowMs = Date.now();
    if (payload.eventId && !this.store.claimEvent(payload.eventId, nowMs)) {
      return { delivered: 0, deduped: true, seq: null };
    }
    const seq = this.store.nextSeq(payload.rooms[0], nowMs);
    const roomSet = new Set(payload.rooms);
    const candidates = new Map();
    let needsScan = false;
    for (const room of payload.rooms) {
      if (room.startsWith("user:")) {
        for (const ws of this.ctx.getWebSockets(room)) candidates.set(ws, true);
      } else {
        needsScan = true;
      }
    }
    if (needsScan) {
      for (const ws of this.ctx.getWebSockets()) candidates.set(ws, true);
    }
    let delivered = 0;
    for (const ws of candidates.keys()) {
      const att = attachmentOf(ws);
      if (!att) continue;
      if (payload.excludeUserId && att.sub === payload.excludeUserId) continue;
      if (payload.excludeSocketId && att.socketId === payload.excludeSocketId) continue;
      const matched = matchedRooms(att.rooms || [], roomSet);
      if (matched.length === 0) continue;
      if (att.exp * 1000 <= nowMs) {
        try {
          ws.close(CLOSE_AUTH, "token expired, reconnect with a fresh token");
        } catch {
        }
        continue;
      }
      try {
        ws.send(
          JSON.stringify({
            type: "changed",
            domains: payload.domains,
            rooms: matched,
            cursor: payload.cursor,
            seq,
            eventId: payload.eventId,
            at: nowMs,
          }),
        );
        delivered++;
      } catch {
      }
    }
    return { delivered, deduped: false, seq };
  }
  kick(userId) {
    let closed = 0;
    for (const ws of this.ctx.getWebSockets(`user:${userId}`)) {
      try {
        ws.close(CLOSE_REVOKED, "membership changed, reconnect with a fresh token");
        closed++;
      } catch {
      }
    }
    return closed;
  }
  webSocketMessage(ws, message) {
    if (typeof message !== "string") {
      try {
        ws.close(1003, "text messages only");
      } catch {
      }
      return;
    }
    if (message.length > MAX_CLIENT_MESSAGE_BYTES) {
      try {
        ws.close(1009, "message too large");
      } catch {
      }
      return;
    }
    let parsed;
    try {
      parsed = JSON.parse(message);
    } catch {
      return;
    }
    if (parsed && parsed.type === "bye") {
      try {
        ws.close(1000, "bye");
      } catch {
      }
    }
  }
  webSocketClose(ws, code, reason) {
    try {
      ws.close(code, reason);
    } catch {
    }
  }
  webSocketError() {
  }
}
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
  if (!origin) return true;
  return configured.includes(origin);
}
async function handleConnect(request, env) {
  if (request.headers.get("upgrade")?.toLowerCase() !== "websocket") {
    return json({ error: "expected websocket upgrade" }, 426);
  }
  const url = new URL(request.url);
  if (url.searchParams.has("token") || url.searchParams.has("access_token")) {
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
      console.error("realtime worker error", err && err.message);
      return json({ error: "internal error" }, 500);
    }
  },
};
export { RealtimeHub };
