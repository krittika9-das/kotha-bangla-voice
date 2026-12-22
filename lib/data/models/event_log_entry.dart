class EventLogEntry {
  const EventLogEntry({
    required this.id,
    required this.timestamp,
    required this.source,
    required this.sourceTier,
    required this.cacheHit,
    required this.charsUsed,
    required this.latencyMs,
    required this.status,
    required this.message,
  });

  final int id;
  final String timestamp;
  final String source;
  final String sourceTier;
  final bool cacheHit;
  final double charsUsed;
  final int? latencyMs;
  final String status;
  final String? message;

  factory EventLogEntry.fromMap(Map<String, Object?> map) {
    return EventLogEntry(
      id: map['id']! as int,
      timestamp: map['timestamp']! as String,
      source: map['source']! as String,
      sourceTier: (map['source_tier'] as String?) ?? 'none',
      cacheHit: (map['cache_hit'] as int? ?? 0) == 1,
      charsUsed: (map['chars_used'] as num? ?? 0).toDouble(),
      latencyMs: map['latency_ms'] as int?,
      status: map['status']! as String,
      message: map['message'] as String?,
    );
  }
}
