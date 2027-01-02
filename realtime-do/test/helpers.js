// Test doubles for the Durable Object runtime surface the hub uses:
// ctx.acceptWebSocket / getWebSockets(tag), serializeAttachment, and
// ctx.storage.sql backed by a real SQLite database (node:sqlite) so the
// SQL in hub.js is exercised for real.

import { DatabaseSync } from "node:sqlite";

export function makeSqlStorage() {
  const db = new DatabaseSync(":memory:");
  return {
    exec(query, ...params) {
      // Cloudflare allows several statements in one exec; node:sqlite
      // prepare() does not, so split on statement boundaries.
      const statements = query.split(";").map((s) => s.trim()).filter(Boolean);
      let lastRows = [];
      let rowsWritten = 0;
      for (const statement of statements) {
        const prepared = db.prepare(statement);
        if (/^\s*(select|insert)/i.test(statement) && /returning/i.test(statement) || /^\s*select/i.test(statement)) {
          lastRows = prepared.all(...params);
        } else {
          const result = prepared.run(...params);
          rowsWritten = Number(result.changes);
        }
      }
      return { toArray: () => lastRows, rowsWritten, rowsRead: lastRows.length };
    },
  };
}

export class FakeSocket {
  constructor() {
    this.sent = [];
    this.closedWith = null;
    this.attachment = null;
    this.tags = [];
  }
  send(data) {
    if (this.closedWith) throw new Error("socket closed");
    this.sent.push(JSON.parse(data));
  }
  close(code, reason) {
    this.closedWith = { code, reason };
  }
  serializeAttachment(value) {
    this.attachment = structuredClone(value);
  }
  deserializeAttachment() {
    return this.attachment ? structuredClone(this.attachment) : null;
  }
}

export class FakeCtx {
  constructor() {
    this.sockets = [];
    this.storage = { sql: makeSqlStorage() };
  }
  acceptWebSocket(ws, tags = []) {
    ws.tags = tags;
    this.sockets.push(ws);
  }
  getWebSockets(tag) {
    const open = this.sockets.filter((ws) => !ws.closedWith);
    if (tag === undefined) return open;
    return open.filter((ws) => ws.tags.includes(tag));
  }
}

// A pair factory so hub.handleConnect can run under Node, where
// WebSocketPair and 101 responses do not exist. Node's Response also
// rejects status 101, so hub tests call hub methods directly and use this
// only to capture the server socket.
export function makePairFactory() {
  const pairs = [];
  const factory = () => {
    const pair = [new FakeSocket(), new FakeSocket()];
    pairs.push(pair);
    return pair;
  };
  return { factory, pairs };
}
