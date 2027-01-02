import assert from "node:assert/strict";
import test from "node:test";

import worker from "../src/index.js";
import { RealtimeHub } from "../src/hub.js";
import { mintToken } from "../src/token.js";
import { FakeCtx, makePairFactory } from "./helpers.js";

const REALTIME_SECRET = "realtime-secret-long-enough-for-tests";
const INTERNAL_SECRET = "internal-secret-long-enough-for-tests";

function makeEnv() {
  const ctx = new FakeCtx();
  const { factory, pairs } = makePairFactory();
  const hub = new RealtimeHub(ctx, {
    __pairFactory: factory,
    __upgradeResponse: (client, headers) => ({ status: 101, client, headers }),
  });
  const env = {
    REALTIME_SECRET,
    INTERNAL_SECRET,
    ALLOWED_ORIGINS: "https://middleschools.pages.dev",
    REALTIME_HUB: {
      idFromName: (name) => name,
      get: () => ({ fetch: (request, init) => hub.fetch(new Request(request, init)) }),
    },
  };
  return { env, hub, ctx, pairs };
}

async function userToken(sub = "u1", rooms = ["user:u1", "school:s1"]) {
  return mintToken(REALTIME_SECRET, { sub, rooms });
}

test("healthz does not need auth or a Durable Object", async () => {
  const { env } = makeEnv();
  const response = await worker.fetch(new Request("https://rt.example/healthz"), env);
  assert.equal(response.status, 200);
  assert.equal((await response.json()).ok, true);
});

test("unknown route is 404", async () => {
  const { env } = makeEnv();
  const response = await worker.fetch(new Request("https://rt.example/nope"), env);
  assert.equal(response.status, 404);
});

test("ws connect with Authorization bearer token", async () => {
  const { env, pairs } = makeEnv();
  const token = await userToken();
  const response = await worker.fetch(
    new Request("https://rt.example/ws", {
      headers: { upgrade: "websocket", authorization: `Bearer ${token}` },
    }),
    env,
  );
  assert.equal(response.status, 101);
  assert.equal(pairs[0][1].sent[0].type, "hello");
});

test("ws connect with subprotocol token echoes only the fixed protocol", async () => {
  const { env } = makeEnv();
  const token = await userToken();
  const response = await worker.fetch(
    new Request("https://rt.example/ws", {
      headers: {
        upgrade: "websocket",
        origin: "https://middleschools.pages.dev",
        "sec-websocket-protocol": `ms-realtime-v1, token.${token}`,
      },
    }),
    env,
  );
  assert.equal(response.status, 101);
  assert.equal(response.headers["Sec-WebSocket-Protocol"], "ms-realtime-v1");
});

test("token in the query string is refused", async () => {
  const { env } = makeEnv();
  const token = await userToken();
  const response = await worker.fetch(
    new Request(`https://rt.example/ws?token=${token}`, { headers: { upgrade: "websocket" } }),
    env,
  );
  assert.equal(response.status, 400);
});

test("missing and invalid tokens are 401, wrong origin is 403", async () => {
  const { env } = makeEnv();
  const missing = await worker.fetch(
    new Request("https://rt.example/ws", { headers: { upgrade: "websocket" } }),
    env,
  );
  assert.equal(missing.status, 401);

  const invalid = await worker.fetch(
    new Request("https://rt.example/ws", {
      headers: { upgrade: "websocket", authorization: "Bearer v1.invalid.invalid" },
    }),
    env,
  );
  assert.equal(invalid.status, 401);

  const token = await userToken();
  const wrongOrigin = await worker.fetch(
    new Request("https://rt.example/ws", {
      headers: {
        upgrade: "websocket",
        origin: "https://evil.example",
        "sec-websocket-protocol": `ms-realtime-v1, token.${token}`,
      },
    }),
    env,
  );
  assert.equal(wrongOrigin.status, 403);
});

test("broadcast requires the internal secret and delivers changed domains", async () => {
  const { env, pairs } = makeEnv();
  const token = await userToken();
  await worker.fetch(
    new Request("https://rt.example/ws", {
      headers: { upgrade: "websocket", authorization: `Bearer ${token}` },
    }),
    env,
  );
  const server = pairs[0][1];

  const unauthorised = await worker.fetch(
    new Request("https://rt.example/internal/broadcast", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ rooms: ["school:s1"], domains: ["posts"] }),
    }),
    env,
  );
  assert.equal(unauthorised.status, 401);
  assert.equal(server.sent.length, 1);

  const authorised = await worker.fetch(
    new Request("https://rt.example/internal/broadcast", {
      method: "POST",
      headers: { "content-type": "application/json", "x-internal-secret": INTERNAL_SECRET },
      body: JSON.stringify({ rooms: ["school:s1"], domains: ["posts", "stories"], cursor: 42, eventId: "evt-w1" }),
    }),
    env,
  );
  assert.equal(authorised.status, 200);
  const body = await authorised.json();
  assert.equal(body.delivered, 1);
  assert.equal(server.sent.length, 2);
  assert.deepEqual(server.sent[1].domains, ["posts", "stories"]);
  assert.equal(server.sent[1].cursor, 42);
});

test("broadcast validation errors are 400 with a safe message", async () => {
  const { env } = makeEnv();
  const response = await worker.fetch(
    new Request("https://rt.example/internal/broadcast", {
      method: "POST",
      headers: { "content-type": "application/json", "x-internal-secret": INTERNAL_SECRET },
      body: JSON.stringify({ rooms: ["admin:all"], domains: ["posts"] }),
    }),
    env,
  );
  assert.equal(response.status, 400);
  assert.match((await response.json()).error, /invalid room/);
});

test("kick requires the internal secret and closes the user's sockets", async () => {
  const { env, pairs } = makeEnv();
  const token = await userToken();
  await worker.fetch(
    new Request("https://rt.example/ws", {
      headers: { upgrade: "websocket", authorization: `Bearer ${token}` },
    }),
    env,
  );
  const response = await worker.fetch(
    new Request("https://rt.example/internal/kick", {
      method: "POST",
      headers: { "content-type": "application/json", "x-internal-secret": INTERNAL_SECRET },
      body: JSON.stringify({ userId: "u1" }),
    }),
    env,
  );
  assert.equal(response.status, 200);
  assert.equal((await response.json()).closed, 1);
  assert.equal(pairs[0][1].closedWith.code, 4410);
});
