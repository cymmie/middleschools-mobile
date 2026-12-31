# Mobile call proper investigation v0.3.45+48 (held, not deployed)

Symptom (Zenas phone, v0.3.44): rings, Accept Connecting, neither hears, neither sees. PWA-PWA works.

## Exact bugs found (source-verified)
1. baseDomain: SDK 0.1.6 RtkMeetingInfo defaults baseDomain='dyte.io' (legacy Dyte) and toMap sends it to native. Mobile never overrode it. PWA web SDK defaults realtime.cloudflare.com and throws on dyte.io baseURI. Only init-param difference vs working PWA. Fix: baseDomain:'realtime.cloudflare.com'.
2. R8: release minified, proguard kept cloudflare/webrtc but NOT okhttp3/io.ktor/kotlinx.serialization (SDK signalling stack; SDK example keeps okhttp/ktor). Fix: keeps in repo proguard + CI workflow string.
3. Publish-intent latch: self listener mirrored SDK state into muted/videoOn, publishMedia retries read same vars, transient false during join latched muted/black and retries enforced OFF. Fix: wantAudio/wantVideo intent separate; init+publish+toggles use intent.
4. Teardown: cleanAllNativeListeners()+release() between calls dispose native listeners; 0.1.6 native client created once per process, next init may never re-add -> second call Connecting forever. Fix: leaveRoom + Dart listener removal only.
5. Remote VideoView unkeyed: SDK refreshes only in init, created before track ready stays black. Fix: key by participant id + videoEnabled (1:1 and group).
6. Speaker setAudioDevice native never completes result; await hung, speakerApplied never true. Fix: 1s timeout.
7. Added publish stage log to App-errors (wantAudio/wantVideo).

## Not the bug
Token/meeting/preset identical PWA+mobile (group_call_participant, custom id, 2h), listener order, permissions manifest+runtime before init, accept paths reach joinWithToken.

## SDK status
realtimekit_core 0.1.6 latest and DISCONTINUED (pub.dev banner, Cloudflare docs). No upstream fix coming. If v0.3.45 phone test still fails, next step is native Android core via platform channel or Web SDK, not more 0.1.6 patching. App-errors stage pattern decides: init-started/no init-completed/long-stop = init layer; joined both sides = publish/subscribe layer.

## Tests
flutter test call_root_fix2 (5) + call_join_gate (10) + call_history_cards (7) = 22/22 pass. Analyze changed files: info only, 0 errors/warnings.
Version 0.3.45+48. Nothing deployed/pushed/released. Phone proof owed: voice+video both directions, PWA-mobile, second call same session.
