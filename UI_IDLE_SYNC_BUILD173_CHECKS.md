# Build173 DO idle-sync
Idle: hibernating WebSocket, no ping/timers, 0 polls, 0 D1 rows. 100 idle 1h = 100 connects + 100 catch-ups only.
Update: write once, DO broadcast domains only to user/school/class/group rooms, client delta fetch since cursor. Closed: FCM/WebPush.
Hidden/background: close socket, one catch-up visible.
Deleted/gated: server D1 watch remains fallback only until DO live; PWA sync/chat/call timers gated off socket-live; mobile 20s ping removed v0.3.59.
Blocker: deploy realtime-do Worker (wrangler/dashboard Git), set REALTIME_SECRET+INTERNAL_SECRET both Workers, REALTIME_URL in Pages. SQLite new_sqlite_classes only.

## Deploy correction 2027-01-02
- Browser only: Cloudflare dashboard Worker/DO/secrets/Pages build173. No wrangler CLI, no connector approval cards.
- Mobile v0.3.59 wired: POST /api/realtime/token, Authorization Bearer to returned DO /ws, domains field, calls/school/class/profile/premium/promote/messages domains, no client hello/ping, hibernating silence healthy, token refresh before exp, background close + catch-up hello.
- Tests: realtime-do node 41/41 pass; mobile realtime_idle+integration14 26/26 pass.
- Build173 zip sha256 aaafabe00d80d9927aa99d4aacf8e8727bca0a60a30aebe3ebe5ca58e5eb6e95.
- Live deploy/healthz/release pending parent browser + GitHub bulk route after DO live.
- Broadcast coverage: notifyUsers user rooms notifications/chats/friends/calls; posts/stories/groups/clubs/promote/profile writes broadcast school+class rooms posts/stories/groups/promotions/profile, actor excluded. Activity only.
- Rebuilt build173 zip sha256 46f370f2f0101757f1b3f51f580b089daeff771fc1fd2965b703b5084b1ae1bc, 116 files. quota-build173 22/22, worker syntax ok.
