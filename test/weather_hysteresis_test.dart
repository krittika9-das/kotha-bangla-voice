import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_bangla_voice/core/bangla_formatter.dart';
import 'package:kotha_bangla_voice/data/models/watchlist_entry.dart';
import 'package:kotha_bangla_voice/data/models/weather_check_entry.dart';
import 'package:kotha_bangla_voice/services/weather_service.dart';

void main() {
  const locKey = '22.6,88.4';
  const today = '2026-12-22';
  const nowUtc = '2026-12-22T08:30:00Z';

  test('triggers new alert on >=30% with no prior alerted prob', () {
    final res = WeatherService.computeWatchlistDiff(
      forecastDays: const <DailyForecastPoint>[
        DailyForecastPoint(date: '2026-12-24', rainProb: 35),
      ],
      locationKey: locKey,
      modelSource: 'ecmwf_ifs025',
      todayLocalIso: today,
      checkedAtUtcIso: nowUtc,
      existingByDate: const <String, WatchlistEntry>{},
      advanceLastAlerted: true,
    );
    expect(res.shouldAlert, isTrue);
    expect(res.updatedEntries.first.trend, WeatherTrend.newAlert);
    expect(res.updatedEntries.first.lastAlertedProb, 35);
  });

  test('suppresses <10% jitter and 21..29% deadband', () {
    final existing = <String, WatchlistEntry>{
      '2026-12-24': const WatchlistEntry(
        date: '2026-12-24',
        locationKey: locKey,
        modelSource: 'ecmwf_ifs025',
        lastRainProb: 35,
        previousRainProb: 30,
        lastAlertedProb: 35,
        trend: WeatherTrend.newAlert,
        lastCheckedAt: nowUtc,
      ),
    };
    final jitter = WeatherService.computeWatchlistDiff(
      forecastDays: const <DailyForecastPoint>[
        DailyForecastPoint(date: '2026-12-24', rainProb: 41),
      ],
      locationKey: locKey,
      modelSource: 'ecmwf_ifs025',
      todayLocalIso: today,
      checkedAtUtcIso: nowUtc,
      existingByDate: existing,
      advanceLastAlerted: true,
    );
    expect(jitter.shouldAlert, isFalse);
    expect(jitter.updatedEntries.first.trend, WeatherTrend.unchanged);

    final deadband = WeatherService.computeWatchlistDiff(
      forecastDays: const <DailyForecastPoint>[
        DailyForecastPoint(date: '2026-12-24', rainProb: 25),
      ],
      locationKey: locKey,
      modelSource: 'ecmwf_ifs025',
      todayLocalIso: today,
      checkedAtUtcIso: nowUtc,
      existingByDate: existing,
      advanceLastAlerted: true,
    );
    expect(deadband.shouldAlert, isFalse);
    expect(deadband.updatedEntries.first.lastAlertedProb, 35);
  });

  test('clears <=20% and resets lastAlertedProb to null', () {
    final existing = <String, WatchlistEntry>{
      '2026-12-24': const WatchlistEntry(
        date: '2026-12-24',
        locationKey: locKey,
        modelSource: 'ecmwf_ifs025',
        lastRainProb: 40,
        previousRainProb: 30,
        lastAlertedProb: 40,
        trend: WeatherTrend.newAlert,
        lastCheckedAt: nowUtc,
      ),
    };
    final cleared = WeatherService.computeWatchlistDiff(
      forecastDays: const <DailyForecastPoint>[
        DailyForecastPoint(date: '2026-12-24', rainProb: 18),
      ],
      locationKey: locKey,
      modelSource: 'ecmwf_ifs025',
      todayLocalIso: today,
      checkedAtUtcIso: nowUtc,
      existingByDate: existing,
      advanceLastAlerted: true,
    );
    expect(cleared.shouldAlert, isTrue);
    expect(cleared.updatedEntries.first.trend, WeatherTrend.cleared);
    expect(cleared.updatedEntries.first.lastAlertedProb, isNull);
  });

  test('night alert muted preserves lastAlertedProb for morning check', () {
    final res = WeatherService.computeWatchlistDiff(
      forecastDays: const <DailyForecastPoint>[
        DailyForecastPoint(date: '2026-12-24', rainProb: 55),
      ],
      locationKey: locKey,
      modelSource: 'ecmwf_ifs025',
      todayLocalIso: today,
      checkedAtUtcIso: nowUtc,
      existingByDate: const <String, WatchlistEntry>{},
      advanceLastAlerted: false,
    );
    expect(res.shouldAlert, isTrue);
    expect(res.updatedEntries.first.lastAlertedProb, isNull);
  });

  test('transient best_match fallback reuses primary ecmwf baseline', () {
    final primary = <String, WatchlistEntry>{
      '2026-12-24': const WatchlistEntry(
        date: '2026-12-24',
        locationKey: locKey,
        modelSource: 'ecmwf_ifs025',
        lastRainProb: 40,
        previousRainProb: null,
        lastAlertedProb: 40,
        trend: WeatherTrend.newAlert,
        lastCheckedAt: nowUtc,
      ),
    };
    final res = WeatherService.computeWatchlistDiff(
      forecastDays: const <DailyForecastPoint>[
        DailyForecastPoint(date: '2026-12-24', rainProb: 42),
      ],
      locationKey: locKey,
      modelSource: 'best_match',
      todayLocalIso: today,
      checkedAtUtcIso: nowUtc,
      existingByDate: const <String, WatchlistEntry>{},
      primaryFallbackByDate: primary,
      advanceLastAlerted: true,
    );
    expect(res.shouldAlert, isFalse);
  });

  test('maps WorkManager hours cleanly into 06/14/22 slots', () {
    expect(WeatherService.mapHourToSlot(3), 6);
    expect(WeatherService.mapHourToSlot(10), 6);
    expect(WeatherService.mapHourToSlot(11), 14);
    expect(WeatherService.mapHourToSlot(17), 14);
    expect(WeatherService.mapHourToSlot(18), 22);
    expect(WeatherService.mapHourToSlot(23), 22);
  });
}
