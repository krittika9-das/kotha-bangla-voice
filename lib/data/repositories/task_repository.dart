import 'package:sqflite/sqflite.dart';
import '../../core/constants.dart';
import '../database.dart';
import '../models/task_item.dart';

class TaskRepository {
  TaskRepository({Future<Database> Function()? dbProvider})
      : _dbProvider = dbProvider ?? (() => AppDatabase.instance);

  final Future<Database> Function() _dbProvider;

  Future<List<TaskItem>> getAllTasks() async {
    final db = await _dbProvider();
    final rows = await db.query(
      'tasks',
      orderBy: 'status ASC, hour ASC, minute ASC, id DESC',
    );
    return rows.map(TaskItem.fromMap).toList();
  }

  Future<TaskItem?> getTaskById(int id) async {
    final db = await _dbProvider();
    final rows = await db.query('tasks', where: 'id = ?', whereArgs: <Object?>[id]);
    if (rows.isEmpty) return null;
    return TaskItem.fromMap(rows.first);
  }

  Future<TaskItem> createTask({
    required String title,
    required int hour,
    required int minute,
    required TaskRepeatMode repeatMode,
    String? scheduledDate,
    bool repeatTwice = false,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Task title must not be empty');
    }
    final db = await _dbProvider();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final effectiveDate = repeatMode == TaskRepeatMode.once ? scheduledDate : null;
    if (repeatMode == TaskRepeatMode.once && effectiveDate == null) {
      throw ArgumentError('scheduledDate is required for once tasks');
    }

    return db.transaction<TaskItem>((txn) async {
      // Negative sentinel avoids NOT NULL UNIQUE collision before AUTOINCREMENT id is known.
      final tempAlarmId = -DateTime.now().microsecondsSinceEpoch;
      final id = await txn.insert('tasks', <String, Object?>{
        'alarm_id': tempAlarmId,
        'title': trimmed,
        'hour': hour,
        'minute': minute,
        'scheduled_date': effectiveDate,
        'repeat_mode': repeatMode.dbValue,
        'repeat_twice': repeatTwice ? 1 : 0,
        'is_enabled': 1,
        'status': TaskStatus.pending.dbValue,
        'last_fired_at': null,
        'last_completed_local_date': null,
        'created_at': nowIso,
        'updated_at': nowIso,
      });

      if (id > AppConstants.maxTaskId) {
        throw StateError('Task ID ceiling exceeded (${AppConstants.maxTaskId})');
      }
      final alarmId = AppConstants.taskAlarmOffset + id;
      await txn.update(
        'tasks',
        <String, Object?>{'alarm_id': alarmId},
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );

      final rows = await txn.query('tasks', where: 'id = ?', whereArgs: <Object?>[id]);
      return TaskItem.fromMap(rows.first);
    });
  }

  Future<TaskItem> updateTask(TaskItem task) async {
    final db = await _dbProvider();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final effectiveDate =
        task.repeatMode == TaskRepeatMode.once ? task.scheduledDate : null;
    final updated = task.copyWith(
      scheduledDate: effectiveDate,
      clearScheduledDate: task.repeatMode != TaskRepeatMode.once,
      updatedAt: nowIso,
    );
    await db.update(
      'tasks',
      <String, Object?>{
        'title': updated.title.trim(),
        'hour': updated.hour,
        'minute': updated.minute,
        'scheduled_date': updated.scheduledDate,
        'repeat_mode': updated.repeatMode.dbValue,
        'repeat_twice': updated.repeatTwice ? 1 : 0,
        'is_enabled': updated.isEnabled ? 1 : 0,
        'status': updated.status.dbValue,
        'last_fired_at': updated.lastFiredAt,
        'last_completed_local_date': updated.lastCompletedLocalDate,
        'updated_at': nowIso,
      },
      where: 'id = ?',
      whereArgs: <Object?>[task.id],
    );
    return updated;
  }

  Future<TaskItem?> markTaskCompleted(int id, {DateTime? nowLocal}) async {
    final task = await getTaskById(id);
    if (task == null) return null;
    final local = nowLocal ?? DateTime.now();
    final localDate =
        '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';

    if (task.isRepeating) {
      // Repeating task stays pending; acknowledge today and schedule next occurrence.
      return updateTask(
        task.copyWith(
          lastCompletedLocalDate: localDate,
          status: TaskStatus.pending,
        ),
      );
    }

    return updateTask(
      task.copyWith(
        status: TaskStatus.completed,
        isEnabled: false,
        lastCompletedLocalDate: localDate,
      ),
    );
  }

  Future<void> markTaskFired(int id, String firedAtUtcIso) async {
    final db = await _dbProvider();
    await db.update(
      'tasks',
      <String, Object?>{
        'last_fired_at': firedAtUtcIso,
        'updated_at': firedAtUtcIso,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteTask(int id) async {
    final db = await _dbProvider();
    await db.delete('tasks', where: 'id = ?', whereArgs: <Object?>[id]);
  }
}
