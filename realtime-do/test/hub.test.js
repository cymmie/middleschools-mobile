import assert from "node:assert/strict";
import test from "node:test";

import { CLOSE_AUTH, CLOSE_REVOKED, CLOSE_TOO_MANY_SOCKETS, RealtimeHub } from "../src/hub.js";
import { validateBroadcast } from "../src/rooms.js";
import { FakeCtx, makePairFactory } from "./helpers.js";

function makeHub(env = {}) {
  const ctx = new FakeCtx();
  const { factory, pairs } = makePairFactory();
  const hub = new RealtimeHub(ctx, {
    __pairFactory: factory,
    __upgradeResponse: (client, headers) => ({ status: 101, client, headers }),
    ...env,
  });
  return { hub, ctx, pairs };
}

function connect(hub, pairs, { sub, rooms, exp }) {
  const before = pairs.length;
  const response = hub.handleConnect(
    new Request("https://hub.internal/connect", {
      headers: {
        upgrade: "websocket",
        "x-ms-user": sub,
        "x-ms-rooms": JSON.stringify(rooms),
        "x-ms-exp": String(exp),
      },
    }),
  );
  assert.equal(response.status, 101);
  assert.equal(pairs.length, before + 1);
  return pairs[pairs.length - 1][1]; // server socket
}

const FUTURE_EXP = Math.floor(Date.now() / 1000) + 600;

test("connect accepts via hibernation API, tags user room, stores attachment, sends hello", () => {
  const { hub, ctx, pairs } = makeHub();
  const server = connect(hub, pairs, {
    sub: "u1",
    rooms: ["user:u1", "school:s1", "class:s1:sss2"],
    exp: FUTURE_EXP,
  });
  assert.deepEqual(server.tags, ["user:u1"]);
  const att = server.deserializeAttachment();
  assert.equal(att.sub, "u1");
  assert.deepEqual(att.rooms, ["user:u1", "school:s1", "class:s1:sss2"]);
  assert.equal(att.exp, FUTURE_EXP);
  assert.equal(ctx.getWebSockets("user:u1").length, 1);
  assert.equal(server.sent.length, 1);
  assert.equal(server.sent[0].type, "hello");
  assert.equal(server.sent[0].catchup, "pages-delta");
  assert.equal(server.sent[0].socketId, att.socketId);
});

test("broadcast to a school room reaches members only, domains only", () => {
  const { hub, pairs } = makeHub();
  const a = connect(hub, pairs, { sub: "u1", rooms: ["user:u1", "school:s1"], exp: FUTURE_EXP });
  const b = connect(hub, pairs, { sub: "u2", rooms: ["user:u2", "school:s2"], exp: FUTURE_EXP });
  const result = hub.broadcast(
    validateBroadcast({ rooms: ["school:s1"], domains: ["posts"], cursor: 777, eventId: "evt-1" }),
  );
  assert.equal(result.delivered, 1);
  assert.equal(result.deduped, false);
  assert.equal(a.sent.length, 2);
  const changed = a.sent[1];
  assert.equal(changed.type, "changed");
  assert.deepEqual(changed.domains, ["posts"]);
  assert.deepEqual(changed.rooms, ["school:s1"]);
  assert.equal(changed.cursor, 777);
  assert.equal(b.sent.length, 1); // hello only
});

test("broadcast to a user room uses the tag path and excludes the sender", () => {
  const { hub, pairs } = makeHub();
  const sender = connect(hub, pairs, { sub: "u1", rooms: ["user:u1", "dm:d1"], exp: FUTURE_EXP });
  const peer = connect(hub, pairs, { sub: "u2", rooms: ["user:u2", "dm:d1"], exp: FUTURE_EXP });
  const result = hub.broadcast(
    validateBroadcast({ rooms: ["dm:d1", "user:u2"], domains: ["messages", "chats"], excludeUserId: "u1" }),
  );
  assert.equal(result.delivered, 1);
  assert.equal(sender.sent.length, 1);
  assert.equal(peer.sent.length, 2);
  assert.deepEqual(peer.sent[1].rooms, ["user:u2", "dm:d1"]);
});

