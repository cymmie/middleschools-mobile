# Correction 16 checks (since v0.3.18) - evidence before release

Prepared mobile v0.3.19+22 and PWA build 2026-12-27.120
(service worker middleschools-v120). Release-gated: nothing is
deployed or released until Zenas approves the evidence. CI is
dispatched with release=false only.

## 1. Silent calls - mobile join gate
- Root cause: realtimekit_core `init()` fires its Dart onSuccess
  callback when the native method-channel call returns, before
  native init finishes. The reliable signal is
  `onMeetingInitCompleted`. Joining from init onSuccess called
  joinRoom() on a client that was not ready, the join was
  dropped, and a join-once guard then blocked the real join.
  The phone never entered the room: no audio or video published
  or received, silence at both ends, voice and video, against
  mobile and PWA.
- Fix: `lib/features/calls/call_join_gate.dart` is the single
  decision point. Init onSuccess alone never joins; join starts
  exactly once on init-completed (or a long fallback timeout if
  that listener never fires); a failed early join re-opens the
  gate instead of latching shut; retries are bounded (3).
- Test: `test/call_join_gate_test.dart` (in the CI test step)
  covers init-callback-never-joins, join-once on init-completed,
  early-failure re-open, bounded retries, fallback rules.

## 2. Silent calls - PWA caller joins while ringing
- Root cause: the PWA caller only joined the media room after
  the call was answered, and participant/track listeners were
  bound after join, so the peer who was already in the room
  could be missed and no remote audio track was attached.
  Remote video also carried sound, so autoplay policy could
  block it.
- Fix: caller joins while ringing
  (`showCall(...,{ringing:true})`, no join-after-answered path);
  participantJoined and peer handlers bind before
  `await meeting.join()` and are deduped per peer; remote and
  grid video are muted with sound on a dedicated audio element;
  a blocked audio play() retries on the next tap in the call.
- Test: `middleschools/tests/call-audio.test.js` - 8/8 PASS
  (caller joins while ringing, no old path, listeners before
  join, dedupe, muted remote/grid video, play retry, no em
  dash). The same markers were verified in the regenerated
  minified splits (the retry comment is stripped by the
  minifier; the pointerdown retry code is present).

## 3. Home algorithm seqprob-v1 + mobile epoch adoption
- Worker: per-user rotating sequential probability. Each post
  gets a positive weight (recency at epoch start, own/friend/
  school/class affinity, quantized engagement, media); order is
  a weighted sample without replacement (exponential race,
  key = ln(u)/w) with u seeded by student + epoch + post.
  Same student and epoch gives the same sequence on PWA and
  mobile; a different student or the next 4-hour epoch (aligned
  to Africa/Lagos midnight) gives a fresh draw. Pinned posts
  and the new-student official post stay deterministic first;
  no author twice in a row where avoidable. The candidate pool
  keeps friend and own posts in the draw instead of only the
  newest posts overall. Response carries feedEpoch and
  feedAlgorithm "seqprob-v1".
- Mobile root cause: silent sync always merged into the visible
  order, freezing the first-load sequence for the whole session
  so epoch rotation never reached the phone. Fix:
  `shouldAdoptFeedOrder` merges only within the same epoch;
  an epoch rollover or an explicit load/pull-to-refresh adopts
  the new server sequence; School/Class (no epoch) keep merging.
- Tests: `tool/test-feed-media.mjs` PASS - seqprob-v1 marker,
  same student/epoch identical sequence, different student
  different draw, pinned first, friend slice reaches the 60
  despite 200 newer stranger posts, no same author twice in a
  row, and measured sequential probability over 3000 epochs
  (friend weight 3.2 first about 61.5 percent, each stranger
  about 19.2 percent). Dart epoch-adoption cases are in
  `test/feed_post_rectify_test.dart` (CI test step).

## 4. /media Range + avatar/video
- Root cause: /media ignored the Range header and streamed
  chunked with no content-length, and a video stored with a
  wrong type was served as image/jpeg. Phone players
  (ExoPlayer) send Range and need content-length/content-range;
  a phone-recorded MP4 with its moov atom at the end could not
  be prepared, so post videos showed a black box and a video
  profile picture stayed a blank tinted circle.
- Worker fix: single-range parser (RFC 9110) with 206 +
  content-range/content-length/accept-ranges, suffix ranges,
  416 for unsatisfiable, HEAD support, and media content type
  from the stored key extension first.
- Mobile fixes: first non-empty of avatar/avatar_key/avatarKey
  (an empty avatar from one endpoint no longer blanks a real
  picture), profile merge never lets a null/empty avatar or
  cover erase a known picture, video avatar/cover render as
  looping video with initials fallback on failure instead of a
  blank circle, cache-bust by media URL, replaced video
  avatar/cover reloads, post media uncropped at its own aspect,
  Home video autoplays unmuted at 60 percent visible (or half
  the viewport for tall portrait video), tagged/mentioned
  people open their profile.
- Tests: `tool/test-feed-media.mjs` Range cases PASS (206
  bytes 900-999/1000 with video/mp4 despite stored image/jpeg,
  suffix -50, 416 bytes */1000, plain 200 with length).
  Dart cases in `test/profile_rectify_test.dart` and
  `test/feed_post_rectify_test.dart` (CI test step).

## 5. Version and split verification (this preparation)
- Mobile bumped to 0.3.19+22 in pubspec.yaml, workflow release
  strings (UI-evidence-v0.3.19.zip, release v0.3.19), and the
  in-app version labels. Historical v0.3.17 comments unchanged.
- PWA build 2026-12-27.120 in index.html and worker.js build
  marker; service worker cache middleschools-v120.
- Splits regenerated from index.html with the existing
  deploy.py split method (rjsmin + csscompressor, three-way
  cut at top-level function boundaries), without deploying:
  app.js, app2.js, app3.js, style.css, index.min.html.
- Verified in splits: build 2026-12-27.120 present, caller
  joins while ringing, no join-after-answered path,
  participantJoined bound before join, peer dedupe, muted
  remote/grid video, audio play retry code.
- node --check PASS: app.js, app2.js, app3.js, sw.js, worker.js.
- Zero em dash in app.js, app2.js, app3.js, style.css,
  index.min.html, index.html, sw.js, worker.js.
- Node tests PASS: middleschools/tests/call-audio.test.js
  (8/8) and middleschools-mobile/tool/test-feed-media.mjs.
- Keys untouched, ads unchanged, no data deleted.

## 6. Phone proof still needed (not proven by CI or node tests)
- Answered voice and video calls with audio heard at BOTH ends:
  mobile to mobile, mobile to PWA, PWA to mobile.
- Sleeping-phone ringing, lock-screen Accept/Decline, and the
  not-available-on-this-device control from the v0.3.15 report.
- Home videos autoplay unmuted on a real phone, post media
  uncropped, tagged/mentioned person tap opens profile, video
  profile picture and banner playing on own and visited
  profiles.
- Feed rotation visible after an epoch rollover on the phone,
  same sequence as the PWA for the same student in one epoch.
- Nothing above is claimed fixed on a phone until Zenas tests
  the approved build; this file is evidence for that approval.
