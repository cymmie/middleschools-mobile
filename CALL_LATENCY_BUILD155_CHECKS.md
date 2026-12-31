# Build155 PWA call latency - checks and evidence

Date: 2026-12-31 (Africa/Lagos). HELD ONLY. Not deployed, not
pushed, not released. No live API/D1 calls, no real data touched.
Mobile app code not changed (mobile calls are a separate problem).

## Report from Zenas

PWA voice/video calls connect well, but lag 3-5 seconds: he does
something, sees it himself in about 1 second, the peer gets it
3-5 seconds later.

## Root cause found in code

showCall (index.html, mirrored in app3.js) called Client.init with
defaults audio true, video camOn, and mediaConfiguration carrying
ONLY audio constraints. No video constraint at all, so the
group_call_participant preset quality decided the camera size.
In the bundled RealtimeKit 2.2.0 quality table, hd means
1280x720 at 30fps and fhd means 1920x1080 at 30fps. On Saki data
that is a heavy uplink: more encoding work on the phone, more
bytes per frame, deeper queues before the peer sees movement.
Simulcast, if the preset enables it, multiplies that by sending
several layers (full, half, quarter) at once, which Cloudflare
docs say to turn off for 1-to-1 calls.

## Fix (build155)

- callVideoConstraints(): width ideal 640, height ideal 360,
  frameRate ideal 24, passed as mediaConfiguration.video beside
  the unchanged audio constraints. Ideal, not exact, so a camera
  that cannot do 640x360 still opens at its closest mode.
  Verified in the bundled realtimekit-browser.js 2.2.0, not
  guessed: getVideoConstraints reads width/height/frameRate
  ideal values from a mediaConfiguration.video object. The cap
  applies at join and when the camera is turned on mid-call.
- Simulcast off for 1-to-1 only: overrides
  {simulcastConfig:{disable:true}} when the call is not a group
  call and not an invited multi-party join. Also verified in the
  bundle: Client.init stores overrides, and the webcam producer
  skips simulcast encodings when simulcastConfig.disable is true
  ("Simulcast disabled for webcam producer"). Group calls pass
  overrides {} and keep simulcast, so the SFU can still serve a
  smaller layer to a weak receiver.
- Markers bumped 154 to 155 everywhere consistent:
  Build 2026-12-31.155, ?v=20261231155, middleschools-v155
  (index.html, index.min.html, app2.js, app3.js, worker.js,
  sw.js, and the marker checks in 14 existing test files).
  Historical Build154 comments and the build154 checks file were
  left as history. Zero em dash in all changed files (checked
  index.html, index.min.html, app.js, app2.js, app3.js,
  worker.js, sw.js, style.css, new test: 0 each).

## Honest limits - what this does NOT prove or fix

- Latency is also network: uplink/downlink quality in Saki, SFU
  distance, jitter buffer and phone encoding all add delay. This
  fix removes the self-inflicted part (oversized camera plus
  simulcast layers). It cannot promise a number of seconds.
- Voice-only lag: with the camera off there is no video to cap
  and no webcam simulcast, so this change does little for a
  voice-only call. If voice-only still lags 3-5s after build155,
  the next suspects are network and the preset audio settings
  (bitrate/DTX), not this code.
- Preset check still owed in the Cloudflare dashboard:
  group_call_participant video quality and simulcast setting.
  Build155 overrides both for 1-to-1 PWA calls, but group calls
  still follow the preset, and the preset value is what mobile
  and any other client get. Nobody has read it yet.
- If a participant is added mid-call to a 1-to-1 call, that
  producer stays single-layer (simulcast was off at join). The
  call still works; the SFU just has one layer to serve.

## Tests

New: tests/call-latency.test.js - 18/18 PASS. Exact 640x360/24
in index.html and app3.js, audio constraints unchanged,
simulcast disable only under oneToOne (group/invited excluded,
no unconditional disable), the overrides/simulcastConfig and
video-ideal APIs proven present in the bundled SDK, build155
markers everywhere, no build154 marker left in code, zero
em dash.

Call-related existing tests PASS: call-audio, video-call-state
10/10, call-push-fix, lite-video-fcm-callpoll,
realtimekit-comment-reactions.

Full suite: all 36 tests/*.test.js files PASS, 0 fail.
Syntax: node --check worker.js, app.js, app2.js, app3.js,
sw.js and the extracted index.html inline script - all OK.

## Zip

middleschools-build155.zip in ~/workspace/middleschools -
115 files, same file list and order as middleschools-build154.zip
(compared programmatically), _worker.js identical to worker.js
(sha256 9a0d83012e438e22322b50a1143cc922ec58e0dfa8fe60faf9f192e0086c8b61),
index.min.html not in the zip (same as build154). Markers and
the video cap / simulcast code verified inside the zip.
Size 6,481,150 bytes.
sha256 bc0e4556b42e844716309943a56dd26b558caff5c610785f3ad835d58ccdfc36

## Proof still owed (not done)

- No deploy. After Zenas approves and it is deployed: signed-in
  live browser check (Home/School/Class/Chats/Friends plus
  console) per the standing rule.
- Real 1-to-1 video call proof: two devices, wave/hand test,
  measure peer delay before/after; also a voice-only call and a
  group call to confirm group simulcast path still connects.
- Cloudflare dashboard read of the group_call_participant
  preset (quality + simulcast) - needs the browser/dashboard,
  not done here.
