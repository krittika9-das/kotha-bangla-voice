import 'dart:convert';

class DailyForecastPoint {
  const DailyForecastPoint({
    required this.date,
    required this.rainProb,
  });

  final String date;
  final int rainProb;

  Map<String, Object?> toJson() => <String, Object?>{
        'date': date,
        'rain_prob': rainProb,
      };

  factory DailyForecastPoint.fromJson(Map<String, dynamic> json) {
    return DailyForecastPoint(
      date: json['date'] as String,
      rainProb: (json['rain_prob'] as num).toInt(),
    );
  }
}

class WeatherCheckEntry {
  const WeatherCheckEntry({
    required this.id,
    required this.slotKey,
    required this.locationKey,
    required this.modelSource,
    required this.latRounded,
    required this.lonRounded,
    required this.days,
    required this.alertTriggered,
    required this.alertSummaryBn,
    required this.checkedAt,
  });

  final int id;
  final String slotKey;
  final String locationKey;
  final String modelSource;
  final double latRounded;
  final double lonRounded;
  final List<DailyForecastPoint> days;
  final bool alertTriggered;
  final String? alertSummaryBn;
  final String checkedAt;

  factory WeatherCheckEntry.fromMap(Map<String, Object?> map) {
    final decoded = jsonDecode(map['forecast_json']! as String) as List<dynamic>;
    final days = decoded
        .map((e) => DailyForecastPoint.fromJson(e as Map<String, dynamic>))
        .toList();
    return WeatherCheckEntry(
      id: map['id']! as int,
      slotKey: map['slot_key']! as String,
      locationKey: map['location_key']! as String,
      modelSource: map['model_source']! as String,
      latRounded: (map['lat_rounded']! as num).toDouble(),
      lonRounded: (map['lon_rounded']! as num).toDouble(),
      days: days,
      alertTriggered: (map['alert_triggered'] as int? ?? 0) == 1,
      alertSummaryBn: map['alert_summary_bn'] as String?,
      checkedAt: map['checked_at']! as String,
    );
  }
}
