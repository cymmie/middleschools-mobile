import assert from "node:assert/strict";
import test from "node:test";

import { mintToken, secretsEqual, tokenFromHeaders, verifyToken } from "../src/token.js";

const SECRET = "test-secret-that-is-long-enough";
const NOW = 1_800_000_000;

test("mint and verify round-trip with rooms and shard", async () => {
  const token = await mintToken(SECRET, {
    sub: "user-1",
    rooms: ["user:user-1", "school:school-9", "class:school-9:sss2", "group:g1", "dm:d1"],
    shard: "school-9",
    ttlSeconds: 600,
    nowSeconds: NOW,
  });
  const claims = await verifyToken(SECRET, token, { nowSeconds: NOW + 10 });
  assert.equal(claims.sub, "user-1");
  assert.equal(claims.shard, "school-9");
  assert.equal(claims.exp, NOW + 600);
  assert.deepEqual(claims.rooms, ["user:user-1", "school:school-9", "class:school-9:sss2", "group:g1", "dm:d1"]);
});

test("default shard is global", async () => {
  const token = await mintToken(SECRET, { sub: "u2", rooms: ["user:u2"], nowSeconds: NOW });
  const claims = await verifyToken(SECRET, token, { nowSeconds: NOW });
  assert.equal(claims.shard, "global");
});

test("expired token is rejected", async () => {
  const token = await mintToken(SECRET, { sub: "u2", rooms: ["user:u2"], ttlSeconds: 60, nowSeconds: NOW });
  await assert.rejects(verifyToken(SECRET, token, { nowSeconds: NOW + 61 }), (err) => err.code === "expired");
});

test("tampered payload is rejected", async () => {
  const token = await mintToken(SECRET, { sub: "u2", rooms: ["user:u2"], nowSeconds: NOW });
  const [version, , signature] = token.split(".");
  const forgedPayload = Buffer.from(
    JSON.stringify({ sub: "admin", rooms: ["user:admin", "school:school-9"], iat: NOW, exp: NOW + 600 }),
  ).toString("base64url");
  await assert.rejects(
    verifyToken(SECRET, `${version}.${forgedPayload}.${signature}`, { nowSeconds: NOW }),
    (err) => err.code === "bad_signature",
  );
});

test("wrong secret is rejected", async () => {
  const token = await mintToken(SECRET, { sub: "u2", rooms: ["user:u2"], nowSeconds: NOW });
  await assert.rejects(
    verifyToken("another-secret-that-is-long-enough", token, { nowSeconds: NOW }),
    (err) => err.code === "bad_signature",
  );
});

test("mint refuses rooms without the user's own room", async () => {
  await assert.rejects(
    mintToken(SECRET, { sub: "u2", rooms: ["school:school-9"], nowSeconds: NOW }),
    /user:<sub>/,
  );
});

test("mint refuses over-long lifetimes", async () => {
  await assert.rejects(
    mintToken(SECRET, { sub: "u2", rooms: ["user:u2"], ttlSeconds: 86400, nowSeconds: NOW }),
    /ttlSeconds/,
  );
});

test("short secret is refused", async () => {
  await assert.rejects(mintToken("short", { sub: "u2", rooms: ["user:u2"], nowSeconds: NOW }), /REALTIME_SECRET/);
});

test("token extraction: authorization, header, subprotocol", () => {
  assert.deepEqual(tokenFromHeaders(new Headers({ authorization: "Bearer abc.def.ghi" })), {
    token: "abc.def.ghi",
    via: "authorization",
  });
  assert.deepEqual(tokenFromHeaders(new Headers({ "x-realtime-token": "abc.def.ghi" })), {
    token: "abc.def.ghi",
    via: "header",
  });
  assert.deepEqual(
    tokenFromHeaders(new Headers({ "sec-websocket-protocol": "ms-realtime-v1, token.abc.def.ghi" })),
    { token: "abc.def.ghi", via: "subprotocol" },
  );
  assert.deepEqual(tokenFromHeaders(new Headers()), { token: null, via: null });
});

test("secretsEqual", async () => {
  assert.equal(await secretsEqual("alpha-secret", "alpha-secret"), true);
  assert.equal(await secretsEqual("alpha-secret", "alpha-secreu"), false);
  assert.equal(await secretsEqual("", "alpha-secret"), false);
  assert.equal(await secretsEqual("alpha-secret", ""), false);
});
