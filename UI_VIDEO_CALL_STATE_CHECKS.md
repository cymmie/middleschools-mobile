# Video / call state / data checks (build135 + v0.3.29, not deployed)
- Looping avatar/cover: download-once disk cache lib/host/media_cache.dart, dedupe, 8MB cap, evict+stream retry on error.
- Post/fullscreen video: controller error listener -> failed Tap to retry (no silent black).
- Images: cacheWidth avatar radius*6, cover/story/feed 720.
- Outgoing call: Calling.../Ringing... + native ToneGenerator ringback, stops answered/declined/no_answer/end/dispose.
- Incoming: Accept/Decline only unaccepted ringing; Connecting shows in-call controls; 25s connect timeout.
- FCM: 11 secret-name aliases incl GOOGLE_APPLICATION_CREDENTIALS, base64 JSON; parent must verify exact Cloudflare name if none match.
- Tests: 186/186 node (12 suites); Dart test/video_call_state_test.dart added to CI (no local Flutter).
