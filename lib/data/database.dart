import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();

  static const int schemaVersion = 1;
  static const String dbFileName = 'kotha_local.db';

  static Database? _instance;
  static Future<Database>? _openingFuture;
  static DatabaseFactory? _overrideFactory;
  static String? _overridePath;

  static void configureForTesting({
    required DatabaseFactory factory,
    String path = inMemoryDatabasePath,
  }) {
    _overrideFactory = factory;
    _overridePath = path;
  }

  static Future<void> resetForTesting() async {
    await close();
    _overrideFactory = null;
    _overridePath = null;
  }

  static Future<Database> get instance {
    final existing = _instance;
    if (existing != null && existing.isOpen) return Future<Database>.value(existing);
    final opening = _openingFuture;
    if (opening != null) return opening;

    final future = _open();
    _openingFuture = future;
    future.whenComplete(() {
      if (identical(_openingFuture, future)) {
        _openingFuture = null;
      }
    });
    return future;
  }

  static Future<Database> _open() async {
    final factory = _overrideFactory ?? databaseFactory;
    final dbPath = _overridePath ?? p.join(await factory.getDatabasesPath(), dbFileName);

    final db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          try {
            await db.execute('PRAGMA foreign_keys = ON;');
          } catch (_) {}
          try {
            await db.rawQuery('PRAGMA busy_timeout = 5000;');
          } catch (_) {}
          try {
            await db.rawQuery('PRAGMA journal_mode = WAL;');
          } catch (_) {
            // Some Android ROMs or in-memory test configurations reject WAL pragma.
          }
        },
        onCreate: (db, version) async {
          await createSchemaV1(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await runMigrations(db, oldVersion, newVersion);
        },
        onDowngrade: (db, oldVersion, newVersion) async {
          await db.insert('event_log', <String, Object?>{
            'timestamp': DateTime.now().toUtc().toIso8601String(),
            'source': 'system',
            'source_tier': 'none',
            'cache_hit': 0,
            'chars_used': 0,
            'latency_ms': 0,
            'status': 'fallback',
            'message': 'Database opened with older schema $newVersion over $oldVersion (data kept).',
          });
        },
      ),
    );
    _instance = db;
    return db;
  }

  static Future<void> createSchemaV1(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        alarm_id INTEGER NOT NULL UNIQUE,
        title TEXT NOT NULL CHECK(length(trim(title)) > 0),
        hour INTEGER NOT NULL CHECK(hour BETWEEN 0 AND 23),
        minute INTEGER NOT NULL CHECK(minute BETWEEN 0 AND 59),
        scheduled_date TEXT,
        repeat_mode TEXT NOT NULL CHECK(repeat_mode IN ('once','daily','weekdays','weekends')),
        repeat_twice INTEGER NOT NULL DEFAULT 0 CHECK(repeat_twice IN (0,1)),
        is_enabled INTEGER NOT NULL DEFAULT 1 CHECK(is_enabled IN (0,1)),
        status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','completed')),
        last_fired_at TEXT,
        last_completed_local_date TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        CHECK((repeat_mode = 'once' AND scheduled_date IS NOT NULL) OR (repeat_mode != 'once' AND scheduled_date IS NULL))
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS weather_watchlist (
        date TEXT NOT NULL,
        location_key TEXT NOT NULL,
        model_source TEXT NOT NULL CHECK(model_source IN ('ecmwf_ifs025','best_match')),
        last_rain_prob INTEGER NOT NULL CHECK(last_rain_prob BETWEEN 0 AND 100),
        previous_rain_prob INTEGER,
        last_alerted_prob INTEGER,
        trend TEXT NOT NULL CHECK(trend IN ('new','increased','decreased','unchanged','cleared')),
        last_checked_at TEXT NOT NULL,
        PRIMARY KEY (date, location_key, model_source)
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS weather_checks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        slot_key TEXT NOT NULL UNIQUE,
        location_key TEXT NOT NULL,
        model_source TEXT NOT NULL,
        lat_rounded REAL NOT NULL,
        lon_rounded REAL NOT NULL,
        forecast_json TEXT NOT NULL,
        alert_triggered INTEGER NOT NULL DEFAULT 0 CHECK(alert_triggered IN (0,1)),
        alert_summary_bn TEXT,
        checked_at TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS event_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        timestamp TEXT NOT NULL,
        source TEXT NOT NULL CHECK(source IN ('task','weather','diagnostic','system')),
        source_tier TEXT CHECK(source_tier IN ('elevenlabs','edge_tts','offline_tts','none')),
        cache_hit INTEGER NOT NULL DEFAULT 0 CHECK(cache_hit IN (0,1)),
        chars_used REAL NOT NULL DEFAULT 0,
        latency_ms INTEGER,
        status TEXT NOT NULL CHECK(status IN ('ok','fallback','error','skipped')),
        message TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_prefs (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS speech_lock (
        id INTEGER PRIMARY KEY CHECK(id = 1),
        owner TEXT,
        expires_at TEXT
      );
    ''');

    await db.execute('CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status, is_enabled, hour, minute);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_watchlist_date ON weather_watchlist(date);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_event_log_ts ON event_log(timestamp DESC);');
  }

  static Future<void> runMigrations(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // Future additive schema steps go here guarded by `if (oldVersion < N)`.
    if (oldVersion < 1) {
      await createSchemaV1(db);
    }
  }

  static Future<void> close() async {
    final existing = _instance;
    _instance = null;
    if (existing != null && existing.isOpen) {
      await existing.close();
    }
  }
}
