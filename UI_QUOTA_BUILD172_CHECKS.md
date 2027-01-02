# Build172 idle rule: polling only when something new (2027-01-02)
Zenas strict: idle = no polling, both D1 and Workers quotas.
On top of build171. Ads ON untouched, keys untouched, no feature removed.

## Change-alert design
- Server change bus: a successful write (POST/PUT/PATCH/DELETE,
  typing/view/seen excluded) on an isolate wakes every realtime
  watcher on that isolate instantly, zero D1 reads to learn of it.
  Watchers then re-read version counters once and send changed.
- Idle watch ladder: D1 check backs off 8s,16s,32s,60s,120s cap.
  Consecutive idle connections start higher up the ladder; a
  long-idle phone makes zero D1 checks inside a connection,
  hello reuses isolate cache (zero D1), bye retry grows
  250ms,2s,8s,30s,60s cap. Any change resets all of it.
- Push FCM/Web Push unchanged and instant for message/call,
  including during idle reconnect wait.
- /api/sync burst cache 10s per student per isolate, write
  invalidates. /api/call/incoming no-call cache 3s, call start
  (a write) invalidates; push rings regardless.
- PWA sync: unchanged answers back off 15,30,60,120,300s cap;
  touch/typing/visibility/online/push reset to instant.
- PWA open-chat reconcile: 60,120,300s cap while nothing new;
  push/sync/send load at once.
- PWA call poll (premium leader): no-call backoff 2,4,8,15,30s
  cap; push/focus/touch/visibility check at once.
- Mobile source for next release: call fallback (push unhealthy
  only) 5,10,20,30s cap; chat reconcile 60,120,300s cap.
  Installed app benefits today from server watch/bye/cache;
  mobile timers need a rebuild to change on phones.

## Idle maths per student per hour (steady idle, model)
Before (build171):
- Mobile watch: check every 8s = 450 D1 checks/h, about
  4-9 rows each = roughly 1,800-4,000 rows/h, plus reconnect
  hello about 72/h. Workers: about 72 requests/h.
- PWA sync: 240 requests/h, heavy aggregation each.
- PWA call poll premium: 1,800 requests/h.
- Open chat reconcile: 60 requests/h.
After (build172 steady idle):
- Mobile watch: about 33 reconnects/h (50s hold + 60s retry),
  hello cached, zero in-connection D1 checks on same isolate:
  near 0 rows/h; cross-isolate reconnect may read once.
  Workers about 33 requests/h.
- PWA sync: 12 requests/h at 300s cap.
- PWA call poll premium: 120 requests/h at 30s cap, most
  answered from 3s isolate cache only in bursts; D1 query
  per poll still runs outside cache window.
- Open chat reconcile: 12 requests/h at 300s cap.
Target near zero met for mobile idle rows and PWA sync/chat;
call fallback is the named remainder, capped at 30s.

## Tradeoffs named (seconds)
- Change written on another isolate with no push: seen at next
  ladder check, worst about 120s mobile feed domains, 300s PWA
  sync/chat domains. Messages/calls have push, instant.
- PWA ringing if push fails and tab long idle: worst 30s delay.
- Mobile ringing if push unhealthy (next release): worst 30s.
- Active use resets every ladder, so active students keep
  realtime; only idle surfaces slow down.

## Tests
New quota-build172 21/21. Full backend 52 files pass, three
consecutive runs. Dart analyze changed mobile files: 0 errors,
0 warnings (info only). Zero em dashes in new code.
Proof owed: deploy today, signed-in sections, message/call
arrival timing, full-day quota burn Jan3.
