# Call Connecting 30s - v0.3.48+51 + build158

Held, not pushed, deployed or released. Phone proof owed.

## Zenas phone proof on v0.3.47 (2026-12-31)
Both users on camera now, no lag once flowing. Bug: after
picking up, Connecting for over 30 seconds. He asked how
WhatsApp does it and what exactly causes ours.

## Exact cause (source-traced timing stack)
Nothing media-related started until Accept. After pick-up the
receiver ran serially: /api/call/join POST (backend creates
the RealtimeKit participant), permission request, previous
call teardown wait (up to about 6s), SDK init, wait for
init-completed (10s long-stop when that event is lost, a
known realtimekit_core 0.1.6 defect), joinRoom (12s stall
wait before one retry when the first join silently drops),
publish, joined signal only after audio AND video confirm
(6s force fallback), then the caller discovering it on a 2s
status poll. Worst case stacks past 30s of Connecting even
though media, once flowing, has no lag. Encryption/recording
are not the cause: media is RealtimeKit WebRTC (DTLS-SRTP),
not recorded or saved by us.

## WhatsApp mechanism
WhatsApp overlaps setup with ringing: signalling over its
persistent connection, relay allocation and connectivity
checks start when the call is offered, media path is ready
before answer, and Accept mainly starts sending media.
Historically relay-first then peer-to-peer switch, STUN
checks, no waiting for full candidate gathering (trickle
style). We cannot copy their stack on RealtimeKit, but we
can copy the shape: pre-connect during ringing.

## Fix
1. Ringing pre-connect (receiver): while ringing, fetch
   token from new POST /api/call/prepare (build158, marks
   NOTHING answered), check permissions without prompting
   (native checkCallPermissions), wait out teardown, init
   SDK with audio/video OFF and join held in CallJoinGate.
   Nothing publishes, caller sees no participant, before
   Accept. Prepare failure falls back to the old path.
2. Accept: joinRoom immediately (init already completed, or
   long-stop already expired during the ring), mark answered
   in parallel, prompt permissions only if check said missing.
3. Dead waits cut: long-stop 10s to 5s, join stall 12s to 5s,
   timer peer fallback 12s to 3s, joined force 6s to 2.5s,
   joined signal needs audio confirm only (not video),
   caller status poll 2s to 1s while connecting (2s after).
4. Logs: prepare-started/prepared/prepare-failed,
   accept-join, joined acceptToJoinedMs in App-errors.

Expected: Connecting about 1-3s typical, worst bounded
about 8s, instead of over 30s. Not promised: SDK 0.1.6 is
discontinued; if init-completed and join both stall on a
repeat call, App-errors stage + acceptToJoinedMs decides.

## Tests
- New test/call_connecting30_test.dart 9/9, in CI list.
- Full CI list locally: 399 passed; 27 screenshot goldens
  fail locally as before (CI runs them --update-goldens).
- Analyze changed Dart: info only, 0 errors/warnings.
- Backend: new tests/call-prepare-build158.test.js 8/8;
  full backend suite 39 files pass. Build158 markers,
  zero em dash in changed files.
- Version 0.3.48+51 everywhere, workflow v0.3.48,
  --no-tree-shake-icons retained.

## Owed after approval
Deploy build158 and release v0.3.48 together (prepare
endpoint must be live first or Accept falls back safely),
then phone proof: voice/video both directions, Connecting
timed from pick-up, both hear/see, second/third call same
session, decline and caller-hangup while ringing leave no
ghost participant, start-muted/camera-off still honoured.
