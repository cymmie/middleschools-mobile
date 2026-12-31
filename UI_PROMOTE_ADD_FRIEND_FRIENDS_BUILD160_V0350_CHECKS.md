# Promote Add Friend already-friends fix - build160 + v0.3.50+53

Status: HELD. Nothing deployed, pushed, or released. Awaiting Zenas approval.
Not rectified until signed-in PWA check + real-phone proof.

## Bug (Zenas screenshot, 2026-12-31 20:24 Lagos)
An add_friend purpose promoted card showed "+ Add friend" to a viewer
who was already friends with the promoted author. Zenas: already
friends should show Friends, not Add friend.

## Exact cause
Neither surface knew the viewer's relationship with the author:
- /api/promoted and Promote profile cards carried no friend status.
- PWA promotedCardHTML rendered Add friend for every non-owner.
- Mobile PromotedCard rendered Add friend unless a request was just
  sent in that session; msNormalizePromotedEntry also whitelisted
  fields and would have dropped friendStatus on the profile path.

## Fix
- Backend (worker.js): attachPromoFriendStatus(rows) - one bounded
  query of the viewer's own friendships, sets friend_status
  self/friends/requested/incoming/none per promoted author.
  Exposed as friendStatus + author_friend_status on /api/promoted
  rows and Promote profile cards, friendStatus on profile posts.
- PWA (index.html + app3.js): friends -> disabled "Friends" check
  button; requested -> disabled "Requested"; incoming -> "Accept
  friend request" via respondFriend; none -> "Add friend" unchanged;
  own post -> no CTA. friendsData fallback for older cached payload.
- Mobile (feed_screen.dart): same states; Friends/Request sent
  disabled; incoming accept posts /api/friends/respond and flips to
  Friends; fresh payload status adopted on update; normalize keeps
  friendStatus. Version 0.3.50+53 everywhere, workflow v0.3.50,
  new test added to CI list, --no-tree-shake-icons untouched.

## Tests (offline, no live data, no quota)
- Web new suite tests/promote-add-friend-friends-build160.test.js:
  16/16 PASS (card executed in both index.html and app3.js copies,
  all five states + fallback, worker wiring, markers, zero em dash).
- Web full suite: all 41 test files PASS.
- Mobile new test/promote_add_friend_friends_test.dart: 6/6 PASS
  (widget: Friends disabled/no request sent, Request sent, Add
  friend sends then locks, incoming accept becomes Friends,
  normalize keeps status, version markers).
- Mobile neighbouring Promote suites: 55/55 PASS (promote_card,
  promote_display, promote_profile_posts, home_official_promote,
  promote_duplicate, promote_free_zenas).
- flutter analyze feed_screen.dart: info lints only, 0 errors.
- Build160 zip: middleschools-build160.zip, 115 files, 6,484,801
  bytes, SHA-256
  3e9c657d5ea9b8e59985eb6cf071da4f2920edd7356e972ce340a492705feb4d,
  markers + friendStatus verified inside, zero em dash.

## Owed after approval
Browser deploy build160 + bulk push/release v0.3.50 same signing,
then signed-in PWA check (friend viewer sees Friends on the live
add_friend promotion Home/School/Class/Promote profile, console
pass/fail) and Zenas phone proof on v0.3.50.
