import assert from "node:assert/strict";
import test from "node:test";

import { isValidRoom, matchedRooms, validateBroadcast, validateKick, validateRooms } from "../src/rooms.js";

test("valid room names for every kind", () => {
  for (const room of ["user:u1", "school:saki-1", "class:saki-1:sss2", "class:saki-1-sss2", "group:g_2", "dm:d.3"]) {
    assert.equal(isValidRoom(room), true, room);
  }
});

test("invalid room names", () => {
  for (const room of ["", "user", "user:", ":u1", "admin:u1", "user:u 1", "user:u/1", "class:a::b", "class:a:", 42, null]) {
    assert.equal(isValidRoom(room), false, String(room));
  }
});

test("validateRooms dedupes and enforces the cap", () => {
  assert.deepEqual(validateRooms(["user:u1", "user:u1", "school:s1"]), ["user:u1", "school:s1"]);
  assert.throws(() => validateRooms([]), /non-empty/);
  assert.throws(() => validateRooms(Array.from({ length: 129 }, (_, i) => `group:g${i}`)), /at most 128/);
});

test("validateBroadcast normalises a good payload", () => {
  const payload = validateBroadcast({
    rooms: ["school:s1", "school:s1", "user:u2"],
    domains: ["posts", "stories"],
    cursor: 12345,
    eventId: "post-99-created",
    excludeUserId: "u1",
  });
  assert.deepEqual(payload.rooms, ["school:s1", "user:u2"]);
  assert.deepEqual(payload.domains, ["posts", "stories"]);
  assert.deepEqual(payload.shards, ["global"]);
  assert.equal(payload.cursor, 12345);
  assert.equal(payload.eventId, "post-99-created");
  assert.equal(payload.excludeUserId, "u1");
  assert.equal(payload.excludeSocketId, null);
});

test("validateBroadcast rejects bad shapes", () => {
  assert.throws(() => validateBroadcast(null), /JSON object/);
  assert.throws(() => validateBroadcast({ rooms: ["nope"], domains: ["posts"] }), /invalid room/);
  assert.throws(() => validateBroadcast({ rooms: ["user:u1"], domains: [] }), /domains/);
  assert.throws(() => validateBroadcast({ rooms: ["user:u1"], domains: ["Posts!"] }), /invalid domain/);
  assert.throws(() => validateBroadcast({ rooms: ["user:u1"], domains: ["posts"], cursor: { x: 1 } }), /cursor/);
  assert.throws(() => validateBroadcast({ rooms: ["user:u1"], domains: ["posts"], eventId: "has space" }), /eventId/);
  assert.throws(() => validateBroadcast({ rooms: ["user:u1"], domains: ["posts"], shard: "Bad Shard" }), /shard/);
});

test("validateBroadcast accepts multiple shards", () => {
  const payload = validateBroadcast({ rooms: ["dm:d1"], domains: ["messages"], shards: ["school-1", "school-2"] });
  assert.deepEqual(payload.shards, ["school-1", "school-2"]);
});

test("validateKick", () => {
  assert.deepEqual(validateKick({ userId: "u1" }), { userId: "u1", shards: ["global"] });
  assert.throws(() => validateKick({}), /userId/);
});

test("matchedRooms returns only the intersection", () => {
  const set = new Set(["school:s1", "group:g9"]);
  assert.deepEqual(matchedRooms(["user:u1", "school:s1", "class:c1"], set), ["school:s1"]);
  assert.deepEqual(matchedRooms(["user:u1"], set), []);
});