test("retried broadcast with the same eventId is deduped in SQLite", () => {
  const { hub, pairs } = makeHub();
  const a = connect(hub, pairs, { sub: "u1", rooms: ["user:u1"], exp: FUTURE_EXP });
  const payload = validateBroadcast({ rooms: ["user:u1"], domains: ["notifications"], eventId: "evt-dup" });
  assert.equal(hub.broadcast(payload).delivered, 1);
  const retry = hub.broadcast(payload);
  assert.equal(retry.delivered, 0);
  assert.equal(retry.deduped, true);
  assert.equal(a.sent.length, 2); // hello + one changed
});

test("room sequence numbers increase monotonically and persist in SQLite", () => {
  const { hub, ctx, pairs } = makeHub();
  connect(hub, pairs, { sub: "u1", rooms: ["user:u1", "school:s1"], exp: FUTURE_EXP });
  const first = hub.broadcast(validateBroadcast({ rooms: ["school:s1"], domains: ["posts"] }));
  const second = hub.broadcast(validateBroadcast({ rooms: ["school:s1"], domains: ["posts"] }));
  assert.equal(second.seq, first.seq + 1);
  // A fresh hub instance over the same storage (post-hibernation wake)
  // continues the sequence instead of restarting it.
  const woken = new RealtimeHub(ctx, {});
  const third = woken.broadcast(validateBroadcast({ rooms: ["school:s1"], domains: ["posts"] }));
  assert.equal(third.seq, second.seq + 1);
});

test("expired sockets are closed on broadcast, not notified", () => {
  const { hub, pairs } = makeHub();
  const stale = connect(hub, pairs, {
    sub: "u1",
    rooms: ["user:u1", "school:s1"],
    exp: Math.floor(Date.now() / 1000) - 5,
  });
  const result = hub.broadcast(validateBroadcast({ rooms: ["school:s1"], domains: ["posts"] }));
  assert.equal(result.delivered, 0);
  assert.equal(stale.closedWith.code, CLOSE_AUTH);
  assert.equal(stale.sent.length, 1); // hello only
});

test("socket cap per user closes the oldest connection", () => {
  const { hub, ctx, pairs } = makeHub({ MAX_SOCKETS_PER_USER: "2" });
  const first = connect(hub, pairs, { sub: "u1", rooms: ["user:u1"], exp: FUTURE_EXP });
  connect(hub, pairs, { sub: "u1", rooms: ["user:u1"], exp: FUTURE_EXP });
  connect(hub, pairs, { sub: "u1", rooms: ["user:u1"], exp: FUTURE_EXP });
  assert.equal(first.closedWith.code, CLOSE_TOO_MANY_SOCKETS);
  assert.equal(ctx.getWebSockets("user:u1").length, 2);
});

test("kick closes every socket for the user", () => {
  const { hub, pairs } = makeHub();
  const a = connect(hub, pairs, { sub: "u1", rooms: ["user:u1"], exp: FUTURE_EXP });
  const b = connect(hub, pairs, { sub: "u1", rooms: ["user:u1"], exp: FUTURE_EXP });
  const other = connect(hub, pairs, { sub: "u2", rooms: ["user:u2"], exp: FUTURE_EXP });
  assert.equal(hub.kick("u1"), 2);
  assert.equal(a.closedWith.code, CLOSE_REVOKED);
  assert.equal(b.closedWith.code, CLOSE_REVOKED);
  assert.equal(other.closedWith, null);
});

test("client messages: bye closes, ping and garbage are ignored, binary closes", () => {
  const { hub, pairs } = makeHub();
  const a = connect(hub, pairs, { sub: "u1", rooms: ["user:u1"], exp: FUTURE_EXP });
  hub.webSocketMessage(a, JSON.stringify({ type: "ping" }));
  hub.webSocketMessage(a, "not json");
  assert.equal(a.closedWith, null);
  assert.equal(a.sent.length, 1); // no pong, no reply traffic
  hub.webSocketMessage(a, JSON.stringify({ type: "bye" }));
  assert.equal(a.closedWith.code, 1000);

  const b = connect(hub, pairs, { sub: "u2", rooms: ["user:u2"], exp: FUTURE_EXP });
  hub.webSocketMessage(b, new ArrayBuffer(4));
  assert.equal(b.closedWith.code, 1003);
});

test("broadcast with no matching sockets still records the event", () => {
  const { hub } = makeHub();
  const payload = validateBroadcast({ rooms: ["school:empty"], domains: ["posts"], eventId: "evt-empty" });
  assert.equal(hub.broadcast(payload).delivered, 0);
  assert.equal(hub.broadcast(payload).deduped, true);
});
