# Mercy promotion reset checks

Held locally with the build152 batch. Nothing pushed or deployed.
Run this only after that deploy is live on middleschools.pages.dev.
Nothing in this file has been run against live data.

## What Zenas asked

Remove the old Mercy promotion everywhere, then promote again with
the official Promote account correctly: one sponsored card
promoting the pinned MiddleSchools "Meet the Creator" original
(@ogunyinka.mercy), with the Like purpose, so likes land on the
original. The pinned Promote-authored "Promoted: Meet the
Creator..." copy post goes away completely, including from the
Promote profile.

## What was built (worker.js)

- `POST /api/admin/mercy-promotion/reset`, admin only: Zenas's own
  account (`isZenasOwnAccount`) or the official MiddleSchools
  account (name MiddleSchools, email
  admin@middleschools.pages.dev). Student, Mercy, Promote itself,
  same-name impostor, official-name impostor and logged-out calls
  all get 403.
- Body: `{dryRun, days, purpose}`. `dryRun` defaults to true (only
  an explicit `false` executes). `days` defaults to 30 and must be
  7, 10, 12, 15 or 30. `purpose` defaults to `like` and must be a
  real promotion purpose. Bad days or purpose get 400.
- It finds the original (author admin@middleschools.pages.dev, text
  contains "Meet the Creator" and "@ogunyinka.mercy", pinned
  first) and the copy (author promote@middleschools.example, text
  starts "Promoted:" and contains the same). Scope is strictly
  those two posts. No student post or promotion is touched.
- Dry-run returns counts, ids and promotion statuses only (no post
  text, no student data) and changes nothing about Mercy.
- Execute, in order: end every active/pending promotion pointing
  at the original or the copy (`status='ended'`, `ends_at=now`;
  `seed-promote-premium` is never touched), unpin the copy, delete
  the copy with the same cascade as `DELETE /api/posts/:id`
  (comment reactions, comments, reactions, likes, post views,
  post shares, notifications, reports, then the post), then insert
  exactly one new internal active promotion: `post_id` = original,
  `user_id` = Promote account, amount 0, chosen purpose and days,
  fresh `track_token`, unique `tx_ref` starting `mercy-repromote-`.
- The original post row is never edited: it stays pinned with its
  likes and comments exactly as they were.
- Idempotent: if an active `mercy-repromote-` promotion on the
  original already exists and no copy and no old active/pending
  promotion remain, execute returns `alreadyDone: true` and
  inserts nothing. A second execute with different days/purpose
  does not replace the first one, so confirm days and purpose in
  the dry-run `planned` field before executing.
- If the original is not found it returns 404, and if the Promote
  account is not found 409. Both change nothing.

## Tests

- New `tests/mercy-promotion-reset.test.js`, 41/41 PASS, executed
  against the real worker with an in-memory SQLite D1 stub (no
  live data, no quota): auth denial for student, Mercy, impostors,
  Promote and logged out; invalid days/purpose; dry-run default
  changes nothing; execute ends exactly the 3 old promotions,
  deletes the copy only with full cascade, original untouched and
  still pinned, seed and student promotion untouched, exactly one
  new promotion on the original by Promote (amount 0, Like,
  30 days); second execute alreadyDone with no duplicate; zero
  em dash.

## After-deploy runbook (exact steps, in order)

Do this in Muse's logged-in browser as Zenas Ayansipe (or the
official MiddleSchools account), on middleschools.pages.dev, after
the build152 deploy is confirmed live. Check the browser console
for errors at every step and report pass/fail per section. All
times Africa/Lagos.

### 1. Note the before state

- Open Home. Note the Mercy pinned original and its Like count.
  Write the count down; step 5 compares against it.
- Open the Promote profile. Confirm the "Promoted: Meet the
  Creator..." copy post is still there before the reset.

### 2. Dry-run first (changes nothing)

In the browser console on middleschools.pages.dev, run:

