# Correction 2 call history cards - build156 + v0.3.44 checks

Date: 2026-12-31 (Africa/Lagos). HELD ONLY. Nothing deployed,
pushed or released. No live API/D1 calls, no real data touched.
Mobile version stays 0.3.44+47 (same held batch as Correction 1
call root fix); PWA/backend markers bumped 155 to 156.

## What Zenas showed

PWA DM with Nathan: Missed voice call / Tap to call back,
Voice call 0:31, own Video call 0:08, Missed video call /
Tap to call back / Record video note. Correction 2 is that
interface on both surfaces.

## Root cause found

- PWA already rendered call cards, but with faults: a ringing
  or still-connected call painted as Missed / No answer,
  Record video note also appeared on outgoing unanswered
  video, and the raw kind string reached an inline handler.
- Mobile had no call cards at all: DmScreen never fetched
  /api/calls and never merged calls into the timeline.
- Backend /api/calls returned every call unbounded, including
  ringing, with duration 0 for legacy answered rows.

## Fix

Backend (worker.js):
- /api/calls returns terminal calls only (declined, no_answer,
  or answered with ended_at), latest 100, oldest-first.
- kind normalised to voice/video; duration falls back to
  ended_at minus answered_at; answeredAt/endedAt included.

PWA (index.html + app.js mirror, build156):
- Missed incoming voice/video: Missed voice/video call,
  Tap to call back, tap starts same-kind call.
- Record video note only on missed incoming video.
- Answered: Voice/Video call with real duration (0:31, 0:08).
- Outgoing unanswered: No answer, no tap, no record button.
- Kind normalised before any inline handler.

Mobile (chats_screen.dart, v0.3.44):
- Pure helpers callCardTitle/Subtitle/Missed/
  CanRecordVideoNote, formatCallCardDuration, and
  dmTimelineItems merging messages + call cards in stable
  chronological order.
- CallHistoryCard widget matching the screenshot content in
  the mobile bubble style: icon circle (red when missed),
  title, subtitle/duration, clock, Record video note divider
  button on missed video only. Record tap never calls back.
- DmScreen fetches /api/calls?peerId= in parallel with
  messages (8s bound, failure keeps cards on screen), caches
  cards on device, paints cache first, day label and empty
  state account for cards, new card follows scroll like a
  new message.
- Tap missed card opens CallScreen same kind; returning from
  any DM call (header buttons or callback) reloads history
  so the finished call lands as a card.
- Record video note: native camera pickVideo, max 60 seconds,
  then the existing compressed chat upload + plain send.
  Permission failure shows a plain message, sends nothing.

## Tests

- New backend tests/call-history-cards.test.js 20/20: executes
  real callBubbleHTML from index.html and app.js (missed
  voice/video, tap back, record gate, answered durations,
  outgoing no answer, kind injection), backend terminal/
  bounded/duration checks, build156 markers, zero em dash.
- Full backend suite: 37/37 test files pass.
- New mobile test/call_history_cards_test.dart 7/7 (added to
  CI list in .github/workflows/build.yml): titles/subtitles/
  record gate, durations, kind normalisation, timeline merge
  stability, widget tap-back vs record separation, answered
  card no actions, DM wiring source checks.
- Full mobile CI list: 45 files, 368 tests, all passed.
- flutter analyze changed files: 0 errors, 0 warnings
  (pre-existing style infos only).
- node --check worker.js and app.js clean. Zero em dash in
  changed shipped files.

## Zip

middleschools-build156.zip in ~/workspace/middleschools -
115 files, same list and order as build155, _worker.js
identical to worker.js, build156 markers verified inside,
no build155 marker left. Size 6,481,551 bytes.
sha256 c58dd3df557a633c04043d8b8ed47c148450f276476f0012f6725c55abd59cda

Evidence sheet (labelled offline evidence, not a phone
screenshot): ui-evidence/call-history-cards-build156-v0344-evidence.png

## Honest limits / proof owed

- Offline proof only. After approval: deploy build156,
  release v0.3.44 same signing, signed-in PWA check
  (Home/School/Class/Chats/Friends + console), then real
  phone: missed voice card, missed video card, tap callback
  both kinds, Record video note sends and plays for peer,
  answered voice/video durations, outgoing no-answer card.
- Group call cards are not included: /api/calls is DM peer
  history, same as the PWA screenshot. Group timeline cards
  would be a separate correction.
- A call answered but never ended (crash, killed app) shows
  no card until it reaches a terminal state; no fake duration
  is invented.
- Declined incoming shows as Missed, matching existing PWA
  behaviour in the screenshot flow.
