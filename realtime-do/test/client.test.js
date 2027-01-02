import assert from "node:assert/strict";
import test from "node:test";

import { RealtimeClient } from "../client/realtime-client.js";

class FakeDocument {
  constructor() {
    this.visibilityState = "visible";
    this.listeners = new Map();
  }
  addEventListener(name, fn) {
    this.listeners.set(name, fn);
  }
  removeEventListener(name) {
    this.listeners.delete(name);
  }
  setVisibility(state) {
    this.visibilityState = state;
    this.listeners.get("visibilitychange")?.();
  }
}

class FakeWebSocket {
  static instances = [];
  constructor(url, protocols) {
    this.url = url;
    this.protocols = protocols;
    this.readyState = 0;
    this.closedWith = null;
    FakeWebSocket.instances.push(this);
  }
  close(code, reason) {
    this.readyState = 3;
    this.closedWith = { code, reason };
  }
  serverHello(exp) {
    this.readyState = 1;
    this.onmessage({
      data: JSON.stringify({ type: "hello", socketId: "sock-1", rooms: ["user:u1"], exp }),
    });
  }
  serverChanged(domains, cursor) {
    this.onmessage({ data: JSON.stringify({ type: "changed", domains, cursor }) });
  }
}

const tick = () => new Promise((resolve) => setImmediate(resolve));

function makeClient(documentImpl) {
  const calls = { catchup: 0, changed: [], tokens: 0 };
  const client = new RealtimeClient({
    url: "wss://rt.example/ws",
    getToken: async () => {
      calls.tokens++;
      return { token: "v1.payload.signature", exp: Math.floor(Date.now() / 1000) + 600 };
    },
    onCatchup: async () => {
      calls.catchup++;
    },
    onChanged: async (domains, cursor) => {
      calls.changed.push({ domains, cursor });
    },
    documentImpl,
    windowImpl: null,
    WebSocketImpl: FakeWebSocket,
  });
  return { client, calls };
}

test("visible: connects with subprotocol token, hello triggers catch-up, changed forwards domains", async () => {
  FakeWebSocket.instances = [];
  const doc = new FakeDocument();
  const { client, calls } = makeClient(doc);
  client.start();
  await tick();
  assert.equal(FakeWebSocket.instances.length, 1);
  assert.deepEqual(FakeWebSocket.instances[0].protocols, ["ms-realtime-v1", "token.v1.payload.signature"]);
  FakeWebSocket.instances[0].serverHello(Math.floor(Date.now() / 1000) + 600);
  await tick();
  assert.equal(calls.catchup, 1);
  assert.equal(client.socketId, "sock-1");
  FakeWebSocket.instances[0].serverChanged(["messages"], 99);
  await tick();
  assert.deepEqual(calls.changed, [{ domains: ["messages"], cursor: 99 }]);
  client.stop();
});

test("hidden: socket closes and nothing reconnects until visible again", async () => {
  FakeWebSocket.instances = [];
  const doc = new FakeDocument();
  const { client, calls } = makeClient(doc);
  client.start();
  await tick();
  const first = FakeWebSocket.instances[0];
  first.serverHello(Math.floor(Date.now() / 1000) + 600);
  await tick();

  doc.setVisibility("hidden");
  assert.equal(first.closedWith.reason, "hidden");
  assert.equal(client.socket, null);
  assert.equal(client.reconnectTimer, null);
  assert.equal(client.refreshTimer, null);
  await tick();
  assert.equal(FakeWebSocket.instances.length, 1); // no reconnect while hidden

  doc.setVisibility("visible");
  await tick();
  assert.equal(FakeWebSocket.instances.length, 2); // fresh socket, fresh token
  assert.equal(calls.tokens, 2);
  FakeWebSocket.instances[1].serverHello(Math.floor(Date.now() / 1000) + 600);
  await tick();
  assert.equal(calls.catchup, 2); // catch-up on every connect
  client.stop();
});

test("started while hidden: no socket until first visible", async () => {
  FakeWebSocket.instances = [];
  const doc = new FakeDocument();
  doc.visibilityState = "hidden";
  const { client } = makeClient(doc);
  client.start();
  await tick();
  assert.equal(FakeWebSocket.instances.length, 0);
  doc.setVisibility("visible");
  await tick();
  assert.equal(FakeWebSocket.instances.length, 1);
  client.stop();
});
