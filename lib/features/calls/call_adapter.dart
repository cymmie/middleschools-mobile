
import 'package:realtimekit_core/realtimekit_core.dart';

import 'call_logic.dart';

/// Single adapter over realtimekit_core 0.1.6 (audit 1).
/// The SDK is discontinued on pub.dev; every known quirk is
/// isolated here so the call UI never depends on SDK internals
/// and a future migration (supported RealtimeKit/WebRTC SDK,
/// or native Android core via platform channel) replaces this
/// file, not the screens. Quirks owned here:
/// - RtkMeetingInfo defaults baseDomain to legacy dyte.io;
///   Cloudflare requires realtime.cloudflare.com.
/// - toMap() drops displayName; set it explicitly after join.
/// - init() drops onSuccess/onError; join only on
///   onMeetingInitCompleted (CallJoinGate owns sequencing).
/// - setAudioDevice never completes its Future; speaker
///   routing verifies via getSelectedAudioDevice instead.
/// - VideoView binds once and force-unwraps the participant;
///   callers rebind only presence-checked epochs.
/// - No bitrate/quality setter: Data Saver call quality is a
///   server preset matter, never a client promise.
class CallSdkAdapter {
  static const String baseDomain='realtime.cloudflare.com';
  static const String sdkVersion='realtimekit_core 0.1.6 (discontinued)';

  static RtkMeetingInfo meetingInfo({required String token,
      required bool enableAudio,required bool enableVideo,
      required String displayName}) =>
    RtkMeetingInfo(authToken:token,baseDomain:baseDomain,
        enableAudio:enableAudio,enableVideo:enableVideo,
        displayName:displayName);

  /// switchCamera is void in 0.1.6: surface sync errors to the
  /// caller for logging instead of dropping them (audit 15).
  static void switchCamera(RealtimekitClient meeting) =>
      meeting.localUser.switchCamera();

  /// Fully clean native listeners after leaving: ALL eleven
  /// channels SDK init registers, not only room/participants/
  /// self. Native exiting events strip every Kotlin listener
  /// while Dart attached-flags stay true; a channel whose flag
  /// is never reset is never re-registered by the next init
  /// (second call in one session gets no events). Cleaning a
  /// Dart channel cancels its subscription, which fires the
  /// native onCancel removal and resets the flag, so the next
  /// init re-registers every native listener before joining.
  /// Sequential passes with per-channel guards (see
  /// cleanAllListenerChannels): dispose during init can throw
  /// LateInitializationError before a serial channel exists,
  /// and one failure must never skip the remaining channels.
  /// The SDK cleanAllNativeListeners() wrapper is void and
  /// drops its future, so it cannot be awaited or serialized;
  /// the eleven individual futures are awaited here instead.
  /// release() is never called: it disposes the once-created
  /// native client. Returns channels that still failed.
  static Future<List<String>> cleanNativeListeners(
      RealtimekitClient meeting) =>
    cleanAllListenerChannels([
      ('room',meeting.cleanNativeMeetingRoomEventListener),
      ('waitingRoom',meeting.cleanNativeWaitingRoomListener),
      ('participants',meeting.cleanNativeParticipantsEventListener),
      ('polls',meeting.cleanNativePollListener),
      ('recording',meeting.cleanNativeRecordingListener),
      ('stage',meeting.cleanNativeStageEventListener),
      ('self',meeting.cleanNativeSelfParticipantEventListener),
      ('chat',meeting.cleanNativeChatListener),
      ('data',meeting.cleanNativeDataUpdateListener),
      ('livestream',meeting.cleanNativeLivestreamListener),
      ('plugins',meeting.cleanNativePluginsEventListener),
    ]);
}
