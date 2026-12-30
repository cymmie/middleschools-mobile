# Promote sponsored card checks (mobile v0.3.41+44, 2026-12-30)

Held batch. Nothing pushed, deployed or released.

## What Zenas reported

PWA School/Class Promote card: Like showed no count, the
Promote profile was not clickable, and an empty
Advertisement card sat split adjacent to it. Mobile had the
same shape: PromotedCard and SponsoredCard inserted back to
back in the same Home/School/Class slot, visibility
promotions had no action row at all, Like had no count and
no Liked label, and the Promote header was not tappable.

## Mobile fix

1. ONE Promote card (`lib/features/feed/feed_screen.dart`
   PromotedCard). The header avatar and name are one tap
   target (key `promote-profile-header`, semantics "Open
   Promote profile") opening the Promote profile with
   `promote_account_id` from /api/promoted when the backend
   sends it, and by the name Promote when it does not, so an
   older payload still opens the profile.
2. Internal promotions show the original post counts row
   (likes, comments, shares from /api/promoted, zero when an
   older payload omits them) and Like/Comment/Share with
   counts on every purpose, visibility included. Like shows
   "Like N" or "Liked N" from `myReaction`, toggles the
   ORIGINAL post reaction (POST /api/posts/:id/react,
   reaction love), updates instantly, reconciles count and
   state from the server response, reverts on failure, and
   a double tap sends one request. Unlike does not fire a
   second promote like event.
3. Every purpose has a working action, internal and
   external: visibility and like (Like/Comment/Share
   internal, Like/Share plus Visit when a link exists
   external), click and visit (link, else author profile
   internal, else WhatsApp or Promote profile external),
   message (DM directly internal, WhatsApp/link external),
   add_friend (friend request internal with Request sent
   lock, link/WhatsApp external). View and action events
   still report /api/promote/event.
4. Advertisement SponsoredCard is in a separate slot, never
   adjacent to PromotedCard: Promote after the 2nd post,
   Advertisement after the 4th, alternating with real posts
   between them in Home, School and Class, at the same
   overall density as the old adjacent pair. One card per
   slot (`msFeedCardSlots`); a short feed under 2 posts gets
   exactly one card at the end. Ads stay ON: a Promote slot
   with no eligible promotion left shows the Advertisement
   card instead. The Smart Link still opens only from Learn
   More inside the Sponsored card, never a popup.
5. Version v0.3.41+44 everywhere: pubspec, drawer, Settings,
   workflow UI-evidence zip and release names, version
   tests. `--no-tree-shake-icons` kept on both release
   builds.

## Tests

- New `test/promote_card_test.dart` (22 tests), added to
  the CI test list in `.github/workflows/build.yml`: slot
  plan separation and ads-on fallback, payload fallbacks,
  counts row and Like/Liked toggle with server count
  winning on and off, already-liked state, older payload
  without counts or promote id, like failure revert, like
  double-tap lock, header profile by id and by name,
  comment and share, internal click/visit/message/
  add_friend, external visibility/like/click/visit/
  message/add_friend, Sponsored Learn More only, School
  feed slot order by scrolling, source and version gates,
  zero em dashes.
- Updated `test/feed_post_rectify_test.dart` slot
  expectation to the separated positions, and the version
  assertions in the eight existing version tests.
- `flutter analyze --no-fatal-infos --no-fatal-warnings`
  (CI form): exit 0. Changed files carry no errors or
  warnings; the 4 infos left in feed_screen.dart predate
  this change.
- Full CI test list from build.yml (39 files): 319 tests,
  all passed, run locally with
  `~/workspace/lang/flutter/bin/flutter`.

## Honest limits

- Offline widget proof only. No live backend call, no real
  phone proof, and the new /api/promoted fields
  (promote_account_id, likes, comments, shares, myReaction)
  were tested against a fake payload in that shape, not
  against the deployed backend.
- External Like has no original post to react to: it is
  the promote event plus local Liked state, with a count
  only when the payload carries one.
- A short feed with an eligible promotion shows the
  Promote card and defers the Advertisement card to the
  next slot once there are enough posts; the two are never
  stacked adjacent.
- Screenshot goldens regenerate in CI
  (`--update-goldens`); they were not regenerated locally.
