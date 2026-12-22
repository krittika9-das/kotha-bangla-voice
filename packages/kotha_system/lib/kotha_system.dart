import 'dart:async';
import 'package:flutter/services.dart';

class AlarmAudioStatus {
  const AlarmAudioStatus({
    required this.alarmVolume,
    required this.maxAlarmVolume,
    required this.isDndActive,
  });

  final int alarmVolume;
  final int maxAlarmVolume;
  final bool isDndActive;

  bool get isSilent => alarmVolume <= 0 || isDndActive;
}

class KothaSystem {
  static const MethodChannel _channel = MethodChannel('com.krittika.kotha/system');
  static const EventChannel _stopChannel = EventChannel('com.krittika.kotha/playback_stop');

  static Stream<void> get onStopPlayback =>
      _stopChannel.receiveBroadcastStream().map((_) {});

  static Future<bool> openTtsSettings() async {
    return (await _channel.invokeMethod<bool>('openTtsSettings')) ?? false;
  }

  static Future<bool> openExactAlarmSettings() async {
    return (await _channel.invokeMethod<bool>('openExactAlarmSettings')) ?? false;
  }

  static Future<bool> requestIgnoreBatteryOptimizations() async {
    return (await _channel.invokeMethod<bool>('requestIgnoreBatteryOptimizations')) ?? false;
  }

  static Future<bool> isIgnoringBatteryOptimizations() async {
    return (await _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations')) ?? false;
  }

  static Future<bool> openAppSettings() async {
    return (await _channel.invokeMethod<bool>('openAppSettings')) ?? false;
  }

  static Future<AlarmAudioStatus> getAlarmAudioStatus() async {
    final map = await _channel.invokeMapMethod<String, dynamic>('getAlarmAudioStatus');
    return AlarmAudioStatus(
      alarmVolume: (map?['alarmVolume'] as num?)?.toInt() ?? 0,
      maxAlarmVolume: (map?['maxAlarmVolume'] as num?)?.toInt() ?? 7,
      isDndActive: (map?['isDndActive'] as bool?) ?? false,
    );
  }

  static Future<String?> reverseGeocode(double lat, double lon) async {
    return _channel.invokeMethod<String>('reverseGeocode', <String, dynamic>{
      'lat': lat,
      'lon': lon,
    });
  }

  static Future<bool> startMediaService({required String title}) async {
    return (await _channel.invokeMethod<bool>('startMediaService', <String, dynamic>{
          'title': title,
        })) ??
        false;
  }

  static Future<bool> extendMediaService() async {
    return (await _channel.invokeMethod<bool>('extendMediaService')) ?? false;
  }

  static Future<bool> stopMediaService() async {
    return (await _channel.invokeMethod<bool>('stopMediaService')) ?? false;
  }

  static Future<void> markAppInitialized() async {
    await _channel.invokeMethod<void>('markAppInitialized');
  }

  static Future<bool> isAppInitialized() async {
    return (await _channel.invokeMethod<bool>('isAppInitialized')) ?? false;
  }
}
