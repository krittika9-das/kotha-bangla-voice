import 'package:sqflite/sqflite.dart';
import '../../core/constants.dart';
import '../database.dart';
import '../models/event_log_entry.dart';

class EventLogRepository {
  EventLogRepository({Future<Database> Function()? dbProvider})
      : _dbProvider = dbProvider ?? (() => AppDatabase.instance);

  final Future<Database> Function() _dbProvider;

  Future<void> log({
    required String source,
    String sourceTier = 'none',
    bool cacheHit = false,
    double charsUsed = 0,
    int? latencyMs,
    required String status,
    String? message,
  }) async {
    final db = await _dbProvider();
    // Sanitize message length so logs never retain full task text or API keys.
    final sanitized = message == null
        ? null
        : (message.length > 180 ? '${message.substring(0, 177)}...' : message);
    await db.transaction((txn) async {
      await txn.insert('event_log', <String, Object?>{
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'source': source,
        'source_tier': sourceTier,
        'cache_hit': cacheHit ? 1 : 0,
        'chars_used': charsUsed,
        'latency_ms': latencyMs,
        'status': status,
        'message': sanitized,
      });
      await txn.rawDelete(
        '''
        DELETE FROM event_log
        WHERE id NOT IN (
          SELECT id FROM event_log ORDER BY id DESC LIMIT ?
        )
        ''',
        <Object?>[AppConstants.maxEventLogRows],
      );
    });
  }

  Future<List<EventLogEntry>> getRecent({int limit = 20}) async {
    final db = await _dbProvider();
    final rows = await db.query(
      'event_log',
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(EventLogEntry.fromMap).toList();
  }
}
