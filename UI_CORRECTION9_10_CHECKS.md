# Corrections 9-10 checks (2026-12-27)

## Correction 9 - Notifications go somewhere, settings are real
- Root cause: notification cards had no tap handler at all, and the
  gear only showed a snack saying settings are in Settings.
- Tap routing by kind (`notificationDestination`, unit tested):
  friend_request/friend_accept open the student's profile; call
  opens that student's chat conversation; like/reaction/comment/
  mention with a post id open the post (comments); badge opens
  MiddleSchools Premium; giveaway, event and club open their
  sections; anything else with a post id opens the post, else the
  actor profile. Avatar tap always opens the actor profile.
- Friend request buttons read Confirm / Remove.
- Gear opens a real Notification settings screen: master switch
  plus Messages, Calls, Friend requests, Likes and comments, and
  School. Every switch persists in SharedPreferences and gates
  push display through `AppSettings.allowsNotification`, wired
  into FCM foreground display and the incoming-call ring notice.
  In-app realtime sync is never gated, only the phone notice.

## Correction 10 - Profile tap everywhere
- Shared `openUserProfile` opener. Avatar and name tap open the
  student's profile on: Home/School/Class post cards (same
  PostCard, all scopes), comment authors, DM chat header (avatar
  and name), group message sender name, and notifications.
  Tags/@mentions already opened profiles (correction 2).

## Tests
- `test/correction9_10_test.dart`: destination per kind, settings
  gate, friend-request tap to profile, call tap to DmScreen,
  settings screen switches, post author tap in home/school/class
  scopes, comment author tap, chat header tap.
- Screenshot harness: call notification added to the
  notifications golden; new notification-settings golden.

## Honest gaps
- Evidence avatars are initials (test harness has no signed-in
  photos). Real-phone taps still need Zenas check after approval
  and release. No release published for this correction round.
