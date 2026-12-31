# Call media delay / false permission / remote video / colour - v0.3.46+49

Held, not pushed or released. Phone proof owed.

## Zenas phone proof on v0.3.45 (2026-12-31)
Calls connected. Bugs: no caller/receiver colour on live screen;
about 30s after timer started before either side heard the other;
mic/camera permission said off after he allowed both; receiver
could hear and see Zenas, Zenas could not see receiver. No lag
once media flowed.

## Root causes (source-verified)
1. False permission: realtimekit_core 0.1.6 LocalUserController
   defaults isMicrophonePermissionGranted/isCameraPermissionGranted
   false until a self onUpdate lands. publishMedia(warnErrors)
   warned off those stale flags at join. Fix: Android native grant
   is the only warning truth (callPermissionWarn); SDK flags and
   joined-without-permission events never warn alone. Record-plugin
   fallback only when native gave no answer.
2. 30s media delay: publish enforcement stopped at 800ms/2s while
   enableAudio/enableVideo had not taken under stale SDK permission
   state; media arrived only on SDK slow renegotiation about 30s
   later. Fix: backoff enforcement 0.8/2/4/7/11/16/22/30s, each
   tick no-op once chosen tracks report enabled, plus republish on
   remote join/update. Timer now waits for peer present in room
   (12s bounded fallback), Connecting until then, instead of
   counting silence from local join. getAudioDevices bounded 1s.
   Stage logs added: self-audio/self-video, enable-audio/video
   errors, remote present/audio/video, all elapsedMs to App-errors.
3. Remote video invisible: native RtkVideoView binds participant
   track once at creation, refresh only on focus. View created
   before track arrival stays black. Fix: remote view epoch rekey
   at 1.2s/3.5s/8s after remote video first seen (1:1 and group),
   recreating platform view against arrived track.
4. Colour: peer name and big-avatar ring use stable callNameColor
   (same palette as group tiles); self-view border own colour.

## Tests
- New test/call_media_delay_test.dart 6/6, added to CI list.
- Call suites 45/45. Full CI list 47 files, 379/379 passed.
- Analyze changed files: info lints only, 0 errors/warnings.
- Zero em dashes. Version 0.3.46+49 everywhere, workflow v0.3.46,
  --no-tree-shake-icons retained.

## Owed after approval
Bulk release v0.3.46 same signing, then real-phone proof: voice
and video both directions mobile-to-mobile and PWA-to-mobile, both
hear, both see, caller camera on, media delay timed from answer,
no false permission warning, peer colour visible, second call same
session. If delay persists, App-errors stage elapsedMs decides:
enable errors vs remote-present timing vs self-audio enabled timing.
