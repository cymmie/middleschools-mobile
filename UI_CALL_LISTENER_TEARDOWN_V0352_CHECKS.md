# Call listener teardown + ringing prepare (held with build161 + v0.3.52+55)

Zenas, 2026-12-31 23:46 Lagos: "Fully clean native listeners after
leaving, serialize teardown and re-register before the next
initialization. Prepare the connection during ringing. Accept
should release the prepared connection rather than start everything
again." Fix together with the audit-17 batch, release all at once.
Nothing deployed, pushed or released by this change; version stays
v0.3.52+55 because that build is still held.

## Verified against realtimekit_core 0.1.6 source (pub.dev)

- SDK `init()` registers ELEVEN native listener channels serially:
  chat, participants, self, recording, polls, data, stage,
  livestream, plugins, waiting room, room
  (`realtimekit_core_android-0.1.6/lib/realtimekit_core_android.dart`
  init, lines 238-383).
- Every native exiting event (leave completed, meeting ended,
  removed, join failed, init failed) calls Kotlin
  `disposeListeners()`, stripping ALL eleven Kotlin listeners
  (`FlutterCoreMethodChannelHandler.kt` lines 54-141), while the
  Dart `_is*NativeListenerAttached` flags stay true.
- `initializeXListener` only invokes the native add when its Dart
  flag is false. A channel never cleaned is therefore never
  re-registered by the next init: second call in one app session
  gets no events on that channel.
- Gap found: the held fix cleaned only room, participants and
  self. The other eight channels (waiting room, polls, recording,
  stage, chat, data, livestream, plugins) kept stale true flags.
- SDK `cleanAllNativeListeners()` on the client wrapper is void
  and drops its future, so it cannot be awaited or serialized.
  The eleven individual `cleanNative*` futures are awaited
  instead. Cleaning a Dart channel cancels its subscription,
  which fires native onCancel removal and resets the flag.
- `remove*EventListener` does not clear the SDK `_addAfter*`
  cache: a listener added before init attached can be attached
  by a later init even after its screen disposed. Disposed-call
  callbacks are now guarded (`_disposed || ended`) so a stale
  callback can never join.

## Fix

1. Fully clean: `CallSdkAdapter.cleanNativeListeners` cleans all
   eleven channels sequentially via
   `cleanAllListenerChannels` (call_logic.dart): passes with
   per-channel guards, one channel throwing (dispose during
   init, late subscription) never skips the rest, failed
   channels retry on the next pass, per-attempt timeout 800ms,
   total deadline 4s, failed channel names returned and logged
   to App-errors as `teardown-clean-failed`. `release()` still
   never called (disposes the once-created native client).
2. Serialize teardown: dispose removes Dart listeners, leaves,
   then full clean inside the chained `_teardown` future (rapid
   second close chains, never overwrites). Leave fallback raised
   3s to 5s so a normal leave settles before clean declares
   teardown done. Next `joinWithToken` waits for teardown
   (bounded 12s, timeout logged) BEFORE creating the client,
   adding Dart listeners and calling init, so init re-registers
   every native listener with all flags reset. Failed
   pre-connect fallback cleanup is serialized the same way and
   awaited before the fresh init.
3. Prepare during ringing: incoming screen starts
   `prepareIncoming()` at once: `/api/call/prepare` token (marks
   nothing answered), permission check without prompting, join
   held via `joinGate.holdJoin()` BEFORE prepared init, media
   off in init, nothing publishes, caller sees no participant.
   Quick Accept awaits the in-flight prepare instead of forcing
   a second serial join POST.
4. Accept releases prepared: `releaseJoinHold()` joins the
   already-initialized room (`accept-prepared`), answered marked
   in parallel, permission prompt only if the ringing check said
   missing and awaited before release. Init still in flight:
   its completion (or the 5s long-stop) joins. Long-stop expired
   during the ring: Accept joins at once. Prepared release can
   no longer be latched shut by spent pre-init attempts.
   Failed prepare: gate reset, dead meeting fully cleaned and
   awaited, then the serial fallback path.

## Tests

- New `test/call_listener_teardown_test.dart` (14 tests, added
  to CI list): all eleven channels sequential in order with max
  concurrency 1; one throwing channel never skips the rest;
  retry pass recovers; hanging channel bounded and reported;
  adapter contains all eleven cleanNative channels and no
  release(); next-init work waits for teardown; rapid second
  teardown chains; screen wiring order wait, create, add, init;
  prepare/Accept gate behaviour (held no join, release joins,
  long-stop during ring, Accept before completion, spent
  attempts, failed prepare reset); prepare wiring hold before
  init, media off, Accept awaits prepare and releases.
- Targeted call suites: 89/89 passed (listener teardown, join
  gate, connecting30, audit17, audit fix, deep audit, root fix2).
- Full CI list locally: 54 files, 464/464 passed.
- Analyze changed files: info lints only, 0 errors/warnings.
- Zero em dashes in changed files.

## Honest limits

- Offline proof only. Not rectified until Zenas phone proof,
  especially second and third call in the same app session
  without force-stop, decline while ringing after prepare,
  caller hang-up while ringing, and Connecting timed from
  pick-up.
- If a clean channel still fails after all passes, its name is
  logged (`teardown-clean-failed channels=...`) and that
  channel may not re-register next init; App-errors decides.
- SDK 0.1.6 remains discontinued; this removes the app-side
  listener/teardown causes, it does not revive the SDK.
