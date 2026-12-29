# MiddleSchools D1 quota audit + one clean phone test
2026-12-29, offline only. No live requests, API or D1 queries were made.

## Why quota finishes
Structural, not one leak. Three always-on loops multiply heavy queries:
- /api/sync every 15s per visible PWA user; fallback MAX scans + unread history counts in worker.
- Open chat every 4s re-reads newest 200 messages, no delta, plus read receipt every tick.
- Premium call-incoming poll 1s PWA / 2s mobile; chats/list full history joins, mobile polls every tab.
One Premium PWA student in a DM: about 5,700-6,300 requests/hour. Mobile Premium in DM: about 3,960/hour.

## Heaviest D1 queries ranked
1. GET /api/sync worker.js:3085-3198. Fallback query 3135-3147 runs every poll: MAX(created_at) FROM users (no users(created_at) index in repo = possible full users scan per user per 15s), MAX messages OR-direction, group MAX join. Group unread 3120-3125 counts entire community history when read_at=0. Fix: drop/gate fallback, denormalized unread counters, group_reads.read_at=join time.
2. GET /api/posts worker.js:2017-2130. Pool scan/sort, up to 220 posts x correlated counts reactions/comments/views/breakdown (about 17k+ index entries/load illustrative). comments(post_id) index not in repo; if absent in prod, catastrophic. Global engage domain triggers delta reload for every feed viewer on any like/comment. Fix: counters on posts, comments(post_id,created_at), posts(scope,created_at), scope engage, smaller pool.
3. GET /api/chats/list worker.js:2826-2841. Unbounded GROUP BY over lifetime DM + all group messages. Mobile polls 12s on every tab (300/hr). Fix: chat_threads/group_threads denormalized last_at/unread, LIMIT 50; gate mobile tab, 30s.
4. Chat history worker.js:4470-4524, 4725-4780. 200 rows every 4s no since = 3,000 rows/min/chatter before joins; receipt writes every poll. Fix: since delta, thread_id index, receipts only on change.
5. GET /api/call/incoming worker.js:5207-5256. 1s poll; notifications join can walk lifetime call notifications because time bound on calls.created_at not notifications.created_at. Fix: add n.created_at bound or query calls peer/status index; poll 5s foreground, stop hidden, push wakes.
6. GET /api/schoolmates worker.js:2693-2710. SELECT * x200 + up to 400 N+1 friendship/follows probes; friendship OR-scan if requester index absent. Fix: single LEFT JOIN, explicit columns, LIMIT 100, both-direction friendship indexes.
7. GET /api/groups worker.js:4690-4723. All members of all groups + wrap history per loadAll/sync. Fix: lite list, members on demand paginated, cached member_count.
8. GET /api/discover worker.js:3608-3631. Expression sort scans all users for LIMIT 120 + 120 friendship probes. Fix: cached ranking, join, privacy in SQL.
9. Auth + loadAll amplification. currentUser SELECT u.* every API call; loadAll about 11-12 endpoints after load/post/comment. Fix: session isolate cache 30-60s, view-scoped lazy load, bootstrap endpoint.
10. Search/slug scans worker.js:3761-3788 etc. LIKE %q% full users/posts scans; mention slug JS scans up to 1,500 user rows/post. Fix: username slug index IN (...), prefix/FTS search.
11. GET /api/friends unbounded u.* OR-join. Fix columns/LIMIT/indexes.
12. GET /api/communities group scans + school COUNT every load. Fix unique index, cached counts.
13. GET /api/notifications LIMIT 80 after history scan; unbounded event-due. Fix notifications(user_id,created_at DESC), prune, bound events.
14. Clubs correlated counts, all members, friends-of-friends expansion. Fix member_count, limits, SQL visibility.
15. Points/giveaway/verified aggregates on hot paths; awardPoints SUM scan on post/comment/DM send if point_events unindexed. Fix indexes/counters/cache.

Caveat: base schema not in repo. Verify prod indexes first (users(created_at), comments(post_id), friendships(requester_id,...)) before implementing; rankings 1/2/6 hinge on that.

## Client polling reductions
- Call incoming PWA 1s to 5s, stop hidden; mobile 2s to 5s + in-flight guard + skip in active call. Saves about 80% foreground, 100% hidden.
- Chat tick: since delta; calls?peerId only open/60s; read receipt only new unread. PWA DM 2,700 to about 900 req/hr; mobile 1,860 to about 960.
- Mobile chats/list gate Chats tab, 12s to 30s: 300 to 0 off-tab, 120 on-tab.
- Sync idle backoff 15-30-60s; fold recovery-pending into sync boolean, delete 60/hr/user.
- Call status poll ringing only; answered 15-30s heartbeat. Saves about 90%.
- Mobile push fan-out route by kind + debounce: 4-5 req/event to 1-2.
- Replace loadAll hammer with targeted stale reloads.

## One clean phone test checklist (after 01:00 Lagos reset, once only)
Preconditions: v0.3.33 installed over old, build137 live, note starting mobile-data counter, one tester peer online, do not repeat steps, record pass/fail by number, stop on quota error.
1. Open app to Home once. Feed video autoplays unmuted visible-only at lowest/Data Saver quality; scroll past stops; animated profile picture/banner move.
2. Scroll feed exactly 10 minutes, note data used MB and any black/tap-to-retry video.
3. Pull-refresh once: sequence rotates, newest front.
4. Open one DM: latest messages present, send one text, peer reply arrives realtime, unread number clears.
5. Premium animated comment sticker: picker animates, sent sticker animates in comment.
6. Advertisement Sponsored card shows profile/banner inside card, no popup; do not tap unless testing Smart Link once.
7. Voice call mobile to peer: Calling, ping ringback, Ringing only when peer phone rings, Accept connects, both hear, timer starts after join, End works.
8. Video call once: both hear and see, NovaBase island controls, minimise/return, End.
9. Kill app, peer sends one text: notification arrives with sound, tap opens correct chat.
10. Kill app, peer calls once: ringing notification, Accept connects both hear.
Report each number PASS/FAIL plus MB/10min. Any fail: screenshot + exact step, no repeated testing burn.