```js
await (await fetch("/api/admin/mercy-promotion/reset", {
  method: "POST",
  headers: { "content-type": "application/json" },
  body: JSON.stringify({ dryRun: true, days: 30, purpose: "like" })
})).json()
```

Verify the response before going any further:

- `ok: true`, `dryRun: true`, `alreadyDone: false`.
- `original` is present with `pinned: true`.
- `counts.originals` is 1 and `counts.copies` is 1. If either is
  not 1, STOP. Do not execute. Report the full response to Zenas.
- `promoteAccountId` is present (not null).
- `planned` reads `{days: 30, purpose: "like", amount: 0,
  kind: "internal"}`. If Zenas wants different days, change them
  now and dry-run again; after execute they cannot be changed by
  re-running.
- `counts.activePendingToEnd` matches the old promotions listed in
  `promotions` with status active/pending pointing at the original
  or copy ids. `counts.mercyRepromoteActive` is 0.
- Reload Home and the Promote profile: nothing has changed. The
  copy is still on the Promote profile.

### 3. Execute once

Only after step 2 passes, run exactly once:

```js
await (await fetch("/api/admin/mercy-promotion/reset", {
  method: "POST",
  headers: { "content-type": "application/json" },
  body: JSON.stringify({ dryRun: false, days: 30, purpose: "like" })
})).json()
```

Verify the response:

- `ok: true`, `dryRun: false`, `alreadyDone: false`.
- `endedPromotionIds` lists the old promotions from the dry-run.
- `deletedCopyIds` lists the one copy id from the dry-run.
- `newPromotion.post_id` equals `original.id`,
  `newPromotion.user_id` equals `promoteAccountId`,
  `newPromotion.amount` is 0, `purpose` is "like", `days` is 30,
  `status` is "active", `tx_ref` starts with "mercy-repromote-",
  and `ends_at` is 30 days after `starts_at`.
- If the response is an error, do not retry blindly. Report it.
  The one safe retry is the 500 "Promote copy could not be
  deleted" case, which says to run execute again.

### 4. Confirm the clean state with a second dry-run

Run the step 2 dry-run again and verify:

- `alreadyDone: true`, `counts.copies` is 0,
  `counts.activePendingToEnd` is 0,
  `counts.mercyRepromoteActive` is 1, `counts.originals` is 1.
- Do not execute again. If anyone does, it must return
  `alreadyDone: true` and create no second promotion.

### 5. Verify every surface

Reload and interactively check each surface, console open:

- Home: the pinned MiddleSchools Mercy original shows once. No
  pinned Promote copy anywhere. At most one sponsored Mercy card;
  on a page where the pinned original already shows, the sponsored
  duplicate may be suppressed by the existing dedupe, which is
  correct, not a failure.
- School, Class and Clubs: one sponsored Promote card promoting
  the Mercy original (header opens the Promote profile), never
  two, and no separate "Promoted: ..." copy post. The separate
  Advertisement Sponsored card is a different card and stays as
  it was; ads are never turned off.
- Like count on the original: on the sponsored card, Like shows
  the original's count from step 1. Tap Like: the count goes up
  by one, and the pinned original shows the same new count (the
  like landed on the original, not on a copy). Tap again to undo
  if the test like should not stay, and confirm the count returns
  to the step 1 value on both.
- Promote profile: the "Promoted: Meet the Creator..." copy post
  is gone. Legitimate Promote posts still show.
- Mercy profile and the original post itself: unchanged, still
  pinned, same likes and comments as before.
- Report pass/fail per section (Home, School, Class, Clubs,
  Promote profile, Like count) with any console errors, warnings
  or failed requests. If the console is inaccessible, say so
  plainly.

### Rollback note

There is no rollback for the copy deletion; its cascade rows are
gone once execute succeeds. That is why the dry-run gate in step 2
is strict. The ended old promotions stay ended. The new
promotion runs its chosen days and then expires on its own.
