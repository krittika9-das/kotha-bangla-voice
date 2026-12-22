import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:workmanager/workmanager.dart';
import '../core/bangla_formatter.dart';
import '../core/constants.dart';
import '../data/models/task_item.dart';
import '../data/repositories/event_log_repository.dart';
import '../data/repositories/prefs_repository.dart';
import '../data/repositories/task_repository.dart';
import 'notification_service.dart';
import 'scheduler_service.dart';
import 'tts/voice_engine.dart';
import 'weather_service.dart';

void _bootstrapHeadless() {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
}

@pragma('vm:entry-point')
Future<void> onTaskAlarm(int id, Map<String, dynamic> params) async {
  _bootstrapHeadless();
  final taskId = (params['taskId'] as num?)?.toInt();
  if (taskId == null) return;

  final taskRepo = TaskRepository();
  final task = await taskRepo.getTaskById(taskId);
  if (task == null || !task.isEnabled || task.status == TaskStatus.completed) {
    return;
  }

  final nowUtcIso = DateTime.now().toUtc().toIso8601String();
  await taskRepo.markTaskFired(task.id, nowUtcIso);

  // Immediately schedule next occurrence for repeating tasks before speaking.
  if (task.isRepeating) {
    await SchedulerService().scheduleTask(task, nowLocal: DateTime.now());
  }

  final speechText = BanglaFormatter.formatTaskSpeech(task.title);
  final engine = VoiceEngine();
  final result = await engine.speak(
    text: speechText,
    source: 'task',
    repeatTwice: task.repeatTwice,
    allowFgsStart: true,
  );

  final tierLabel = _tierDisplayLabel(result);
  await NotificationService.showTaskReminder(
    taskId: task.id,
    title: task.title,
    speechText: speechText,
    tierLabel: tierLabel,
    repeatTwice: task.repeatTwice,
  );
  if (result.missingOfflinePack) {
    await NotificationService.showMissingBengaliPackNotice();
  }
}

@pragma('vm:entry-point')
Future<void> onWeatherAlarm(int id, Map<String, dynamic> params) async {
  _bootstrapHeadless();
  final slotStr = (params['slot'] as String?) ?? '06';
  final slotHour = int.tryParse(slotStr) ?? 6;

  // Always chain the next day's exact alarm first.
  final prefs = await PrefsRepository().loadSettings();
  if (prefs.weatherAutoEnabled) {
    await SchedulerService().scheduleWeatherSlot(slotHour, nowLocal: DateTime.now());
  } else {
    return;
  }

  await _executeWeatherSlot(slotHour: slotHour, fromWorkManager: false);
}

Future<void> _executeWeatherSlot({
  required int slotHour,
  required bool fromWorkManager,
}) async {
  final weatherService = WeatherService();
  final nowLocal = DateTime.now();
  final slotKey = WeatherService.slotKeyForDateHour(nowLocal, slotHour);

  try {
    final outcome = await weatherService.runCheck(
      slotKey: slotKey,
      isScheduledNightSlot: slotHour == 22,
      isManual: false,
      nowLocalOverride: nowLocal,
    );

    if (outcome.skippedDuplicate || outcome.suppressedForNight || !outcome.diff.shouldAlert) {
      return;
    }

    final engine = VoiceEngine();
    final result = await engine.speak(
      text: outcome.diff.summaryBn,
      source: 'weather',
      repeatTwice: false,
      allowFgsStart: !fromWorkManager,
    );

    await NotificationService.showWeatherAlert(
      summaryBn: outcome.diff.summaryBn,
      tierLabel: _tierDisplayLabel(result),
    );
    if (result.missingOfflinePack) {
      await NotificationService.showMissingBengaliPackNotice();
    }
  } catch (e) {
    await EventLogRepository().log(
      source: 'weather',
      status: 'error',
      message: 'Weather check $slotKey failed: $e',
    );
  }
}

@pragma('vm:entry-point')
void workmanagerCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    _bootstrapHeadless();
    if (taskName == AppConstants.workManagerWeatherTaskName) {
      final prefs = await PrefsRepository().loadSettings();
      if (!prefs.weatherAutoEnabled) return true;
      final slotHour = WeatherService.mapHourToSlot(DateTime.now().hour);
      await _executeWeatherSlot(slotHour: slotHour, fromWorkManager: true);
    }
    return true;
  });
}

@pragma('vm:entry-point')
Future<void> reconcileAlarmsCallback() async {
  _bootstrapHeadless();
  try {
    await SchedulerService().reconcileAll();
    await EventLogRepository().log(
      source: 'system',
      status: 'ok',
      message: 'Reconciled alarms after boot/update/clock change.',
    );
  } catch (e) {
    await EventLogRepository().log(
      source: 'system',
      status: 'error',
      message: 'Alarm reconciliation failed: $e',
    );
  }
}

@pragma('vm:entry-point')
void onDidReceiveBackgroundNotificationResponse(NotificationResponse response) {
  _bootstrapHeadless();
  unawaited(handleNotificationActionResponse(response));
}

Future<void> handleNotificationActionResponse(NotificationResponse response) async {
  final payload = response.payload;
  final actionId = response.actionId;
  if (payload == null || actionId == null) return;

  Map<String, dynamic> map;
  try {
    map = jsonDecode(payload) as Map<String, dynamic>;
  } catch (_) {
    return;
  }

  final kind = map['kind'] as String?;
  final taskId = (map['taskId'] as num?)?.toInt();
  final text = map['text'] as String?;
  final repeatTwice = (map['repeatTwice'] as bool?) ?? false;

  if (actionId == 'dismiss') {
    await VoiceEngine().stopCurrent();
    if (kind == 'task' && taskId != null) {
      await NotificationService.cancelTaskNotification(taskId);
    } else if (kind == 'weather') {
      await NotificationService.cancel(AppConstants.weatherNotificationId);
    }
    return;
  }

  if (actionId == 'mark_done' && kind == 'task' && taskId != null) {
    await VoiceEngine().stopCurrent();
    final updated = await TaskRepository().markTaskCompleted(taskId);
    await NotificationService.cancelTaskNotification(taskId);
    if (updated != null && updated.isRepeating) {
      await SchedulerService().scheduleTask(updated);
    }
    return;
  }

  if (actionId == 'replay' && text != null && text.isNotEmpty) {
    if (kind == 'task' && taskId != null) {
      final existing = await TaskRepository().getTaskById(taskId);
      if (existing == null) {
        await NotificationService.cancelTaskNotification(taskId);
        return;
      }
    }
    await VoiceEngine().speak(
      text: text,
      source: kind == 'weather' ? 'weather' : 'task',
      repeatTwice: repeatTwice,
      allowFgsStart: true,
    );
  }
}

String _tierDisplayLabel(VoicePlaybackResult result) {
  final base = switch (result.sourceTier) {
    'elevenlabs' => 'ElevenLabs',
    'edge_tts' => 'Edge TTS',
    'offline_tts' => 'Offline bn-IN',
    _ => 'Text Only',
  };
  return result.cacheHit ? '$base • Cached' : base;
}
