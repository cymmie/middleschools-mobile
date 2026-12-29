# Call connect fix checks (v0.3.36, 2026-12-29)

Complaint: mobile voice/video ringing and ringback work, receiver
picks but never connects, caller camera never turns on. PWA works.

Root causes found:
1. realtimekit_core 0.1.6 Dart wrapper never invokes init
   onSuccess/onError, so the join fallback timer armed inside
   onSuccess was dead code. If onMeetingInitCompleted was lost,
   joinRoom was never attempted.
2. dispose() called cleanAllNativeListeners(), which cancels all
   EventChannel subscriptions on the native singleton and could
   strip the next call's listeners (repeat calls in one session).
3. Self-view gated on joined, so caller saw no camera preview
   while connecting. Remote list relied only on participantsStream.

Fixes:
- Join fallback armed unconditionally at init, ticks every 2s,
  retries joinRoom (max 12 attempts), reopens stalled attempts.
- No cleanAllNativeListeners; teardown serialized, next init waits
  for previous leave (bounded 3s).
- Self-view shows once meeting exists and video is on.
- Participant join/leave/audio/video events merge into remote list.
- Call stages logged to App-errors (kind call, no secrets).
- Android core-library desugaring + Java 11 to match SDK example.
- NovaBase UI unchanged: voice island More/Video/Speaker/Mute/End,
  video island Speaker/Mute/End, incoming Decline/Accept only
  while ringing, group tiles, minimise pill.

Evidence: analyze 0 errors (7 pre-existing infos in call_screen),
call_join_gate tests cover dead-callback fallback and stalled join.
Full suite run three times (see report).

Real-phone proof still owed: voice both hear, video both hear/see
with caller camera on, receiver connects, second call same session
without force-stop, both directions.
