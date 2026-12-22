import 'package:sqflite/sqflite.dart';
import '../../core/bangla_formatter.dart';
import '../../core/constants.dart';
import '../database.dart';
import '../models/app_settings.dart';

class PrefsRepository {
  PrefsRepository({Future<Database> Function()? dbProvider})
      : _dbProvider = dbProvider ?? (() => AppDatabase.instance);

  final Future<Database> Function() _dbProvider;

  Future<Map<String, String>> _readAll() async {
    final db = await _dbProvider();
    final rows = await db.query('app_prefs');
    return <String, String>{
      for (final r in rows) r['key']! as String: r['value']! as String,
    };
  }

  Future<void> setRaw(String key, String value) async {
    final db = await _dbProvider();
    await db.insert(
      'app_prefs',
      <String, Object?>{'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> getRaw(String key) async {
    final db = await _dbProvider();
    final rows = await db.query(
      'app_prefs',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>[key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value']! as String;
  }

  Future<AppSettings> loadSettings({DateTime? nowUtc}) async {
    final map = await _readAll();
    final periodNow = BanglaFormatter.utcPeriodKey(nowUtc ?? DateTime.now().toUtc());
    final savedPeriod = map[AppConstants.prefElevenCharsPeriod] ?? periodNow;
    double charsMonth =
        double.tryParse(map[AppConstants.prefElevenCharsMonth] ?? '') ?? 0;
    if (savedPeriod != periodNow) {
      charsMonth = 0;
      await setRaw(AppConstants.prefElevenCharsPeriod, periodNow);
      await setRaw(AppConstants.prefElevenCharsMonth, '0');
    }

    return AppSettings(
      privacyDisclosureSeen: map[AppConstants.prefPrivacySeen] == 'true',
      offlineOnlyVoice: map[AppConstants.prefOfflineOnly] == 'true',
      elevenLabsEnabled: (map[AppConstants.prefElevenEnabled] ?? 'true') == 'true',
      edgeTtsEnabled: (map[AppConstants.prefEdgeEnabled] ?? 'true') == 'true',
      weatherAutoEnabled: (map[AppConstants.prefWeatherAuto] ?? 'true') == 'true',
      nightAlertEnabled: (map[AppConstants.prefNightAlert] ?? 'true') == 'true',
      defaultRepeatTwice:
          (map[AppConstants.prefDefaultRepeat2x] ?? 'true') == 'true',
      edgeVoiceId: map[AppConstants.prefEdgeVoiceId] ?? AppConstants.edgeDefaultVoice,
      elevenCharsMonth: charsMonth,
      elevenCharsPeriod: periodNow,
      elevenQuotaLimit:
          int.tryParse(map[AppConstants.prefElevenQuotaLimit] ?? '') ?? 10000,
      elevenCbUntil: map[AppConstants.prefElevenCbUntil],
      elevenCbReason: map[AppConstants.prefElevenCbReason],
      edgeCbUntil: map[AppConstants.prefEdgeCbUntil],
      edgeFailStreak: int.tryParse(map[AppConstants.prefEdgeFailStreak] ?? '') ?? 0,
      keystoreRecoveredNotice: map[AppConstants.prefKeystoreRecovered] == 'true',
      cachedLat: double.tryParse(map[AppConstants.prefCachedLat] ?? ''),
      cachedLon: double.tryParse(map[AppConstants.prefCachedLon] ?? ''),
      cachedPlaceLabel: map[AppConstants.prefCachedPlaceLabel],
      schedulerMode: map[AppConstants.prefSchedulerMode] ?? 'exact',
    );
  }

  Future<void> addElevenLabsUsage(double credits, {DateTime? nowUtc}) async {
    final db = await _dbProvider();
    final periodNow = BanglaFormatter.utcPeriodKey(nowUtc ?? DateTime.now().toUtc());
    await db.transaction((txn) async {
      final rows = await txn.query(
        'app_prefs',
        where: 'key IN (?, ?)',
        whereArgs: <Object?>[
          AppConstants.prefElevenCharsMonth,
          AppConstants.prefElevenCharsPeriod,
        ],
      );
      final map = <String, String>{
        for (final r in rows) r['key']! as String: r['value']! as String,
      };
      final savedPeriod = map[AppConstants.prefElevenCharsPeriod];
      final current = savedPeriod == periodNow
          ? (double.tryParse(map[AppConstants.prefElevenCharsMonth] ?? '') ?? 0)
          : 0.0;
      final next = current + credits;
      await txn.insert(
        'app_prefs',
        <String, Object?>{
          'key': AppConstants.prefElevenCharsPeriod,
          'value': periodNow,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert(
        'app_prefs',
        <String, Object?>{
          'key': AppConstants.prefElevenCharsMonth,
          'value': next.toStringAsFixed(1),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> setCachedLocation({
    required double latRounded,
    required double lonRounded,
    String? placeLabel,
  }) async {
    await setRaw(AppConstants.prefCachedLat, latRounded.toStringAsFixed(1));
    await setRaw(AppConstants.prefCachedLon, lonRounded.toStringAsFixed(1));
    if (placeLabel != null && placeLabel.trim().isNotEmpty) {
      await setRaw(AppConstants.prefCachedPlaceLabel, placeLabel.trim());
    }
  }

  Future<void> clearElevenLabsCb() async {
    await setRaw(AppConstants.prefElevenCbUntil, '');
    await setRaw(AppConstants.prefElevenCbReason, '');
  }

  Future<void> setElevenLabsCb({
    required String until,
    required String reason,
  }) async {
    await setRaw(AppConstants.prefElevenCbUntil, until);
    await setRaw(AppConstants.prefElevenCbReason, reason);
  }

  Future<int> recordEdgeFailure({DateTime? nowUtc}) async {
    final settings = await loadSettings(nowUtc: nowUtc);
    final streak = settings.edgeFailStreak + 1;
    await setRaw(AppConstants.prefEdgeFailStreak, streak.toString());
    if (streak >= AppConstants.tier2StrikeLimit) {
      final until = (nowUtc ?? DateTime.now().toUtc())
          .add(AppConstants.tier2StrikeCooldown)
          .toIso8601String();
      await setRaw(AppConstants.prefEdgeCbUntil, until);
    }
    return streak;
  }

  Future<void> resetEdgeFailureStreak() async {
    await setRaw(AppConstants.prefEdgeFailStreak, '0');
    await setRaw(AppConstants.prefEdgeCbUntil, '');
  }

  // Cross-isolate speech lock via SQLite row id = 1.
  Future<bool> acquireSpeechLock(String owner, {DateTime? nowUtc}) async {
    final db = await _dbProvider();
    final now = (nowUtc ?? DateTime.now().toUtc());
    final expires = now.add(AppConstants.speechLockLease).toIso8601String();
    final nowIso = now.toIso8601String();

    return db.transaction<bool>((txn) async {
      final rows = await txn.query('speech_lock', where: 'id = 1');
      if (rows.isEmpty) {
        await txn.insert('speech_lock', <String, Object?>{
          'id': 1,
          'owner': owner,
          'expires_at': expires,
        });
        return true;
      }
      final existingOwner = rows.first['owner'] as String?;
      final existingExpires = rows.first['expires_at'] as String?;
      final expired = existingExpires == null ||
          existingExpires.isEmpty ||
          existingExpires.compareTo(nowIso) <= 0;
      if (existingOwner == null || existingOwner.isEmpty || existingOwner == owner || expired) {
        await txn.update(
          'speech_lock',
          <String, Object?>{'owner': owner, 'expires_at': expires},
          where: 'id = 1',
        );
        return true;
      }
      return false;
    });
  }

  Future<void> extendSpeechLock(String owner, {DateTime? nowUtc}) async {
    final db = await _dbProvider();
    final expires = (nowUtc ?? DateTime.now().toUtc())
        .add(AppConstants.speechLockLease)
        .toIso8601String();
    await db.update(
      'speech_lock',
      <String, Object?>{'expires_at': expires},
      where: 'id = 1 AND owner = ?',
      whereArgs: <Object?>[owner],
    );
  }

  Future<void> releaseSpeechLock(String owner) async {
    final db = await _dbProvider();
    await db.update(
      'speech_lock',
      <String, Object?>{'owner': null, 'expires_at': null},
      where: 'id = 1 AND owner = ?',
      whereArgs: <Object?>[owner],
    );
  }
}
