import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Current network transport (problem 12): the Settings
/// switches "Video Autoplay on Mobile Data" and chat media
/// "Auto-download" were saved and never read. MainActivity
/// reports the real transport over the middleschools/device
/// channel (ConnectivityManager, no extra plugin): Wi-Fi or
/// ethernet unmetered is wifi, cellular or a metered hotspot
/// is mobile. Surfaces ask here before autoplaying a video
/// or auto-downloading received chat media; an explicit tap
/// always overrides the gate.
enum MsNetworkType { wifi, mobile, none, other, unknown }

MsNetworkType msNetworkTypeFromName(String? name) => switch (name) {
      'wifi' => MsNetworkType.wifi,
      'mobile' => MsNetworkType.mobile,
      'none' => MsNetworkType.none,
      'other' => MsNetworkType.other,
      _ => MsNetworkType.unknown,
    };

/// Audible/looping video may autoplay only when Data Saver
/// is OFF and, on mobile data, the student left "Video
/// Autoplay on Mobile Data" ON. Wi-Fi always autoplays
/// (Data Saver still wins). Unknown transport fails open so
/// a platform without the channel keeps the old behaviour
/// instead of silently breaking every video.
bool msVideoAutoplayAllowed({
  required bool dataSaver,
  required bool videoAutoplayMobileData,
  required MsNetworkType network,
}) {
  if (dataSaver) return false;
  if (network == MsNetworkType.mobile && !videoAutoplayMobileData) {
    return false;
  }
  return true;
}

/// True when a video surface must wait for the tap because
/// of the mobile-data autoplay switch alone (Data Saver OFF,
/// on mobile data, switch OFF). The tap then plays the
/// compressed clip, exactly like the Data Saver tap.
bool msMobileAutoplayGateActive({
  required bool dataSaver,
  required bool videoAutoplayMobileData,
  required MsNetworkType network,
}) =>
    !dataSaver && network == MsNetworkType.mobile && !videoAutoplayMobileData;

/// Received chat media may download by itself only when the
/// student's auto-download choice allows this network:
/// never = tap only, wifi = Wi-Fi only, mobile = Wi-Fi and
/// mobile data. Unknown transport fails open (old behaviour)
/// except for the explicit never choice, which always holds.
bool msAutoDownloadAllowed({
  required String autoDownload,
  required MsNetworkType network,
}) {
  switch (autoDownload) {
    case 'never':
      return false;
    case 'mobile':
      return network != MsNetworkType.none;
    case 'wifi':
    default:
      return network == MsNetworkType.wifi ||
          network == MsNetworkType.other ||
          network == MsNetworkType.unknown;
  }
}

class MsNetwork extends ChangeNotifier {
  MsNetwork._();
  static final MsNetwork instance = MsNetwork._();
  static const _channel = MethodChannel('middleschools/device');

  MsNetworkType _type = MsNetworkType.unknown;
  DateTime? _checkedAt;
  bool _checking = false;

  MsNetworkType get type => _type;

  /// Test seam: pin the transport without a platform channel.
  void debugSetType(MsNetworkType type) {
    _type = type;
    _checkedAt = DateTime.now();
    notifyListeners();
  }

  bool get videoAutoplayAllowed => msVideoAutoplayAllowed(
        dataSaver: AppSettings.instance.dataSaver,
        videoAutoplayMobileData: AppSettings.instance.videoAutoplayMobileData,
        network: _type,
      );

  bool get mobileAutoplayGateActive => msMobileAutoplayGateActive(
        dataSaver: AppSettings.instance.dataSaver,
        videoAutoplayMobileData: AppSettings.instance.videoAutoplayMobileData,
        network: _type,
      );

  bool get autoDownloadAllowed => msAutoDownloadAllowed(
        autoDownload: AppSettings.instance.autoDownload,
        network: _type,
      );

  /// Refresh the transport, throttled so scroll-driven
  /// visibility checks never spam the channel. Listeners
  /// are notified only when the transport really changes,
  /// so a Wi-Fi to mobile switch re-gates visible videos
  /// and a return to Wi-Fi lets them autoplay again.
  Future<MsNetworkType> refresh({bool force = false}) async {
    final at = _checkedAt;
    if (!force &&
        at != null &&
        DateTime.now().difference(at) < const Duration(seconds: 5)) {
      return _type;
    }
    if (_checking) return _type;
    _checking = true;
    try {
      final name = await _channel.invokeMethod<String>('networkType');
      final next = msNetworkTypeFromName(name);
      _checkedAt = DateTime.now();
      if (next != _type) {
        _type = next;
        notifyListeners();
      }
    } catch (_) {
      // No channel (tests, other platforms): stay unknown,
      // which fails open above instead of breaking media.
      _checkedAt = DateTime.now();
    } finally {
      _checking = false;
    }
    return _type;
  }
}
