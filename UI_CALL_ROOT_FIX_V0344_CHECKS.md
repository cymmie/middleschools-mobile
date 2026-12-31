# Mobile call root fix v0.3.44+47 checks (held, not deployed)

Status: held only. No push, no deploy, no release. Phone proof owed.
Version bumped to 0.3.44+47 in pubspec, workflow, app footer,
settings strings and every test that asserts the current version.
Two historical comments (profile_screen, feed_screen) still say
v0.3.43 because they date the Promote profile fix; they are not
version strings.

## Symptom

Mobile voice and video calls ring, sit on Connecting, and never
hear, see or show camera. The PWA joins the same room with the
same backend, same participant token and same
group_call_participant preset, so backend, token and preset are
not the fault. The fault is mobile join sequencing and native
session teardown in realtimekit_core 0.1.6.

## Root cause trace

1. SDK init callbacks are dead. In realtimekit_core 0.1.6
   `RealtimekitClient.init()` awaits the platform init and never
   forwards onSuccess or onError. Anything armed inside
   onSuccess never arms.
2. The real join signal is the room listener
   onMeetingInitCompleted. That event sometimes never arrives,
   especially on a repeat call in one app session, because the
   previous session left native listeners behind: dispose only
   called leaveRoom. cleanAllNativeListeners had been removed
   after it once landed after the next call registered its
   listeners and stripped that call's init-completed event.
3. The previous workaround overcorrected. A periodic 2s timer
   called joinRoom up to 12 times, starting before init
   completed, and reopened stalled joins every few seconds.
   Joining before native init completes is dropped or wedges
   the native singleton, and the rejoin spam kept it wedged:
   ringback and Connecting on screen, no media published or
   received, camera never on.
4. Self-view could also stay on the avatar: meeting was assigned
   without a rebuild, so the self VideoView only appeared at the
   next unrelated setState, and the pre-init platform view was
   never rebound after join.

## Fix

- CallJoinGate rewritten to the SDK contract, the same one the
  PWA follows: join only after onMeetingInitCompleted.
  - One escape only: a single long-stop join after 10s if
    init-completed never arrives. No periodic timer remains.
  - Retry only on explicit join failure, max 3 attempts total,
    backoff 1s then 2s from the gate.
  - A stalled join (no success, no failure) waits the full 12s
    stall window, then gets exactly one retry. A second stall
    fails the call plainly instead of spamming joinRoom.
  - A stray retry tick joins nothing: retries only fire when an
    explicit failure armed them.
  - If the long-stop path burned its attempts before the real
    init-completed finally arrives, that signal resets the
    count and joins properly. Pre-init failures never latch the
    gate shut.
- call_screen timers updated to match: one long-stop timer, one
  stall timer per attempt, failure retry on gate backoff. The
  old joinFallbackTimer is deleted.
- Stage logging to the existing /api/client-errors endpoint via
  logCall, with elapsedMs since init started: init-started,
  init-completed, join-attempt (with via=init-completed,
  long-stop, failure-retry or stall-retry), joined, failed.
  A stuck call now shows exactly which stage it died at.
- Teardown serialized: dispose removes Dart listeners, then
  inside the static _teardown future runs leaveRoom, then
  cleanAllNativeListeners(), then await release() (2s timeout).
  Leave success, error or 3s timeout all reach clean and
  release. The next call waits on _teardown (bounded 6s) before
  init, so clean can no longer land after the next call
  registered its listeners. That race was why clean was removed;
  serialization is what makes it safe to restore.
- Self-view: meeting assignment now rebuilds immediately and a
  video call forces videoMode, so the video layout and self
  VideoView show as soon as the meeting exists and video is on,
  before any remote joins, for outgoing and incoming video.
  The self VideoView is keyed on joined so the native platform
  view rebinds once media really joined instead of staying on
  the pre-init surface. Same in group tiles.
- Publish check extracted to publishMedia(): runs on join with
  permission warnings, and again at 800ms and 2s, honouring
  start-muted and turn-off-video. It deliberately does not run
  from the self audio/video listener: muted and videoOn mirror
  that listener, so re-enabling there would fight the student's
  own mute and camera-off choices.

## Tests run (offline, this machine)

- flutter analyze on call_screen, call_join_gate and the gate
  test: no errors or warnings, 7 pre-existing style infos.
- flutter analyze --no-fatal-infos --no-fatal-warnings (CI
  form, whole repo): exit 0, 417 pre-existing infos.
- flutter test test/call_join_gate_test.dart: 10/10 passed.
  Covers init callback never joins, join once on
  init-completed, no pre-init join except one long-stop,
  long-stop suppressed after init-completed, max 3 attempts
  with 1s/2s backoff, one stall retry then stop, stall bounded
  by max attempts, init-completed after long-stop failures
  still joins, no double join, and source wiring (no periodic
  rejoin, serialized clean plus release, stage logs, self-view).
- Full CI test list from .github/workflows/build.yml (44 test
  files): 361/361 passed.
- Zero em dash in changed files (checked by grep).

## Honest limits

- Offline proof only. Nothing here proves a real phone call.
  Phone proof still owed before any release claim: outgoing
  and incoming voice, outgoing and incoming video (hear, see,
  self-view, remote video), group call, and critically a
  second call in the same app session after hanging up the
  first, which is the repeat-call path that lost
  init-completed.
- SDK 0.1.6 hang risk stands. Community reports say a second
  init can hang after leave plus release because the native
  singleton is not recreated. This build follows the SDK docs
  (clean native listeners when the session is done, release
  the meeting) inside serialized teardown, but only the
  second-call phone test proves release is safe here. If that
  test hangs, the stage log will show init-started with no
  init-completed and no joined, and release is the first
  suspect to drop while keeping clean.
- cleanAllNativeListeners returns void in the 0.1.6 Dart
  wrapper, so its platform work cannot be awaited directly.
  Serialization orders it before the awaited release and
  before the next init, but cannot prove every native
  listener finished cancelling. The 10s long-stop is the
  backstop if an init-completed is still lost.
- If init-completed is lost, the call now connects late (one
  join at 10s) instead of never, but the 25s connect timeout
  can still declare failure before a stall retry completes.
  A late join after that message recovers through onJoined.
  Widening the connect timeout was left alone to keep this
  change minimal; revisit with phone timings and stage logs.
- Stage logs post to /api/client-errors per stage, a handful
  of small requests per call. That is the existing endpoint
  and kind, no new quota surface beyond a few posts.
