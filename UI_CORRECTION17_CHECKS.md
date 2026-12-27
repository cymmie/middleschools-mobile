# Correction 17 checks - text/message notifications (2026-12-27)

Prepared mobile v0.3.20+23 and PWA build 2026-12-27.121
(service worker middleschools-v121). Release-gated: nothing is
deployed or released until Zenas approves the evidence. Call
ringing already works and is untouched except shared FCM plumbing.

## Root cause
- The worker only ever sent FCM for calls (`sendFCM` kind=call).
  Every real notification (message, group message, like, comment,
  mention, friend request/accept, giveaway, badge, event, club)
  went through `notifyUsers`, which only sent Web Push to the PWA,
  or through `addNotification`, which only wrote a database row.
  The mobile app therefore received nothing to display.
- The mobile background handler also dropped every non-call FCM
  message, so even a delivered alert would never have shown when
  the app was backgrounded or killed.

## Server fix (worker.js, build 121)
- `sendFCM` generalised to `sendFCMData`; call payload, 45s TTL
  and ring fields unchanged. New `sendFCMNotify` sends data-only
  high-priority FCM (24h TTL, collapse key per kind/actor/group)
  for every real notification.
- `notifyUsers` now sends Web Push AND FCM, except kind=call
  (calls already ring beside it; no double ring). One event id
  (`nid`) rides both payloads; both PWA service workers tag the
  alert with it, so a PWA with both subscriptions shows one alert.
- `addNotification` now pushes after inserting (like, comment,
  mention, friend request/accept, giveaway, badge, club), with a
  safe lock-screen body override so the giveaway PIN never shows
  on the lock screen. Duplicate notifyUsers calls beside it were
  removed. Badge payment self-notification now inserts and
  pushes; badge/event reminders pass includeSelf (they were
  filtered out before and never pushed).
- DM push carries kind=message with photo/video/voice/sticker/
  shared-post wording; group push kind=group_message + groupId.

## Mobile fix (v0.3.20)
- Background/killed handler displays non-call FCM as a heads-up
  notification (sound + vibration, channel
  middleschools_messages, also the manifest default channel).
- Foreground FCM displays the same alert; stable id per event so
  a redelivery replaces instead of stacking.
- Per-kind Notification settings switches gate display in every
  state (prefs read in the background isolate too).
- Tap routing: message/group opens Chats; like/comment/mention/
  friend/giveaway/badge/event/club opens Notifications. Works
  from killed state via the local-notification launch payload.

## Tests
- `middleschools/tests/notification-push.test.js` 14/14 PASS;
  `tests/call-audio.test.js` still 8/8 PASS (ringing untouched).
- `test/notification_push_test.dart` in the CI test step: stable
  alert id, fallback id, settings gating for every kind.
- Worker/sw/firebase-messaging-sw syntax PASS, zero em dash.

## Unproven until phone check after approval
- Real FCM delivery to a sleeping/killed phone for a text
  message, heads-up sound, tap routing from killed state, and
  no duplicate alert on PWA + mobile for the same event. CI and
  source tests are not phone proof.

## Add-on approved same round: chat realtime + unread number
- Zenas 2026-12-27 19:16 Lagos: refreshing in the chat section
  to know there is a message; bottom Chats icon must show the
  number of texts, not a dot.
- Chats list now syncs silently with no manual refresh: text
  push event, opening the Chats tab, returning to the app, and
  a 12-second silent sync only while the app is in front
  (nothing polls in the background, Lite rule). Returning from
  a conversation reloads the list so read state clears at once.
- Bottom navigation Chats badge is the total unread number
  (DM + group, 99+ cap), hidden at zero, updated on every sync
  from cache and server. The fixed red dot is gone.
- `test/chats_unread_test.dart`: total sums both key spellings;
  bottom nav shows 7, then 99+, then nothing at zero.
