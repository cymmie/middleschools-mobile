# Correction 2 - Private club invitation Accept/Decline

Held batch: mobile v0.3.40+43, PWA/backend build144. Nothing
pushed, deployed or released.

## Exact fault (Nathan / Volley Club screenshots)

Nathan created private Volley Club and invited Zenas. The
notification only offered View, tapping it said "This is a
private club. Members only.", and the club card showed
Requested. Root cause: invites landed as status `pending`,
the same state as a join request waiting for admin review,
so the invited student had no way to accept.

## Fix

- Backend: invites land as status `invited`, notification
  kind `club_invite` with clubId. New
  `POST /api/clubs/:id/invite/respond` {accept} approves or
  removes the invitation. Inviting a student with a pending
  join request upgrades them to invited. Repeat invites send
  no second notification.
- Legacy invites (pending row + invite notification, the
  exact Volley case) are actionable too: notifications list
  carries clubInvite/clubInviteStatus/clubInviteActionable,
  the club opens as invited, respond works.
- Invited student opens the private club preview (name,
  description, member count, Accept/Decline); private posts
  and members stay hidden until accept. After accept, full
  club. Join endpoint also accepts an invitation; a plain
  pending join request can no longer self-approve a private
  club.
- PWA: notification Accept/Decline buttons, clubs list and
  club page Accept invitation/Decline, accept opens club.
- Mobile: notification Accept/Decline, tap opens exact club
  detail (not list), clubs list and detail Accept
  invitation/Decline, accept opens club.

## Tests

- Backend/PWA: 23 test files pass, including
  comment-mentions-club-invite 38/38 (invited state, preview,
  accept, decline, legacy pending invite accept).
- Mobile: club_invite_accept_test + club_invite_comment_tag
  14/14 pass; new test added to CI list. Analyze changed
  files: 0 errors, 38 pre-existing info/warning issues.
- Build144 zip: 115 files, markers 2026-12-30.144 /
  middleschools-v144, zero em dashes in changed files.

## Owed

Approval, then browser deploy build144 + bulk release
v0.3.40 together, then live proof: Nathan-style private
club invite accepted from notification on PWA and phone,
decline path, invited preview hides posts until accept.
Offline tests are not phone proof.
