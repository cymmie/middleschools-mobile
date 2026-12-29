# Corrections 1-16 + Feature 1 checks (mobile v0.3.37+40, 2026-12-29)

Mobile half only. No PWA/backend files touched, no push, release,
deploy or live API call. Prepared v0.3.37+40 over v0.3.36+39, same
permanent signing in CI, installs over. Evidence sheet:
ui-evidence/corrections16-feature1-v0337-evidence.png (labelled
summary sheet generated locally, not phone screenshots).
Real-phone proof is still pending; nothing here claims it.

| Item | Mobile change | Where |
|---|---|---|
| 1 | profile_view renders as a normal notification: avatar, eye badge, "X viewed your profile", time; tap opens viewer profile; hidden for free students. Actor read from actor/from/user/viewer, kind from kind/type. | notifications_screen.dart |
| 2 | Opening Notifications POSTs /api/notifications/read only when unread > 0; bell dot is driven by notificationsUnread and clears to 0 on success. All-read sends nothing. | notifications_screen.dart, theme.dart, widgets.dart, app.dart |
| 3 | Subscribed: Subscribed, Premium active, Valid till date, days left, no pay-again and no Check payment. Free: Subscribe - Get Verified - 1,000 / 30 days (naira). One quiet refreshMe on open, no polling. | menu_screens.dart PremiumScreen, api_client.dart |
| 4 | ChatScroll pins to latest over settling frames (ListView extent is estimated until bubbles build/decrypt), re-pins at 120/350/700ms while following, cancels on scroll-up. DM, group, Assistant. | chats_screen.dart ChatScroll |
| Feature 1 | JumpToLatestButton: black circle, yellow ring, vector double-chevron down arrow (no emoji), shown only while scrolled up, tap animates to latest, hidden at bottom. DM, group, Assistant. | chats_screen.dart |
| 5 | Settings header plan label from msPlanLabel: admin/official/Premium show Premium Plan, never Free Plan. Root cause was a flag check missing admin/verified_until. | settings_screen.dart, api_client.dart |
| 6 | Feed scroll loop root cause: duplicate post ids shared one ValueKey and silent sync reshuffled/prepended while reading. Now msDedupePosts everywhere, silent order held while offset > 120 and applied back at top, visible counts refresh in place. Post 1 reachable. | feed_screen.dart |
| 7 | Server order adopted as sent in every scope, never re-sorted on phone. Home pull-refresh adopts rotated sequence and returns to top; School/Class latest stays top; silent sync defers while reading. | feed_screen.dart |
| 8 | Shared post preview tap already fetched /api/posts/<id> and opened that exact post; kept, regression widget test added. | chats_screen.dart mediaBubble |
| 9 | Invite link /invite/@username from profile username fields or name-derived username; server UUID link replaced; UUID only when no name at all. Friends who joined listed by name/avatar/school with honest empty state. | menu_screens.dart InviteScreen |
| 10 | Delete for everyone only own message within 2 days; after that dialog offers only Delete for me with window note. Server refusal toast explains the window. DM and group. | chats_screen.dart |
| 11 | Long-press chat list menu exactly Pin chat, Mute chat, Delete chat, Block/Unblock, Report. Copy name and mark read/unread removed. Block and Delete confirm first; Report offers Report only / Report + Block. Pinned first with pin/mute icons. Assistant row has no menu. Groups: Pin, Mute, Delete. | chats_screen.dart |
| 12 | Share count beside Share in Home, School and Class. Forward to friend optimistically adds one only first time (payload sharedByMe or this session). | post_card.dart |
| 13 | Comments dropdown Most relevant / Most recent / Oldest re-sorts instantly on phone (likes + replies, recency); sort param rides on the comments request. | post_card.dart CommentsScreen |
| 14 | Giveaway dropdown This week / Last week / All time reloads /api/giveaway?period=this_week/last_week/all_time, honest empty state per period. | giveaway_screen.dart |
| 15 | Friends, Requests, Suggestions and profile friends dedupe by id and by identical name + school. Display only, no data deleted. | friends_screen.dart, profile_screen.dart |
| 16 | Sticker comments: MS_STICKER id, /stickers/<id>.webp path, full URL and sticker field all render MsAnimatedSticker (animated, Data Saver unchanged). Raw MS_STICKER text never shows; unknown marker shows a Sticker row. | stickers.dart, post_card.dart, chats_screen.dart |

## Backend contract assumed (backend child to confirm)

- Notification type profile_view with actor/viewer profile fields.
- POST /api/notifications/read marks all read server-wide.
- Premium fields verified_until (ms, seconds or ISO accepted),
  premium/verified flags, role admin/official.
- Invite: GET /api/invite may return link/url, user profile,
  invited/invitedUsers list and invitedCount/count.
- Chat list flags pinned/muted/blockedByMe on rows.
- NEW endpoints used by item 11, not previously in mobile code:
  POST /api/chats/<id>/pin {pinned, group},
  POST /api/chats/<id>/mute {muted, group},
  DELETE /api/chats/<id>?group=1|0.
  Existing endpoints reused: POST/DELETE /api/block/<id>,
  POST /api/report-user/<id>. Pin/mute/delete/block are
  optimistic with revert and toast on server error, so a
  missing endpoint fails honestly instead of faking success.
- Share count fields share_count/shares/shareCount, sharedByMe;
  server keeps the unique-per-student count on forward.
- Comments sort param sort=relevant/recent/oldest (client sort
  is authoritative on the phone either way).
- Giveaway period param period=this_week/last_week/all_time.

## Verification

- New tests: test/corrections16_feature1_test.dart, 32 tests,
  all passing. Covers premium plan label, subscribed/free
  Premium section, Settings header, profile-view render,
  mark-read only-if-unread, chat latest/jump button widget,
  feed dedupe/defer/order, shared post tap, invite username
  link, delete window dialog, chat menu labels, share count
  unique, comment sort, giveaway period reload, friends
  dedupe, sticker comment render, version strings.
- flutter analyze on lib plus the new test: 0 errors
  (341 pre-existing info/warning lints in the codebase).
- Full test suite excluding test/screenshot_test.dart (CI
  screenshot goldens), three consecutive runs: 244 passed,
  0 failed, every run.
- Zero em dash characters in changed files.
- Version bumped everywhere: pubspec 0.3.37+40, drawer and
  Settings strings, workflow release v0.3.37 and
  UI-evidence-v0.3.37.zip. Workflow test list was left as
  version-strings-only per task scope, so CI does not yet
  run the new test file; parent may add it.
- Calls/NovaBase untouched. Data Saver behaviour unchanged.
  No new polling. No emoji icons added.

## Honest limits

- No live API, no phone test, no deploy in this task.
- Item 11 pin/mute/delete-chat endpoints are conventional
  routes chosen by mobile; backend child must land or rename
  them, otherwise those three actions revert with a toast.
- Bell dot starts at 0 on cold start until a notification
  push arrives or Notifications is opened (no polling by
  design, quota-safe); it always clears on open.
- Premium valid-till shows only when the API sends an expiry;
  admin/official show Subscribed/Premium active with no date.
