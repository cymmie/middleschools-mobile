# Build171 quota + old polling removal (2027-01-02)
D1 exceeded 08:30 Lagos Jan2, reset Jan3 01:00 Lagos. Offline only.

## Old polling table (every timer both surfaces)
PWA network loops:
- realtimeSync 15s leader tab only, hidden pause: KEEP justified signature check.
- chat loadChat 4s open chat: REMOVED. Push foreground + sync chats signal drive delta; 60s reconcile open+visible only (same as mobile).
- call incoming 1s premium leader: slowed 2s, hidden 5s, non-premium zero. Justified ringing, push instant.
- centerCol blank guard 1.5s x2 duplicate: duplicate REMOVED, one 5s DOM-only.
- ring vibrate/tone 2s, call timer 500ms: local only, bounded by ringing/call.
- community key retry backoff max 40, chat retry backoff to 30s: bounded failure only.
- typing ping on keystroke throttled 2.5s: event only, no timer.
Mobile network loops:
- realtime WebSocket, server watch default 8s (was 5s), global versions isolate-cached 5s shared.
- chat sync 60s open+resumed reconcile, push-driven delta: KEEP justified.
- call incoming fallback 5s ONLY if push unhealthy, premium, resumed: justified.
- call status 1s ringing/connecting, 2s answered, 5s background: justified bounded by call.
- voice recording 1s, elapsed 1s, story timers, ping 20s: local only.
Zero old polling loops remain except justified call ringing/active call + signature/reconcile bounds above.

## Cuts
Session isolate cache 15s; global sync versions shared cache; group unread 30d bound;
feed pool 220 to 100; schoolmates N+1 to 1 join LIMIT 100; discover shared cache
60s + 1 friendship query LIMIT 80; groups members/wraps batched 2 queries;
stories expiry sweep 10min gate; chats/list default 60; lite boot (defer
school/class/schoolmates/discover/groups/timetable to navigate); sync view keys
trimmed; engage counts throttle 60s; ads ON untouched; keys untouched.

## Maths (model, 3h active/day, mixed surfaces)
Per student/day rows-read: before ~132k, after ~45k (about 3x).
30 daily-active: 3.97M to 1.36M. 100: 13.2M to 4.55M (inside 5M, tight).
300: 39.7M to 13.6M. 500: 66M to 22.7M.
Free ceiling: before ~37 daily-active, after ~109 by rows; Workers 100k
requests/day binds around 60-90 daily-active depending mix.
HONEST: free tier cannot support hundreds daily-active students.
Workers Paid ($5/mo, Zenas decision, not pushed) raises D1 to 25B
rows/month and Workers to 10M requests/month, enough for hundreds.
Tradeoffs named: session/profile/premium lag up to 15s warm isolate;
like counts up to 60s; non-push PWA chat up to 15s sync (push instant);
ringing poll +1s; schoolmates list 100, discover 80, chats list 60.
