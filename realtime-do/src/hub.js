// RealtimeHub: one Durable Object instance per shard (default shard is
// "global"; shard by school later if one hub ever gets hot).
//
// Idle contract, the whole point of this Worker:
//   - Sockets are accepted with ctx.acceptWebSocket() (Hibernation API),
//     never ws.accept(). When nothing is happening the object is evicted
//     from memory, the sockets stay open at the edge, and no duration is
//     billed. Idle costs nothing.
//   - No ping, no heartbeat, no setInterval/setTimeout, no alarms. Nothing
//     in this file wakes the object on a timer. It wakes only for a new
//     connection, a client message, a close, or an internal broadcast.
//   - Per-socket state lives in serializeAttachment() so it survives
//     hibernation. Class fields are treated as disposable caches.
//   - A broadcast sends only { type:"changed", domains, rooms, cursor }.
//     No message bodies, no names, no content. The client then delta
//     fetches the named domains from Pages with its own cursor. Catch-up
//     after time away is the same Pages delta fetch, run once on connect.
//
// Tags: acceptWebSocket allows at most 10 tags per socket, but a student
// can be in far more than 10 rooms, so sockets are tagged only with their
// user room ("user:<id>"). Broadcasts to user rooms use the tag fast path;
// broadcasts to school/class/group/dm rooms scan the shard's sockets and
// match against the rooms in each attachment. Sharding by school bounds
// that scan if the global shard ever grows large.
//
// SQLite (ctx.storage.sql) holds only two tiny tables:
//   room_seq    - monotonic sequence number per room (ordering/dedupe hint
//                 for clients; the real sync cursor belongs to Pages)
//   seen_events - broadcast event ids already delivered, so a retried
//                 broadcast from Pages does not notify twice

import { matchedRooms } from "./rooms.js";

export const CLOSE_AUTH = 4401;
export const CLOSE_TOO_MANY_SOCKETS = 4409;
export const CLOSE_REVOKED = 4410;

const SEEN_EVENT_RETENTION_MS = 24 * 60 * 60 * 1000;
const MAX_CLIENT_MESSAGE_BYTES = 1024;

export class SqlStore {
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

  // Atomically bump and return the sequence number for a room.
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

  // True the first time an event id is claimed, false on a retry.
  claimEvent(eventId, nowMs) {
    const cursor = this.sql.exec(
      "INSERT OR IGNORE INTO seen_events (event_id, seen_at) VALUES (?, ?)",
      eventId,
      nowMs,
    );
    // Opportunistic bounded prune, only on the broadcast path. No timer.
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

export class RealtimeHub {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env || {};
    this.store = new SqlStore(ctx.storage.sql);
  }

  maxSocketsPerUser() {
    const value = Number.parseInt(this.env.MAX_SOCKETS_PER_USER, 10);
    return Number.isInteger(value) && value >= 1 && value <= 50 ? value : 5;
  }

  // Internal routes only. The public Worker authenticates every request
  // before forwarding it here; a Durable Object is not directly reachable
  // from the internet.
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

    // Cap sockets per user (extra tabs / reconnect storms). Oldest first:
    // getWebSockets returns sockets in accept order, so close from the front
    // until there is room for this one.
    const existing = this.ctx.getWebSockets(`user:${sub}`);
    const excess = existing.length - (this.maxSocketsPerUser() - 1);
    for (let i = 0; i < excess; i++) {
      try {
        existing[i].close(CLOSE_TOO_MANY_SOCKETS, "replaced by a newer connection");
      } catch {
        // Already gone.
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
        // The client must now run one Pages delta catch-up with its stored
        // cursor. That, not this socket, is how missed changes are found.
        catchup: "pages-delta",
      }),
    );

    const headers = {};
    if (request.headers.get("x-ms-subprotocol") === "1") {
      // Echo only the fixed protocol name, never the token subprotocol.
      headers["Sec-WebSocket-Protocol"] = "ms-realtime-v1";
    }
    // __upgradeResponse is a Node test seam (Node has no 101 responses).
    // It is never set in production.
    if (this.env.__upgradeResponse) return this.env.__upgradeResponse(client, headers);
    return new Response(null, { status: 101, webSocket: client, headers });
  }

  // payload is the validated broadcast from rooms.validateBroadcast().
  broadcast(payload) {
    const nowMs = Date.now();
    if (payload.eventId && !this.store.claimEvent(payload.eventId, nowMs)) {
      return { delivered: 0, deduped: true, seq: null };
    }
    // One sequence bump per broadcast, recorded against the first room.
    // It is an ordering/dedupe hint only; clients advance their real
    // cursor from the Pages delta response, never from this number.
    const seq = this.store.nextSeq(payload.rooms[0], nowMs);
    const roomSet = new Set(payload.rooms);

    // Candidate sockets: tag fast path for user rooms, full shard scan
    // when any shared room (school/class/group/dm) is targeted.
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
        // Opportunistic expiry enforcement. There is no timer to close
        // expired sockets; the client contract refreshes before exp, and
        // a stale socket is closed here instead of being notified.
        try {
          ws.close(CLOSE_AUTH, "token expired, reconnect with a fresh token");
        } catch {
          // Already gone.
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
        // Socket died between listing and sending. The client's next
        // connect runs a Pages catch-up, so nothing is lost.
      }
    }
    return { delivered, deduped: false, seq };
  }

  // Close every socket for a user, e.g. after a ban, a school/class move,
  // or a group removal that must take effect before the token expires.
  kick(userId) {
    let closed = 0;
    for (const ws of this.ctx.getWebSockets(`user:${userId}`)) {
      try {
        ws.close(CLOSE_REVOKED, "membership changed, reconnect with a fresh token");
        closed++;
      } catch {
        // Already gone.
      }
    }
    return closed;
  }

  webSocketMessage(ws, message) {
    if (typeof message !== "string") {
      try {
        ws.close(1003, "text messages only");
      } catch {
        // Already gone.
      }
      return;
    }
    if (message.length > MAX_CLIENT_MESSAGE_BYTES) {
      try {
        ws.close(1009, "message too large");
      } catch {
        // Already gone.
      }
      return;
    }
    let parsed;
    try {
      parsed = JSON.parse(message);
    } catch {
      return; // Ignore garbage. No reply, no amplification.
    }
    if (parsed && parsed.type === "bye") {
      try {
        ws.close(1000, "bye");
      } catch {
        // Already gone.
      }
    }
    // Everything else, including any client "ping", is deliberately
    // ignored. Idle sockets send nothing and receive nothing.
  }

  webSocketClose(ws, code, reason) {
    try {
      ws.close(code, reason);
    } catch {
      // Already closed by the runtime.
    }
  }

  webSocketError() {
    // Nothing to clean up: per-socket state is in the attachment and dies
    // with the socket. The client reconnects and catch-up covers the gap.
  }
}
