import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_bangla_voice/data/models/task_item.dart';
import 'package:kotha_bangla_voice/services/scheduler_service.dart';

TaskItem _task({
  required TaskRepeatMode mode,
  required int hour,
  required int minute,
  String? scheduledDate,
  String? lastCompletedLocalDate,
}) {
  return TaskItem(
    id: 1,
    alarmId: 10001,
    title: 'test',
    hour: hour,
    minute: minute,
    scheduledDate: scheduledDate,
    repeatMode: mode,
    repeatTwice: false,
    isEnabled: true,
    status: TaskStatus.pending,
    lastFiredAt: null,
    lastCompletedLocalDate: lastCompletedLocalDate,
    createdAt: '2026-12-22T00:00:00Z',
    updatedAt: '2026-12-22T00:00:00Z',
  );
}

void main() {
  test('weekdays task rolls over from Friday evening to Monday morning', () {
    // 2026-12-25 is Friday.
    final now = DateTime(2026, 12, 25, 18, 0);
    final next = SchedulerService.computeNextTaskOccurrence(
      _task(mode: TaskRepeatMode.weekdays, hour: 9, minute: 0),
      nowLocal: now,
    );
    expect(next, DateTime(2026, 12, 28, 9, 0));
  });

  test('weekends task skips weekdays to Saturday', () {
    // 2026-12-22 is Tuesday.
    final now = DateTime(2026, 12, 22, 10, 0);
    final next = SchedulerService.computeNextTaskOccurrence(
      _task(mode: TaskRepeatMode.weekends, hour: 8, minute: 30),
      nowLocal: now,
    );
    expect(next, DateTime(2026, 12, 26, 8, 30));
  });

  test('daily task acknowledged today schedules tomorrow', () {
    final now = DateTime(2026, 12, 22, 7, 0);
    final next = SchedulerService.computeNextTaskOccurrence(
      _task(
        mode: TaskRepeatMode.daily,
        hour: 9,
        minute: 0,
        lastCompletedLocalDate: '2026-12-22',
      ),
      nowLocal: now,
    );
    expect(next, DateTime(2026, 12, 23, 9, 0));
  });

  test('weather slot schedules next day once hour has passed', () {
    final now = DateTime(2026, 12, 22, 14, 1);
    expect(
      SchedulerService.computeNextWeatherSlot(14, nowLocal: now),
      DateTime(2026, 12, 23, 14, 0),
    );
    expect(
      SchedulerService.computeNextWeatherSlot(22, nowLocal: now),
      DateTime(2026, 12, 22, 22, 0),
    );
  });
}
