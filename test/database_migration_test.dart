import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_bangla_voice/core/constants.dart';
import 'package:kotha_bangla_voice/data/database.dart';
import 'package:kotha_bangla_voice/data/models/task_item.dart';
import 'package:kotha_bangla_voice/data/models/watchlist_entry.dart';
import 'package:kotha_bangla_voice/core/bangla_formatter.dart';
import 'package:kotha_bangla_voice/data/repositories/event_log_repository.dart';
import 'package:kotha_bangla_voice/data/repositories/task_repository.dart';
import 'package:kotha_bangla_voice/data/repositories/weather_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    AppDatabase.configureForTesting(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await AppDatabase.instance;
  });

  tearDown(() async {
    await AppDatabase.resetForTesting();
  });

  test('inserts tasks with non-overlapping sentinel-resolved alarm_id', () async {
    final repo = TaskRepository();
    final t1 = await repo.createTask(
      title: 'ওষুধ খাব',
      hour: 13,
      minute: 30,
      repeatMode: TaskRepeatMode.daily,
      repeatTwice: true,
    );
    final t2 = await repo.createTask(
      title: 'ট্রেন ধরব',
      hour: 7,
      minute: 0,
      repeatMode: TaskRepeatMode.once,
      scheduledDate: '2026-12-25',
    );
    expect(t1.alarmId, AppConstants.taskAlarmOffset + t1.id);
    expect(t2.alarmId, AppConstants.taskAlarmOffset + t2.id);
    expect(t1.alarmId, isNot(t2.alarmId));
  });

  test('repeating task completion keeps status pending and records local date', () async {
    final repo = TaskRepository();
    final t = await repo.createTask(
      title: 'পানি খাব',
      hour: 9,
      minute: 0,
      repeatMode: TaskRepeatMode.daily,
    );
    final updated = await repo.markTaskCompleted(
      t.id,
      nowLocal: DateTime(2026, 12, 22, 9, 5),
    );
    expect(updated?.status, TaskStatus.pending);
    expect(updated?.isEnabled, isTrue);
    expect(updated?.lastCompletedLocalDate, '2026-12-22');
  });

  test('enforces once task scheduled_date CHECK constraint', () async {
    final db = await AppDatabase.instance;
    expect(
      () => db.insert('tasks', <String, Object?>{
        'alarm_id': 99999,
        'title': 'Invalid',
        'hour': 7,
        'minute': 0,
        'scheduled_date': null,
        'repeat_mode': 'once',
        'repeat_twice': 0,
        'is_enabled': 1,
        'status': 'pending',
        'created_at': '2026-12-22T00:00:00Z',
        'updated_at': '2026-12-22T00:00:00Z',
      }),
      throwsA(isA<DatabaseException>()),
    );
  });

  test('prunes expired weather_watchlist rows and caps event_log to 200', () async {
    final wRepo = WeatherRepository();
    await wRepo.upsertWatchlistEntries(const <WatchlistEntry>[
      WatchlistEntry(
        date: '2026-12-20',
        locationKey: '22.6,88.4',
        modelSource: 'ecmwf_ifs025',
        lastRainProb: 45,
        previousRainProb: null,
        lastAlertedProb: 45,
        trend: WeatherTrend.newAlert,
        lastCheckedAt: '2026-12-20T00:00:00Z',
      ),
      WatchlistEntry(
        date: '2026-12-24',
        locationKey: '22.6,88.4',
        modelSource: 'ecmwf_ifs025',
        lastRainProb: 55,
        previousRainProb: 35,
        lastAlertedProb: 55,
        trend: WeatherTrend.increased,
        lastCheckedAt: '2026-12-22T00:00:00Z',
      ),
    ]);
    final pruned = await wRepo.pruneExpiredWatchlist('2026-12-22');
    expect(pruned, 1);
    final remaining = await wRepo.getWatchlistForLocation('22.6,88.4');
    expect(remaining.length, 1);
    expect(remaining.first.date, '2026-12-24');

    final eRepo = EventLogRepository();
    for (var i = 0; i < 210; i++) {
      await eRepo.log(source: 'system', status: 'ok', message: 'msg $i');
    }
    final logs = await eRepo.getRecent(limit: 250);
    expect(logs.length, AppConstants.maxEventLogRows);
  });

  test('onUpgrade from v0 creates schema safely', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await AppDatabase.runMigrations(db, 0, 1);
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table'",
    );
    final names = tables.map((r) => r['name']).toSet();
    expect(names, containsAll(<String>['tasks', 'weather_watchlist', 'weather_checks', 'event_log', 'app_prefs', 'speech_lock']));
    await db.close();
  });
}
