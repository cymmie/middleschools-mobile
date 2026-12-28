# NovaBase call interface - inspected 2026-12-28, design only, no build

Source: github.com/segz7448/novabase, default branch `novabase`, call section:
- docs/calls.md, docs/calls/templates.md (Personal Call), docs/calls/starter.mjs
- docs/calls/images/personal-one-to-one.jpg, personal-group-voice.jpg

## Exact Personal Call structure found
Voice one-to-one: dark screen, name top centre, timer/status under name,
Minimize top-left circle, Add participant top-right circle, big circular
portrait centre, bottom floating island: More, Video, Speaker, Mute, red End.
Video button = opt-in move to video, does not turn on other person's camera.
More = Share screen where supported (replaces camera video).

Video one-to-one: other person fills display, name+timer top centre,
Minimize/Add participant top corners, small self-view lower right with
camera swap + effects controls beside it, bottom island visible controls:
Audio route, Mute, red End.

Group voice: title+timer top centre, Minimize top-left, Participants
top-right, 3x3 avatar tiles, coloured names, active speaker blue outline +
waveform, muted marker, reactions, bottom island More, Video, Speaker
(white when active), Mute, red End. Group video = video/avatar tiles.

Incoming: image pending in repo. Planned: who is calling, voice or video,
answer/decline, start muted, answer video without sharing camera; choosing
a preference does not answer or grant mic/camera. No OS lock-screen claim.

States: Calling = server accepted invite. Ringing = receiving client
acknowledged presenting incoming call (push sent is NOT ringing).
Connecting = answer won, media setting up. Connected = media ready.
Reconnecting, Ended with reason (normal/declined/expired/never connected).
Dismiss stale offers on cancel/expire/answered elsewhere. One accepted
answer across eligible devices. Minimizing preserves call; PiP where supported.

Starter code note: starter.mjs is plain DOM buttons (Voice/Video call,
Cancel or hang up, Answer voice/video, Decline, Mute mic, Camera off/on,
Flip camera, Share screen, Audio output, PiP, Minimize video) - the
illustrations above are the design reference, not the starter rendering.

## MiddleSchools presentation
Sheets: ui-evidence/novabase-call-structure-sheet.jpg (voice+video),
ui-evidence/novabase-call-group-incoming-sheet.jpg (group+incoming+states).
MiddleSchools names used; structure/order copied exactly. No build, no push.
Open choice for Zenas: video island in NovaBase has no Video-off button
visible - keep exact, or add Video toggle for MiddleSchools?

## Implemented in mobile v0.3.32+35 (2026-12-28, unpushed)

call_screen.dart rebuilt exact to the two images: voice, video,
incoming and group voice/video layouts; island order More, Video,
Speaker (white active), Mute, red End (video one-to-one Speaker,
Mute, End); no island labels; old Premium header, self card and
HD/Voice pills removed. Peer avatar wired from DM chat rows, SDK
participant picture as fallback. Minimise reparents the live call
body by GlobalKey into a root overlay pill and pops the empty
route, so the meeting, ringback, polls and timer survive; tap the
pill to return; Android back minimises; a duplicate screen for the
same call returns to the live one. Add participant uses the real
friends list and /api/call/invite; group tiles use real
RealtimeKit participants with active-speaker outline and waveform,
muted marker, coloured names and broadcast reactions. Incoming
start-muted and turn-off-video preferences shape the join media.
Signalling, ringback ping, Calling to Ringing on server ringing
only, both-ends join gate, republish, speaker routing and connect
timeout preserved. Tests: test/novabase_call_test.dart (layout,
island order, header, timer, grid, colours, dedupe, preferences,
minimise widget proof). Unproven on a real phone: group tiles with
real participants, active speaker event, broadcast reactions,
invite ringing, minimise during a live media call.
