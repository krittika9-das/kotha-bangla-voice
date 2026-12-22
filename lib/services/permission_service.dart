import 'package:geolocator/geolocator.dart';
import 'package:kotha_system/kotha_system.dart';
import 'package:permission_handler/permission_handler.dart';
import 'tts/offline_tts_client.dart';

class PermissionHealthSnapshot {
  const PermissionHealthSnapshot({
    required this.notificationsGranted,
    required this.exactAlarmGranted,
    required this.locationForegroundGranted,
    required this.locationBackgroundGranted,
    required this.batteryIgnored,
    required this.bnTtsInstalled,
    required this.alarmAudioStatus,
  });

  final bool notificationsGranted;
  final bool exactAlarmGranted;
  final bool locationForegroundGranted;
  final bool locationBackgroundGranted;
  final bool batteryIgnored;
  final bool bnTtsInstalled;
  final AlarmAudioStatus alarmAudioStatus;
}

class PermissionService {
  PermissionService({OfflineTtsClient? offlineTts})
      : _offlineTts = offlineTts ?? OfflineTtsClient();

  final OfflineTtsClient _offlineTts;

  Future<PermissionHealthSnapshot> checkAll() async {
    final notif = await Permission.notification.isGranted;
    bool exactAlarm = true;
    try {
      final status = await Permission.scheduleExactAlarm.status;
      exactAlarm = status.isGranted;
    } catch (_) {
      exactAlarm = true;
    }

    final locPerm = await Geolocator.checkPermission();
    final fg = locPerm == LocationPermission.whileInUse ||
        locPerm == LocationPermission.always;
    final bg = locPerm == LocationPermission.always;

    final batteryIgnored = await KothaSystem.isIgnoringBatteryOptimizations();
    final bnPack = await _offlineTts.isBanglaAvailable();
    final audioStatus = await KothaSystem.getAlarmAudioStatus();

    return PermissionHealthSnapshot(
      notificationsGranted: notif,
      exactAlarmGranted: exactAlarm,
      locationForegroundGranted: fg,
      locationBackgroundGranted: bg,
      batteryIgnored: batteryIgnored,
      bnTtsInstalled: bnPack,
      alarmAudioStatus: audioStatus,
    );
  }

  Future<bool> requestNotifications() async {
    final status = await Permission.notification.request();
    return status.isGranted;
  }

  Future<bool> requestForegroundLocation() async {
    final status = await Permission.locationWhenInUse.request();
    return status.isGranted;
  }

  Future<void> openBackgroundLocationSettings() async {
    await KothaSystem.openAppSettings();
  }

  Future<void> openExactAlarmSettings() async {
    await KothaSystem.openExactAlarmSettings();
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    await KothaSystem.requestIgnoreBatteryOptimizations();
  }

  Future<void> openTtsSettings() async {
    await KothaSystem.openTtsSettings();
  }
}
