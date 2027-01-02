// Room names, domain names and broadcast payload validation.
// Pure functions, no platform APIs, unit tested under Node.
//
// A room is "<kind>:<id>" where kind is one of:
//   user:<userId>     one student's own devices (notifications, DMs, calls)
//   school:<schoolId> everyone in a school
//   class:<id>        one class community (encode school+class in the id,
//                     e.g. class:school42-sss2, or class:school42:sss2)
//   group:<groupId>   one group chat / club
//   dm:<id>           one direct-message thread (opaque id minted by Pages)
//
// Membership is decided by Pages when it mints the token. The realtime
// Worker only checks that a socket's signed claims contain the room.

export const ROOM_KINDS = new Set(["user", "school", "class", "group", "dm"]);
export const MAX_ROOMS_PER_TOKEN = 128;
export const MAX_ROOMS_PER_BROADCAST = 128;
export const MAX_DOMAINS_PER_BROADCAST = 16;
export const MAX_SHARDS_PER_BROADCAST = 16;

const ROOM_ID_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/;
const DOMAIN_PATTERN = /^[a-z][a-z0-9_-]{0,31}$/;
const SHARD_PATTERN = /^[a-z0-9][a-z0-9_-]{0,63}$/;
const EVENT_ID_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/;

export function isValidRoom(room) {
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

export function validateRooms(rooms, { max = MAX_ROOMS_PER_TOKEN } = {}) {
  if (!Array.isArray(rooms) || rooms.length === 0) throw new Error("rooms must be a non-empty array");
  if (rooms.length > max) throw new Error(`rooms must contain at most ${max} entries`);
  const seen = new Set();
  for (const room of rooms) {
    if (!isValidRoom(room)) throw new Error(`invalid room name: ${String(room).slice(0, 64)}`);
    seen.add(room);
  }
  return [...seen];
}

export function validateDomains(domains) {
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

export function validateShard(shard) {
  if (typeof shard !== "string" || !SHARD_PATTERN.test(shard)) throw new Error("invalid shard name");
  return shard;
}

export function validateShards(body) {
  let shards;
  if (Array.isArray(body.shards)) shards = body.shards;
  else if (body.shard !== undefined) shards = [body.shard];
  else shards = ["global"];
  if (shards.length === 0 || shards.length > MAX_SHARDS_PER_BROADCAST) {
    throw new Error(`shards must contain between 1 and ${MAX_SHARDS_PER_BROADCAST} entries`);
  }
  return [...new Set(shards.map(validateShard))];
}

// Normalise and validate a POST /internal/broadcast body. Throws Error with
// a client-safe message. The cursor is opaque: it belongs to Pages delta
// sync, is passed through untouched, and is never interpreted here.
export function validateBroadcast(body) {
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

export function validateKick(body) {
  if (!body || typeof body !== "object" || Array.isArray(body)) throw new Error("body must be a JSON object");
  if (typeof body.userId !== "string" || body.userId.length === 0 || body.userId.length > 128) {
    throw new Error("userId is required");
  }
  return { userId: body.userId, shards: validateShards(body) };
}

// Which of the broadcast rooms does this socket listen to?
export function matchedRooms(socketRooms, broadcastRoomSet) {
  const matched = [];
  for (const room of socketRooms) {
    if (broadcastRoomSet.has(room)) matched.push(room);
  }
  return matched;
}
