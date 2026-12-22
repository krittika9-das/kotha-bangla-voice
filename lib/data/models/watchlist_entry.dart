import '../../core/bangla_formatter.dart';
import '../../core/constants.dart';

class WatchlistEntry {
  const WatchlistEntry({
    required this.date,
    required this.locationKey,
    required this.modelSource,
    required this.lastRainProb,
    required this.previousRainProb,
    required this.lastAlertedProb,
    required this.trend,
    required this.lastCheckedAt,
  });

  final String date;
  final String locationKey;
  final String modelSource;
  final int lastRainProb;
  final int? previousRainProb;
  final int? lastAlertedProb;
  final WeatherTrend trend;
  final String lastCheckedAt;

  bool get isWatchlisted => lastRainProb >= AppConstants.rainThresholdPercent;

  factory WatchlistEntry.fromMap(Map<String, Object?> map) {
    return WatchlistEntry(
      date: map['date']! as String,
      locationKey: map['location_key']! as String,
      modelSource: map['model_source']! as String,
      lastRainProb: map['last_rain_prob']! as int,
      previousRainProb: map['previous_rain_prob'] as int?,
      lastAlertedProb: map['last_alerted_prob'] as int?,
      trend: WeatherTrend.fromDb(map['trend']! as String),
      lastCheckedAt: map['last_checked_at']! as String,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'date': date,
      'location_key': locationKey,
      'model_source': modelSource,
      'last_rain_prob': lastRainProb,
      'previous_rain_prob': previousRainProb,
      'last_alerted_prob': lastAlertedProb,
      'trend': trend.dbValue,
      'last_checked_at': lastCheckedAt,
    };
  }
}
