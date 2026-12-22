import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:workmanager/workmanager.dart';
import '../core/constants.dart';
import '../data/models/task_item.dart';
import '../data/repositories/prefs_repository.dart';
import '../data/repositories/task_repository.dart';
import 'background_entrypoints.dart';

class SchedulerService {
  SchedulerService({
    TaskRepository? taskRepo,
    PrefsRepository? prefsRepo,
  })  : _taskRepo = taskRepo ?? TaskRepository(),
        _prefsRepo = prefsRepo ?? PrefsRepository();

  final TaskRepository _taskRepo;
  final PrefsRepository _prefsRepo;

  static int weatherAlarmIdForHour(int hour) {
    return switch (hour) {
      6 => AppConstants.weatherAlarm06Id,
      14 => AppConstants.weatherAlarm14Id,
      22 => AppConstants.weatherAlarm22Id,
      _ => throw ArgumentError('Unsupported weather slot hour: $hour'),
    };
  }

  /// Pure next-occurrence calculator (unit-tested in task_scheduler_math_test.dart).
  static DateTime? computeNextTaskOccurrence(
    TaskItem task, {
    required DateTime nowLocal,
  }) {
    if (!task.isEnabled || task.status == TaskStatus.completed) return null;

    if (task.repeatMode == TaskRepeatMode.once) {
      final dateStr = task.scheduledDate;
      if (dateStr == null) return null;
      final parsed = DateTime.tryParse(dateStr);
      if (parsed == null) return null;
      final target = DateTime(
        parsed.year,
        parsed.month,
        parsed.day,
        task.hour,
        task.minute,
      );
      return target.isAfter(nowLocal) ? target : null;
    }

    final todayDateStr =
        '${nowLocal.year.toString().padLeft(4, '0')}-${nowLocal.month.toString().padLeft(2, '0')}-${nowLocal.day.toString().padLeft(2, '0')}';

    for (var offset = 0; offset <= 7; offset++) {
      final candidate = DateTime(
        nowLocal.year,
        nowLocal.month,
        nowLocal.day + offset,
        task.hour,
        task.minute,
      );
      if (!candidate.isAfter(nowLocal)) continue;

      // Skip today if user already acknowledged today's occurrence.
      if (offset == 0 && task.lastCompletedLocalDate == todayDateStr) continue;

      final wd = candidate.weekday;
      final matches = switch (task.repeatMode) {
        TaskRepeatMode.daily => true,
        TaskRepeatMode.weekdays => wd >= DateTime.monday && wd <= DateTime.friday,
        TaskRepeatMode.weekends => wd == DateTime.saturday || wd == DateTime.sunday,
        TaskRepeatMode.once => false,
      };
      if (matches) return candidate;
    }
    return null;
  }

  static DateTime computeNextWeatherSlot(int slotHour, {required DateTime nowLocal}) {
    final today = DateTime(nowLocal.year, nowLocal.month, nowLocal.day, slotHour);
    if (today.isAfter(nowLocal)) return today;
    return DateTime(nowLocal.year, nowLocal.month, nowLocal.day + 1, slotHour);
  }

  Future<bool> canScheduleExactAlarms() async {
    try {
      final status = await Permission.scheduleExactAlarm.status;
      return status.isGranted;
    } catch (_) {
      return true;
    }
  }

  Future<void> scheduleTask(TaskItem task, {DateTime? nowLocal}) async {
    try {
      await AndroidAlarmManager.cancel(task.alarmId);
      final next = computeNextTaskOccurrence(task, nowLocal: nowLocal ?? DateTime.now());
      if (next == null) return;

      await AndroidAlarmManager.oneShotAt(
        next,
        task.alarmId,
        onTaskAlarm,
        alarmClock: true,
        exact: true,
        wakeup: true,
        rescheduleOnReboot: true,
        params: <String, dynamic>{
          'kind': 'task',
          'taskId': task.id,
        },
      );
    } catch (_) {
      // Exact alarm permission revoked or OEM denial; handled via degraded mode UI.
    }
  }

  Future<void> cancelTask(TaskItem task) async {
    await AndroidAlarmManager.cancel(task.alarmId);
  }

  Future<void> scheduleWeatherSlot(int slotHour, {DateTime? nowLocal}) async {
    final alarmId = weatherAlarmIdForHour(slotHour);
    await AndroidAlarmManager.cancel(alarmId);
    final next = computeNextWeatherSlot(slotHour, nowLocal: nowLocal ?? DateTime.now());
    await AndroidAlarmManager.oneShotAt(
      next,
      alarmId,
      onWeatherAlarm,
      alarmClock: true,
      exact: true,
      wakeup: true,
      rescheduleOnReboot: true,
      params: <String, dynamic>{
        'kind': 'weather',
        'slot': slotHour.toString().padLeft(2, '0'),
      },
    );
  }

  Future<void> reconcileAll({DateTime? nowLocal}) async {
    final now = nowLocal ?? DateTime.now();
    final settings = await _prefsRepo.loadSettings();
    final exactAllowed = await canScheduleExactAlarms();

    // Schedule/cancel all tasks.
    final tasks = await _taskRepo.getAllTasks();
    for (final task in tasks) {
      if (task.isEnabled && task.status == TaskStatus.pending) {
        await scheduleTask(task, nowLocal: now);
      } else {
        await cancelTask(task);
      }
    }

    // Atomic exact-vs-WorkManager weather scheduler switch.
    if (!settings.weatherAutoEnabled) {
      for (final h in AppConstants.weatherHours) {
        await AndroidAlarmManager.cancel(weatherAlarmIdForHour(h));
      }
      await Workmanager().cancelByUniqueName(AppConstants.workManagerWeatherUniqueName);
      await _prefsRepo.setRaw(AppConstants.prefSchedulerMode, exactAllowed ? 'exact' : 'workmanager_fallback');
      return;
    }

    if (exactAllowed) {
      await Workmanager().cancelByUniqueName(AppConstants.workManagerWeatherUniqueName);
      for (final h in AppConstants.weatherHours) {
        await scheduleWeatherSlot(h, nowLocal: now);
      }
      await _prefsRepo.setRaw(AppConstants.prefSchedulerMode, 'exact');
    } else {
      for (final h in AppConstants.weatherHours) {
        await AndroidAlarmManager.cancel(weatherAlarmIdForHour(h));
      }
      await Workmanager().registerPeriodicTask(
        AppConstants.workManagerWeatherUniqueName,
        AppConstants.workManagerWeatherTaskName,
        frequency: const Duration(hours: 6),
        existingWorkPolicy: ExistingWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.connected),
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 15),
      );
      await _prefsRepo.setRaw(AppConstants.prefSchedulerMode, 'workmanager_fallback');
    }
  }
}
