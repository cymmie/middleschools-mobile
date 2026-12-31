import 'package:flutter/foundation.dart';

/// Pure call decisions extracted so the audit fixes are tested by
/// behaviour, not by searching source text for hopeful strings.

/// Meeting id whose ringing call was cancelled/declined outside
/// the call screen (notification Decline, call-cancel push).
/// PushCalls sets it; the live call screen listens and closes at
/// once instead of waiting for its next status poll.
final ValueNotifier<String?> callCancelledMeetingId =
    ValueNotifier<String?>(null);

/// FCM kinds that mean "stop ringing this meeting": caller
/// hang-up, decline on another device, expiry. The plain 'call'
/// kind is the ring itself and must never match.
bool isCallCancelKind(String kind) {
  final k = kind.toLowerCase().replaceAll('-', '_');
  if (!k.contains('call')) return false;
  return k.contains('cancel') ||
      k.contains('ended') ||
      k.contains('decline') ||
      k.contains('missed') ||
      k.contains('no_answer');
}

/// Speaker routing truth for realtimekit_core 0.1.6: the native
/// setAudioDevice never completes its result, so a timeout proves
/// nothing and only the selected device verifies routing. A set
/// that genuinely completes (future SDK) verifies by itself.
bool speakerRouteVerified({
  required bool setCompleted,
  required String? selectedType,
  required String wantType,
}) =>
    setCompleted || selectedType == wantType;

/// An outgoing start() that resolves after End/dispose must not
/// ring, register, poll or join: it only ends the server call.
bool outgoingStartShouldAbort({
  required bool ended,
  required bool mounted,
}) =>
    ended || !mounted;

/// Terminal outgoing statuses close the call: they cancel the
/// connect timeout instead of being overwritten by it 25s later.
bool isTerminalCallStatus(String status) =>
    status == 'declined' || status == 'no_answer';

/// Remote flag merge: a participantsStream snapshot is
/// authoritative once it is newer than the last listener event.
/// A known-true audio/video flag survives a snapshot only while
/// that listener event is fresh (the snapshot may predate it);
/// after that a snapshot saying muted/camera-off clears state,
/// so tiles stop showing a camera that is really off.
({bool audio, bool video}) mergeRemoteFlags({
  required bool snapshotAudio,
  required bool snapshotVideo,
  required bool knownAudio,
  required bool knownVideo,
  required int? listenerAgeMs,
}) {
  final fresh = listenerAgeMs != null && listenerAgeMs <= 2000;
  return (
    audio: snapshotAudio || (fresh && knownAudio),
    video: snapshotVideo || (fresh && knownVideo),
  );
}

/// A listener-known participant missing from a snapshot is
/// retained only briefly (snapshot may predate the join event).
/// After that the snapshot wins and the participant is gone, so
/// no stale tile or VideoView rebind can target a peer who left
/// (the native view factory force-unwraps the participant).
bool shouldRetainRemote({
  required bool inSnapshot,
  required bool listenerPresent,
  required int? listenerAgeMs,
}) {
  if (inSnapshot) return true;
  if (!listenerPresent) return false;
  return listenerAgeMs != null && listenerAgeMs <= 5000;
}

/// Video may only turn on when the camera is not known-denied.
/// Unknown (null) proceeds and the SDK/publish path reports.
bool toggleVideoAllowed(bool? nativeCameraGranted) =>
    nativeCameraGranted != false;

/// Ringback loudness mirrored in MainActivity: silent/vibrate
/// ringer modes stay silent, otherwise scale with the student's
/// media volume and cap below maximum. ringerMode follows
/// Android AudioManager: 0 silent, 1 vibrate, 2 normal.
int ringbackVolumePercent({
  required int ringerMode,
  required int currentVolume,
  required int maxVolume,
}) {
  if (ringerMode != 2 || maxVolume <= 0 || currentVolume <= 0) {
    return 0;
  }
  final scaled = (currentVolume * 70 / maxVolume).round();
  return scaled.clamp(0, 70);
}

/// Stage-log batching: a normal call used to fire 10-25 separate
/// client-error POSTs (D1 write amplification). Stages collect
/// and flush together; terminal/joined stages flush at once so
/// a stuck call still shows exactly where it died.
class CallLogBatcher {
  final List<String> _pending = [];
  static const immediateStages = {
    'joined',
    'failed',
    'media-ready',
    'prepare-failed',
  };

  /// Add one stage line. Returns the batch to POST now, or null
  /// when the line should wait for the periodic flush.
  List<String>? add(String stage, String line) {
    _pending.add(line);
    if (immediateStages.contains(stage) || _pending.length >= 12) {
      return flush();
    }
    return null;
  }

  List<String>? flush() {
    if (_pending.isEmpty) return null;
    final batch = List<String>.of(_pending);
    _pending.clear();
    return batch;
  }

  bool get hasPending => _pending.isNotEmpty;
  int get pendingCount => _pending.length;
}
