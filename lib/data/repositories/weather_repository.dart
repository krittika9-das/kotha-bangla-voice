import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import '../../core/constants.dart';
import '../database.dart';
import '../models/watchlist_entry.dart';
import '../models/weather_check_entry.dart';

class WeatherRepository {
  WeatherRepository({Future<Database> Function()? dbProvider})
      : _dbProvider = dbProvider ?? (() => AppDatabase.instance);

  final Future<Database> Function() _dbProvider;

  Future<List<WatchlistEntry>> getWatchlistForLocation(
    String locationKey, {
    String? todayLocalIso,
  }) async {
    final db = await _dbProvider();
    final rows = todayLocalIso != null
        ? await db.query(
            'weather_watchlist',
            where: 'location_key = ? AND date >= ?',
            whereArgs: <Object?>[locationKey, todayLocalIso],
            orderBy: 'date ASC, last_checked_at DESC',
          )
        : await db.query(
            'weather_watchlist',
            where: 'location_key = ?',
            whereArgs: <Object?>[locationKey],
            orderBy: 'date ASC, last_checked_at DESC',
          );
    // Keep latest model_source entry per date when multiple models exist.
    final byDate = <String, WatchlistEntry>{};
    for (final row in rows) {
      final entry = WatchlistEntry.fromMap(row);
      byDate.putIfAbsent(entry.date, () => entry);
    }
    return byDate.values.toList()..sort((a, b) => a.date.compareTo(b.date));
  }

  Future<WatchlistEntry?> getEntry({
    required String date,
    required String locationKey,
    required String modelSource,
  }) async {
    final db = await _dbProvider();
    final rows = await db.query(
      'weather_watchlist',
      where: 'date = ? AND location_key = ? AND model_source = ?',
      whereArgs: <Object?>[date, locationKey, modelSource],
    );
    if (rows.isEmpty) return null;
    return WatchlistEntry.fromMap(rows.first);
  }

  Future<void> upsertWatchlistEntries(List<WatchlistEntry> entries) async {
    final db = await _dbProvider();
    await db.transaction((txn) async {
      for (final entry in entries) {
        await txn.insert(
          'weather_watchlist',
          entry.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<int> pruneExpiredWatchlist(String todayLocalIso) async {
    final db = await _dbProvider();
    return db.delete(
      'weather_watchlist',
      where: 'date < ?',
      whereArgs: <Object?>[todayLocalIso],
    );
  }

  Future<bool> hasSlotKey(String slotKey) async {
    final db = await _dbProvider();
    final rows = await db.query(
      'weather_checks',
      columns: <String>['id'],
      where: 'slot_key = ?',
      whereArgs: <Object?>[slotKey],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> insertWeatherCheck({
    required String slotKey,
    required String locationKey,
    required String modelSource,
    required double latRounded,
    required double lonRounded,
    required List<DailyForecastPoint> days,
    required bool alertTriggered,
    String? alertSummaryBn,
    required String checkedAtUtcIso,
  }) async {
    final db = await _dbProvider();
    await db.transaction((txn) async {
      await txn.insert(
        'weather_checks',
        <String, Object?>{
          'slot_key': slotKey,
          'location_key': locationKey,
          'model_source': modelSource,
          'lat_rounded': latRounded,
          'lon_rounded': lonRounded,
          'forecast_json': jsonEncode(days.map((d) => d.toJson()).toList()),
          'alert_triggered': alertTriggered ? 1 : 0,
          'alert_summary_bn': alertSummaryBn,
          'checked_at': checkedAtUtcIso,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      await txn.rawDelete(
        '''
        DELETE FROM weather_checks
        WHERE id NOT IN (
          SELECT id FROM weather_checks ORDER BY checked_at DESC, id DESC LIMIT ?
        )
        ''',
        <Object?>[AppConstants.maxWeatherCheckRows],
      );
    });
  }

  Future<List<WeatherCheckEntry>> getRecentChecks({int limit = 20}) async {
    final db = await _dbProvider();
    final rows = await db.query(
      'weather_checks',
      orderBy: 'checked_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(WeatherCheckEntry.fromMap).toList();
  }

  Future<WeatherCheckEntry?> getLatestCheck() async {
    final list = await getRecentChecks(limit: 1);
    return list.isEmpty ? null : list.first;
  }
}
