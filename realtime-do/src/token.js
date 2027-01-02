// Signed realtime tokens. Shared by the realtime Worker (verify) and the
// Pages worker (mint). WebCrypto only, so the same file runs in Cloudflare
// Workers, Pages Functions and Node 20+.
//
// Token format: v1.<base64url(JSON payload)>.<base64url(HMAC-SHA256)>
// Payload claims: { sub, rooms, iat, exp, shard? }
//   sub   - user id (string)
//   rooms - room names the user may listen to, see rooms.js
//   iat   - issued-at, seconds since epoch
//   exp   - expiry, seconds since epoch (required, short lived)
//   shard - optional hub shard name, default "global"
//
// The token is a bearer credential. It must travel in an Authorization
// header, an X-Realtime-Token header, or the Sec-WebSocket-Protocol
// subprotocol list. Never in a URL query string (URLs get logged).

import { validateRooms, validateShard } from "./rooms.js";

export const TOKEN_VERSION = "v1";
export const MAX_TOKEN_LIFETIME_SECONDS = 3600;
export const DEFAULT_TOKEN_TTL_SECONDS = 600;

const encoder = new TextEncoder();
const decoder = new TextDecoder();

export function base64UrlEncode(bytes) {
  let binary = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export function base64UrlDecode(text) {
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

export async function mintToken(secret, { sub, rooms, shard, ttlSeconds = DEFAULT_TOKEN_TTL_SECONDS, nowSeconds } = {}) {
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

// Returns the verified claims, or throws an Error with .code set to one of
// "malformed" | "bad_signature" | "expired" | "invalid_claims".
export async function verifyToken(secret, token, { nowSeconds } = {}) {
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

// Extract a token from request headers. Query-string tokens are rejected by
// the caller before this is consulted. Browsers cannot set headers on a
// WebSocket, so they send two subprotocols: "ms-realtime-v1" and
// "token.<token>". The token itself contains only subprotocol-safe
// characters (letters, digits, "-", "_", ".").
export function tokenFromHeaders(headers) {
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

// Constant-time string comparison via SHA-256 digests, for the internal
// broadcast secret. Works in Workers and Node (crypto.subtle.timingSafeEqual
// is Workers-only, so it is not used here).
export async function secretsEqual(a, b) {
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
