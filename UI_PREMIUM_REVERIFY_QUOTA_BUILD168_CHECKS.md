# Premium reverify + quota - build168 checks

Held for Zenas approval. Nothing deployed/pushed/released.
Quota reset 2027-01-02 01:00 Lagos; do not claim Jan 2 quota
exhausted. The 06:40 503s need exact cause checked live
(App-errors timestamps/kind) after deploy; code flaws below
are fixed regardless.

## Root cause: Zent Zad not verified
Build166 confirm with an explicit tx_ref only verified that
one row. The phone saved the newest checkout tx_ref; if that
newer checkout was abandoned/cancelled while an older payment
truly succeeded, confirm never scanned the older pending row,
so Premium never activated. No repay: the paid row is still
pending and recoverable.

Fixes:
1. Confirm explicit unpaid tx falls through to newest-5
   pending scan; older paid activates. Replay answers paid,
   atomic pending-to-paid claim prevents stacking.
2. Admin-only POST /api/admin/verified/reverify gated by
   isAppAdminUser (Zenas Ayansipe / official MiddleSchools).
   Body {email} or {user_id} or {tx_ref}. Re-verifies with
   Flutterwave (exact ref, successful, NGN, >=1000), atomic
   activate, returns name + verifiedUntil, never echoes tx_ref.
   Student denied 403, unknown student 404.
   Parent route after deploy: sign in official/Zenas, trigger
   reverify for Zent Zad, verify badge/Subscribed live.

## Quota burn: heaviest pollers found in current code
- Auth: currentUser() on every API request joined sessions by
  token_hash with no index in code: risk of full sessions scan
  per request. Added idx_sessions_token_hash (+ badge_payments
  user/status/created) to sync DDL groups.
- Mobile realtime: server watch checked sync_versions every
  2s with 2 queries per foreground phone = 60 D1 queries/min.
  Now 5s default (3s floor), ONE merged query = 12/min.
  FCM still wakes messages/calls instantly; socket signal
  within 5s, inside realtime rule.
- PWA /api/sync: every visible tab polled 15s (9 queries).
  Now one leader tab polls, broadcasts sigs/badges/unread via
  localStorage, other tabs apply + reload stale view only.
  Hidden tabs pause (already). Sync state queries merged
  (version+group one query), story/expiry sigs cached 30s.
- PWA open DM: full newest-200 + call history every 4s, even
  hidden. Now hidden pause, ?since= delta ticks (new, receipt,
  tombstone merged by id), call history at most every 30s.
- Premium call incoming: 2 queries every 1s per leader tab.
  Now one UNION query, same 45s bounds, invited flag kept.
- Ads untouched ON, no feature removed, keys untouched.

## Tests
- New tests/premium-reverify-quota-build168.test.js 11/11:
  explicit unpaid -> older paid activates; replay no stack;
  all unpaid cancelled; student 403; admin by email paid no
  tx_ref echo; admin replay no stack; unknown 404; quota
  markers both surfaces; build168 markers.
- Full backend suite 48/48 files, three consecutive runs.
- Zero em dashes in worker/app/app2/app3/index/index.min/sw.
- Zip middleschools-build168.zip 115 files, markers verified
  inside zip, sha256 in parent report.

## Proof owed (parent, after approval/deploy)
- Browser deploy build168, read Build 2027-01-02.168 live.
- Admin reverify Zent Zad signed in official/Zenas; verify
  badge + Subscribed/valid-till live; payment email once.
- Phone: Check payment shows Premium, no repay; DM delta
  ticks/receipts; two PWA tabs sync; call ring still instant.
- Console/App-errors pass/fail per section; check 06:40 503
  exact cause there, not assumed quota.
- Full-day quota holding still unproven until a full day runs.
