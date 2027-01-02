# Notice

This implementation was written from scratch for MiddleSchools, following
Cloudflare's public Durable Objects and WebSocket Hibernation API
documentation (ctx.acceptWebSocket, serializeAttachment, SQLite storage,
new_sqlite_classes migrations).

The idle-sync pattern itself - hibernating sockets, changed-domain
notices, and client delta catch-up against the origin API - is a general
architecture pattern, not copied code. No third-party source code was
adapted into this folder, so no third-party licence notice is required
for it as it stands.

If code from a specific MIT-licensed idle-sync (or any other) project is
ever adapted into this folder, its copyright and MIT licence notice must
be added to this file, and the adapted files marked, before that code is
deployed or shared.
