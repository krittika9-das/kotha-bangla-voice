enum TaskRepeatMode {
  once('once', 'Once'),
  daily('daily', 'Daily'),
  weekdays('weekdays', 'Weekdays'),
  weekends('weekends', 'Weekends');

  const TaskRepeatMode(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static TaskRepeatMode fromDb(String value) {
    return TaskRepeatMode.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => TaskRepeatMode.once,
    );
  }
}

enum TaskStatus {
  pending('pending'),
  completed('completed');

  const TaskStatus(this.dbValue);
  final String dbValue;

  static TaskStatus fromDb(String value) {
    return value == 'completed' ? TaskStatus.completed : TaskStatus.pending;
  }
}

class TaskItem {
  const TaskItem({
    required this.id,
    required this.alarmId,
    required this.title,
    required this.hour,
    required this.minute,
    required this.scheduledDate,
    required this.repeatMode,
    required this.repeatTwice,
    required this.isEnabled,
    required this.status,
    required this.lastFiredAt,
    required this.lastCompletedLocalDate,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final int alarmId;
  final String title;
  final int hour;
  final int minute;
  final String? scheduledDate;
  final TaskRepeatMode repeatMode;
  final bool repeatTwice;
  final bool isEnabled;
  final TaskStatus status;
  final String? lastFiredAt;
  final String? lastCompletedLocalDate;
  final String createdAt;
  final String updatedAt;

  bool get isRepeating => repeatMode != TaskRepeatMode.once;

  factory TaskItem.fromMap(Map<String, Object?> map) {
    return TaskItem(
      id: map['id']! as int,
      alarmId: map['alarm_id']! as int,
      title: map['title']! as String,
      hour: map['hour']! as int,
      minute: map['minute']! as int,
      scheduledDate: map['scheduled_date'] as String?,
      repeatMode: TaskRepeatMode.fromDb(map['repeat_mode']! as String),
      repeatTwice: (map['repeat_twice'] as int? ?? 0) == 1,
      isEnabled: (map['is_enabled'] as int? ?? 1) == 1,
      status: TaskStatus.fromDb(map['status']! as String),
      lastFiredAt: map['last_fired_at'] as String?,
      lastCompletedLocalDate: map['last_completed_local_date'] as String?,
      createdAt: map['created_at']! as String,
      updatedAt: map['updated_at']! as String,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'alarm_id': alarmId,
      'title': title,
      'hour': hour,
      'minute': minute,
      'scheduled_date': scheduledDate,
      'repeat_mode': repeatMode.dbValue,
      'repeat_twice': repeatTwice ? 1 : 0,
      'is_enabled': isEnabled ? 1 : 0,
      'status': status.dbValue,
      'last_fired_at': lastFiredAt,
      'last_completed_local_date': lastCompletedLocalDate,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  TaskItem copyWith({
    String? title,
    int? hour,
    int? minute,
    String? scheduledDate,
    bool clearScheduledDate = false,
    TaskRepeatMode? repeatMode,
    bool? repeatTwice,
    bool? isEnabled,
    TaskStatus? status,
    String? lastFiredAt,
    String? lastCompletedLocalDate,
    String? updatedAt,
  }) {
    return TaskItem(
      id: id,
      alarmId: alarmId,
      title: title ?? this.title,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      scheduledDate:
          clearScheduledDate ? null : (scheduledDate ?? this.scheduledDate),
      repeatMode: repeatMode ?? this.repeatMode,
      repeatTwice: repeatTwice ?? this.repeatTwice,
      isEnabled: isEnabled ?? this.isEnabled,
      status: status ?? this.status,
      lastFiredAt: lastFiredAt ?? this.lastFiredAt,
      lastCompletedLocalDate:
          lastCompletedLocalDate ?? this.lastCompletedLocalDate,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
