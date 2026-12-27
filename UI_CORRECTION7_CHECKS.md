# Correction 7 checks (six corrections, 2026-12-27)

1. Calls: join gated on RealtimeKit init completion (init onSuccess never fires in SDK 0.1.6, so meeting-init listener used, join exactly once). enableAudio true, enableVideo only video calls. Typed mute/video/flip controls, speaker via audio device speaker/earpiece. No "control is not available" anywhere. Remote and self VideoView rendered. Mic permission requested before join.
2. Home media: post image full width contain, no crop, tap fullscreen. Video autoplay unmuted, own aspect, seek/pause/mute/fullscreen controls. @mention and @[Name](id) tap opens profile. Video profile picture and video banner loop muted everywhere avatar/cover shows.
3. Assistant: identity lock in prompt plus server reply sanitizer; Fo/Wajo/hidden-rules refusal stripped or replaced with MiddleSchools Assistant greeting. PWA worker change, deploy pending approval.
4. Voice note: mobile encrypts media bytes and uploads to /api/upload-encrypted exactly like PWA, payload kind audio. Worker also allows chat audio/video upload kinds. Encryption: shared-secret cache, Jacobian scalar multiplication, winning-combo cache, plaintext cache, chunked background decrypt, cache-first paint, no hang. Keys additive, never overwritten.
5. Stickers/media payloads: mobile sends PWA JSON payloads, real animated WebP sticker ids in chat; PWA renders legacy MS_MEDIA/MS_STICKER already sent instead of raw code.
6. Composer: sticker left, plus attachment, mic/send mirror, hold mic record, swipe up lock, swipe left cancel, release send.

Evidence before release. No release published in this correction. Real-phone proof still needed: two-way call audio/video, unmuted autoplay, animated sticker, voice note cross-device, decode of real chats.
