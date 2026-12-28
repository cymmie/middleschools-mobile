# NovaBase call interface built - v0.3.32+35 (2026-12-28, not pushed)

Reference: actual segz7448/novabase images
ui-evidence/novabase-actual/personal-one-to-one.jpg and
personal-group-voice.jpg. Evidence sheet:
ui-evidence/novabase-call-built-sheet.jpg (reference images plus
built/tested checklist; not a phone screenshot).

## Built
- Voice 1-to-1 exact structure: near-black, name top centre,
  status/timer under, minimise top-left circle, add participant
  top-right, big circular real peer avatar centre, floating island
  More, Video, Speaker (white active), Mute, red End, no labels.
  Old Premium header, self card, HD/Voice pills removed.
- Video 1-to-1: remote full screen, name/timer top centre,
  minimise/add corners, self-view lower right with camera swap and
  controls button (video on/off, flip, participants, reactions),
  island Speaker, Mute, red End.
- Incoming: same dark structure, big avatar, name, Incoming
  voice/video call, red Decline left, green Accept right only while
  ringing, real Start muted and Turn off video preferences.
- Group voice/video: title/timer top centre, minimise/participants,
  real RealtimeKit participant tiles (self included), coloured
  names, active-speaker blue outline and waveform, muted marker,
  heart/thumbs-up reactions over SDK broadcast, island More Video
  Speaker Mute End. Group also when 1-to-1 grows past one remote.
- Minimise keeps the live call in a root overlay pill (meeting,
  ringback, polls, timer survive), tap returns, mute/end and
  Accept/Decline in pill, Android back minimises, duplicate screen
  returns to live call.
- Add participant real: friends list posting /api/call/invite.
  Participants sheet lists real joined students. No dead buttons.
- Caller ping ringback, Calling then Ringing only on server
  ringing, both-ends join gate/timer, mic/video republish, speaker
  routing, 25s connect timeout, 45s ring timeout preserved.

## Lite video/avatar/advert + FCM (audit fixes included)
- Story/chat video stream-first Range (no whole-file download),
  story timer only while visible, chat/Assistant/avatar video
  compressed LowQuality 24fps on phone, oversize refused after
  compression, cache poisoning fixed, Promote advert bundled logo,
  duplicate killed-app alert fixed, FCM token invalidated on
  logout, all image decodes capped.
- FCM GitHub Secret workflow: secrets.FCM_SERVICE_ACCOUNT in
  deploy-backend only, shape/project validated without printing,
  synced to Cloudflare Pages production secret, never repo/APK.
  Caveats: secret value must be added in GitHub Settings by
  browser; Cloudflare token needs Pages Edit; Pages secret takes
  effect on next deployment.

## Tests three times (2026-12-28)
- Node run 1/2/3 each: lite-audit 70/70 PASS, lite-call-advert
  21 PASS, video-autoplay 44 PASS, feed-media PASS.
- Flutter run 1/2/3 each: novabase_call + call_join_gate +
  video_call_state + lite_call_advert + lite_video +
  notification_push = 44/44 All tests passed.
- flutter analyze call screen + novabase test: no errors.
- Known pre-existing: profile_rectify_test 5 failures in full CI
  list (Add Friend finder), untouched by this work.
- Zero em dashes in changed files.

## Not done / owed
- Not pushed, not released. Approval first.
- Real-phone proof: caller ping, both hear/see voice and video,
  incoming Accept connects, group tiles/speaker/reactions, invite
  into live call, minimise during live media, video/avatar
  autoplay and data rate, advert display, exactly one killed-app
  notification, logout stops alerts.
- Incoming avatar before join may show initials (push payload has
  no avatar; SDK picture fills after join).
