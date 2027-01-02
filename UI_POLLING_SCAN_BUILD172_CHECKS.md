# Polling scan after build172 (2027-01-02) - report first, no deploy

Zenas rule confirmed: no update/notification/activity = NO polling.
Update/notification/activity = websocket/push alert, then fetch new only (delta since cursor), like WhatsApp.
Idle asking the server "anything new?" on a timer is the violation, even backed off.

## Table: every server-hitting timer found
| # | Surface/file | Interval | Trigger | Idle or active | Quota cost idle/student/hour | Verdict |
|---|---|---|---|---|---|---|
| 1 | Backend worker.js /api/realtime watch (mobile socket) | D1 check ladder 8,16,32,60,120s; connection held 50s then bye+retry up to 60s | foreground signed-in mobile | IDLE | ~33 reconnect req/h, near 0 D1 rows same-isolate, 1 read cross-isolate | VIOLATION (reduced): server still polls D1; no Durable Object |
| 2 | PWA index.html syncSchedule realtimeSync /api/sync | 15,30,60,120,300s cap, leader tab, wake on touch/visibility/push | signed-in tab | IDLE | 12 req/h at cap, aggregation rows each | VIOLATION (reduced) |
| 3 | PWA scheduleChatReconcile loadChat | 60,120,300s cap, visible+open chat only | open chat | IDLE | 12 req/h delta | VIOLATION (reduced) |
| 4 | Mobile chats_screen DM+Group _syncTimer | 60,120,300s cap, resumed+open only | open chat | IDLE | 12 req/h delta + /api/calls each load | VIOLATION (reduced, needs rebuild to remove) |
| 5 | PWA call poll /api/call/incoming | 2,4,8,15,30s cap, premium leader tab, hidden 30s, non-premium zero | signed-in premium | IDLE | 120 req/h at cap | VIOLATION (named remainder) |
| 6 | Mobile push_calls fallback /api/call/incoming | 5,10,20,30s cap, ONLY if FCM token unregistered, premium, resumed | broken push only | IDLE fallback | 120 req/h worst | VIOLATION fallback only; healthy phone = 1 check on open, then push |
| 7 | Mobile realtime.dart ping | Timer.periodic 20s ping frame + socket pingInterval 20s | foreground socket | IDLE | 180 frames/h, no D1, keeps isolate awake | VIOLATION: idle-sync has NO heartbeat |
| 8 | Mobile call_screen statusPoll | 1s ringing/connecting, 2s answered, 5s background; incoming 2s | live/ringing call only | ACTIVE | n/a, ends with call | OK active, replace with push/DO event later |
| 9 | Typing ping PWA+mobile /api/typing | throttled 2.5s, only on keystroke | typing | ACTIVE | 0 idle | OK, move to socket ephemeral |
| 10 | Chat retry / community key retry | backoff 3s to 30s; 5s up to 5min; key retry to 60s x40 | failure/missing wrap only | FAILURE | bounded | OK bounded, not idle polling |
| 11 | Presence/online | no timer; rides sync/chat payloads, last_seen on security check | activity | - | 0 idle | OK, DO presence later |
| 12 | Feed refresh | pull-refresh + sync-signal delta only, no timer | user/signal | ACTIVE | 0 idle | OK |
| 13 | Local-only timers | ring vibrate/tone 2s, call elapsed 1s/500ms, recording 1s, story 5s, blank-view guard 5s DOM | local UI | LOCAL | 0 server | OK, zero quota |

## Remaining violations after build172 (honest)
Build172 backed everything off, it did not reach zero. Still polling when idle:
backend D1 watch, PWA sync, PWA+mobile chat reconcile, PWA call poll,
mobile call fallback (broken push), mobile 20s ping. Root cause: Pages
worker has NO Durable Object binding (grep: zero DurableObject/acceptWebSocket),
so no hibernating socket can hold students; server must re-check D1.

## Fix plan: idle-sync pattern, our auth (pattern only, MIT)
1. Separate Cloudflare Worker with SQLite Durable Object (free plan), one DO
   per room: user inbox, school, class, group, DM pair. Pages keeps API/D1.
2. ctx.acceptWebSocket hibernation, serializeAttachment {userId, rooms, cursor}.
   NO ping/heartbeat timer. Hidden tab/app background: close socket, cost 0.
3. Auth: Pages issues short signed token after session check; DO verifies,
   derives user from token (never self-asserted), checks school/class/group
   membership before join. Token in header/first frame, not query string.
4. Write path: message/post/notification/call-start writes D1 once, then
   Pages calls DO /broadcast; DO pushes event to sockets, receivers fetch
   delta since cursor only (or payload inline for chat). Zero D1 reads to learn.
5. Reconnect/foreground: one catch-up since lastId/cursor, dedupe by id,
   idempotency client_id. Jittered backoff cap 30s on failure only.
6. Typing/presence/read receipts: ephemeral socket frames, never D1.
7. Calls: call-start/accept/decline/cancel as DO events + FCM/WebPush for
   closed app; delete call poll + statusPoll, keep FCM fallback only.
8. Delete timers 1-7 above. Long-poll only as broken-websocket bridge.
9. Proof: idle 100 students 1h = connects+catch-ups only, 0 polls, 0 D1
   rows idle; message arrives push-instant; quota maths before/after.
Risks: DO free limits (100k req/day, duration), single DO per room fan-out,
Pages-to-DO auth, mobile rebuild for socket client, PWA socket client.
No deploy yet. Report first, Zenas decides.
