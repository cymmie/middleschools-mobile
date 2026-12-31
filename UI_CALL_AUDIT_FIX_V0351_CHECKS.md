# Call audit fix v0.3.51+54 checks

Held, not pushed or released. Not rectified until Zenas phone proof.
Audit source: full mobile call stack audit of v0.3.50+53 (commit 66d4aab)
against realtimekit_core 0.1.6 source. Every critical, high and medium
item below is fixed in the mobile tree.

## Critical
1. applySpeaker verification dead code: timeout resolved normally and
   latched completed=true, so getSelectedAudioDevice never ran. Now a
   timeout is a failure path and only the selected device (or a genuine
   completion) verifies via speakerRouteVerified in call_logic.dart.
2. Cancel during /api/call/start leaked a live call, ringback, poll
   timer and a disposed _active entry. start() now aborts when ended/
   unmounted/disposed after the POST, ends the server call, and does
   not register, poll, ring or join.
3. prepareIncoming/accept deadlock and races: gate gains markInitFailed
   and reset; init failure while held blocks every join path and is not
   overwritten by meeting!=null; Accept discards the dead meeting, cleans
   its native listeners (bounded) and resets the gate before the fallback
   join; quick Accept no longer aborts pre-connect into a second serial
   join; prepared Accept awaits the permission prompt before joining and
   republishes after Allow.
4. Remote VideoView rebind spam/crash: one timer schedule per participant
   (previous cancelled), cancelled on leave/video-off/dispose, each tick
   re-checks remotes + joinedIds + latest snapshot membership before
   recreating the platform view the native factory force-unwraps.
5. Foreground incoming notification race: app-open FCM and the incoming
   check no longer post the insistent notification at all; the call
   screen rings natively, so nothing lands after the cancel.

## High / medium
- Declined/no_answer: terminal handler sets ended, cancels connect
  timeout/polls/elapsed, stops ringback, shows the plain status and
  closes after 1.4s; connect timeout also refuses to overwrite terminal.
- Caller ringback stops and timer starts when the peer participant joins
  the room (mergeRemote and stream), not up to 12s later on poll fallback.
- Self-view key includes selfVideoConfirmed in 1:1 and group tiles, so a
  camera that starts on a publish retry rebinds instead of staying blank.
- Dispose during m.init: native listener clean retries up to 5 times
  while SDK event channels settle, instead of one LateInitializationError
  leaking dead listeners.
- Incoming status poll no longer skips when lifecycle is not resumed:
  caller hang-up stops ringing with screen off/locked.
- Call-cancel push handler: isCallCancelKind kinds cancel the insistent
  notification in background/killed isolate and close the ringing screen
  in foreground. Note: the backend does not currently send a cancel
  push on /api/call/end, so killed-app cancel still relies on ringUntil
  until a backend build sends kind call_cancelled; handler is ready.
- Notification Decline while app open closes the ringing screen at once
  via callCancelledMeetingId, not at the next poll.
- toggleVideo with camera denied reverts state and warns, never flips
  into a non-publishing video state.
- Add-participant premium uses msIsPremiumUser (admin/official and all
  premium spellings), not verifiedUntil milliseconds only.
- Ringback respects silent/vibrate ringer mode and scales with media
  volume capped at 70, mirrored by ringbackVolumePercent.
- Stage logs batched through CallLogBatcher: one client-errors POST per
  flush (5s periodic, joined/failed/media-ready immediate, cap 12,
  flush on end/dispose) instead of 10-25 POSTs per call.
- Participants snapshot merge is timestamp-aware: fresh listener flags
  survive a stale snapshot for 2s, older flags clear when the snapshot
  says muted/camera-off; departed peers retained at most 5s.
- MainActivity permissions: video flag travels per request (no shared
  mutable field), result cleared before completion, request failure
  clears state and drains the queue.
- Group chat header exposes voice and video call buttons.

## Tests (behavioural, not source-string)
- New test/call_audit_fix_test.dart, 21 tests, added to CI list:
  speaker verification, outgoing abort, gate hold/failure/reset,
  snapshot flag merge and retention, cancel kinds, terminal status,
  video permission, premium spellings, ringback volume, log batching,
  version/workflow.
- Call suites: audit + join gate 31/31; wider call/push set passed after
  one stale self-view key assertion updated.
- Full CI test list (52 files): 431/431 passed locally.
- flutter analyze on changed Dart: 0 errors, 0 warnings (info lints only).
- Zero em dashes in changed files. Version 0.3.51+54 everywhere,
  workflow v0.3.51, --no-tree-shake-icons untouched.

## Owed after approval
Bulk push/release v0.3.51 same signing, then real-phone proof: cancel an
outgoing call instantly, decline from notification, caller hang-up while
receiver locked, speaker/earpiece toggle both ways, second/third call
same session, video toggle with camera denied, group video call from
header, silent-mode ringback, both hear/see, Connecting timed.
SDK 0.1.6 remains discontinued; backend cancel push still owed.
