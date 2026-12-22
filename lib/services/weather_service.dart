import 'dart:async';
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:kotha_system/kotha_system.dart';
import '../core/bangla_formatter.dart';
import '../core/constants.dart';
import '../core/errors.dart';
import '../data/models/watchlist_entry.dart';
import '../data/models/weather_check_entry.dart';
import '../data/repositories/event_log_repository.dart';
import '../data/repositories/prefs_repository.dart';
import '../data/repositories/weather_repository.dart';

class WeatherDiffResult {
  const WeatherDiffResult({
    required this.updatedEntries,
    required this.alertChanges,
    required this.summaryBn,
  });

  final List<WatchlistEntry> updatedEntries;
  final List<WeatherChangeAlert> alertChanges;
  final String summaryBn;

  bool get shouldAlert => alertChanges.isNotEmpty && summaryBn.isNotEmpty;
}

class WeatherFetchOutcome {
  const WeatherFetchOutcome({
    required this.days,
    required this.modelSource,
    required this.latRounded,
    required this.lonRounded,
    required this.locationKey,
    required this.placeLabel,
    required this.httpStatus,
    required this.latencyMs,
    required this.timezone,
    required this.diff,
    required this.skippedDuplicate,
    required this.suppressedForNight,
    required this.usedCachedLocation,
  });

  final List<DailyForecastPoint> days;
  final String modelSource;
  final double latRounded;
  final double lonRounded;
  final String locationKey;
  final String placeLabel;
  final int httpStatus;
  final int latencyMs;
  final String timezone;
  final WeatherDiffResult diff;
  final bool skippedDuplicate;
  final bool suppressedForNight;
  final bool usedCachedLocation;
}

class WeatherService {
  WeatherService({
    http.Client? httpClient,
    WeatherRepository? weatherRepo,
    PrefsRepository? prefsRepo,
    EventLogRepository? eventLogRepo,
  })  : _http = httpClient ?? http.Client(),
        _weatherRepo = weatherRepo ?? WeatherRepository(),
        _prefsRepo = prefsRepo ?? PrefsRepository(),
        _eventLogRepo = eventLogRepo ?? EventLogRepository();

  final http.Client _http;
  final WeatherRepository _weatherRepo;
  final PrefsRepository _prefsRepo;
  final EventLogRepository _eventLogRepo;

  static double roundCoord(double value) {
    final rounded = double.parse(value.toStringAsFixed(1));
    return rounded == 0.0 ? 0.0 : rounded;
  }

  static String slotKeyForDateHour(DateTime localNow, int slotHour) {
    final d =
        '${localNow.year.toString().padLeft(4, '0')}-${localNow.month.toString().padLeft(2, '0')}-${localNow.day.toString().padLeft(2, '0')}';
    return '$d@${slotHour.toString().padLeft(2, '0')}';
  }

  static int mapHourToSlot(int hour) {
    if (hour <= 10) return 6;
    if (hour <= 17) return 14;
    return 22;
  }

  static String localTodayIso(DateTime nowLocal) {
    return '${nowLocal.year.toString().padLeft(4, '0')}-${nowLocal.month.toString().padLeft(2, '0')}-${nowLocal.day.toString().padLeft(2, '0')}';
  }

  /// Pure Dart hysteresis diff engine (unit-tested in weather_hysteresis_test.dart).
  static WeatherDiffResult computeWatchlistDiff({
    required List<DailyForecastPoint> forecastDays,
    required String locationKey,
    required String modelSource,
    required String todayLocalIso,
    required String checkedAtUtcIso,
    required Map<String, WatchlistEntry> existingByDate,
    Map<String, WatchlistEntry> primaryFallbackByDate = const <String, WatchlistEntry>{},
    required bool advanceLastAlerted,
  }) {
    final updated = <WatchlistEntry>[];
    final changes = <WeatherChangeAlert>[];

    for (final day in forecastDays) {
      if (day.date.compareTo(todayLocalIso) < 0) continue;

      final existing = existingByDate[day.date] ??
          (modelSource == AppConstants.openMeteoModelFallback
              ? primaryFallbackByDate[day.date]
              : null);

      final prevRain = existing?.lastRainProb;
      final lastAlerted = existing?.lastAlertedProb;
      final newRain = day.rainProb.clamp(0, 100);

      WeatherTrend trend = WeatherTrend.unchanged;
      int? nextLastAlerted = lastAlerted;
      bool alert = false;

      if (newRain >= AppConstants.rainThresholdPercent && lastAlerted == null) {
        trend = WeatherTrend.newAlert;
        alert = true;
        if (advanceLastAlerted) nextLastAlerted = newRain;
      } else if (newRain >= AppConstants.rainThresholdPercent &&
          lastAlerted != null &&
          newRain - lastAlerted >= AppConstants.rainHysteresisDelta) {
        trend = WeatherTrend.increased;
        alert = true;
        if (advanceLastAlerted) nextLastAlerted = newRain;
      } else if (newRain >= AppConstants.rainThresholdPercent &&
          lastAlerted != null &&
          lastAlerted - newRain >= AppConstants.rainHysteresisDelta) {
        trend = WeatherTrend.decreased;
        alert = true;
        if (advanceLastAlerted) nextLastAlerted = newRain;
      } else if (newRain <= AppConstants.rainClearPercent && lastAlerted != null) {
        trend = WeatherTrend.cleared;
        alert = true;
        if (advanceLastAlerted) nextLastAlerted = null;
      } else {
        trend = WeatherTrend.unchanged;
      }

      if (alert) {
        changes.add(
          WeatherChangeAlert(
            dateIso: day.date,
            trend: trend,
            previousProb: lastAlerted,
            newProb: newRain,
          ),
        );
      }

      updated.add(
        WatchlistEntry(
          date: day.date,
          locationKey: locationKey,
          modelSource: modelSource,
          lastRainProb: newRain,
          previousRainProb: prevRain,
          lastAlertedProb: nextLastAlerted,
          trend: trend,
          lastCheckedAt: checkedAtUtcIso,
        ),
      );
    }

    final summaryBn = BanglaFormatter.formatConsolidatedWeatherAlert(
      changes,
      referenceDate: DateTime.tryParse(todayLocalIso),
    );

    return WeatherDiffResult(
      updatedEntries: updated,
      alertChanges: changes,
      summaryBn: summaryBn,
    );
  }

  Future<({double lat, double lon, bool cached, String? placeLabel})>
      _resolveLocation({required bool allowReverseGeocode}) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      final permission = await Geolocator.checkPermission();
      final granted = permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
      if (serviceEnabled && granted) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: AppConstants.gpsTimeout,
          ),
        );
        final rLat = roundCoord(pos.latitude);
        final rLon = roundCoord(pos.longitude);
        String? place;
        if (allowReverseGeocode) {
          try {
            place = await KothaSystem.reverseGeocode(rLat, rLon);
          } catch (_) {
            place = null;
          }
        }
        await _prefsRepo.setCachedLocation(
          latRounded: rLat,
          lonRounded: rLon,
          placeLabel: place,
        );
        return (lat: rLat, lon: rLon, cached: false, placeLabel: place);
      }
    } catch (_) {
      // Fall through to cached location when GPS is unavailable indoors.
    }

    final settings = await _prefsRepo.loadSettings();
    if (settings.cachedLat != null && settings.cachedLon != null) {
      return (
        lat: roundCoord(settings.cachedLat!),
        lon: roundCoord(settings.cachedLon!),
        cached: true,
        placeLabel: settings.cachedPlaceLabel,
      );
    }

    throw const AppFailure(
      code: 'location_unavailable',
      messageEn: 'Location permission or GPS is unavailable and no cached coordinate exists.',
      messageBn: 'লোকেশন পাওয়া যায়নি। অনুগ্রহ করে GPS ও লোকেশন পারমিশন চালু করুন।',
    );
  }

  Future<({List<DailyForecastPoint> days, String modelSource, int status, String timezone})>
      fetchOpenMeteo({
    required double latRounded,
    required double lonRounded,
  }) async {
    final primaryUri = Uri.parse(AppConstants.openMeteoBase).replace(
      queryParameters: <String, String>{
        'latitude': latRounded.toStringAsFixed(1),
        'longitude': lonRounded.toStringAsFixed(1),
        'daily': 'precipitation_probability_max',
        'models': AppConstants.openMeteoModelPrimary,
        'timezone': 'auto',
        'forecast_days': '7',
      },
    );

    final primaryResult = await _tryFetchUri(primaryUri, AppConstants.openMeteoModelPrimary);
    if (primaryResult != null) return primaryResult;

    final fallbackUri = Uri.parse(AppConstants.openMeteoBase).replace(
      queryParameters: <String, String>{
        'latitude': latRounded.toStringAsFixed(1),
        'longitude': lonRounded.toStringAsFixed(1),
        'daily': 'precipitation_probability_max',
        'timezone': 'auto',
        'forecast_days': '7',
      },
    );

    final fallbackResult =
        await _tryFetchUri(fallbackUri, AppConstants.openMeteoModelFallback);
    if (fallbackResult != null) return fallbackResult;

    throw const AppFailure(
      code: 'open_meteo_failed',
      messageEn: 'Both Open-Meteo ECMWF and best_match forecast requests failed.',
      messageBn: 'আবহাওয়ার ডেটা আনা যায়নি। ইন্টারনেট সংযোগ পরীক্ষা করুন।',
    );
  }

  Future<({List<DailyForecastPoint> days, String modelSource, int status, String timezone})?>
      _tryFetchUri(Uri uri, String modelSource) async {
    try {
      final resp = await _http.get(uri).timeout(AppConstants.weatherFetchTimeout);
      if (resp.statusCode != 200) return null;
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final daily = body['daily'] as Map<String, dynamic>?;
      final times = daily?['time'] as List<dynamic>?;
      final probs = daily?['precipitation_probability_max'] as List<dynamic>?;
      if (times == null || probs == null || times.isEmpty || times.length != probs.length) {
        return null;
      }
      final days = <DailyForecastPoint>[];
      for (var i = 0; i < times.length; i++) {
        final rawProb = probs[i];
        if (rawProb == null) return null;
        days.add(
          DailyForecastPoint(
            date: times[i] as String,
            rainProb: (rawProb as num).round().clamp(0, 100),
          ),
        );
      }
      return (
        days: days,
        modelSource: modelSource,
        status: resp.statusCode,
        timezone: (body['timezone'] as String?) ?? 'local',
      );
    } catch (_) {
      return null;
    }
  }

  Future<WeatherFetchOutcome> runCheck({
    required String slotKey,
    required bool isScheduledNightSlot,
    required bool isManual,
    String source = 'weather',
    DateTime? nowLocalOverride,
  }) async {
    final sw = Stopwatch()..start();
    final nowLocal = nowLocalOverride ?? DateTime.now();

    if (!isManual && await _weatherRepo.hasSlotKey(slotKey)) {
      return WeatherFetchOutcome(
        days: const <DailyForecastPoint>[],
        modelSource: AppConstants.openMeteoModelPrimary,
        latRounded: 0,
        lonRounded: 0,
        locationKey: '',
        placeLabel: '',
        httpStatus: 0,
        latencyMs: sw.elapsedMilliseconds,
        timezone: '',
        diff: const WeatherDiffResult(
          updatedEntries: <WatchlistEntry>[],
          alertChanges: <WeatherChangeAlert>[],
          summaryBn: '',
        ),
        skippedDuplicate: true,
        suppressedForNight: false,
        usedCachedLocation: false,
      );
    }

    final settings = await _prefsRepo.loadSettings();
    final loc = await _resolveLocation(allowReverseGeocode: isManual);
    final locationKey = BanglaFormatter.locationKeyFromCoords(loc.lat, loc.lon);
    final placeLabel = (loc.placeLabel != null && loc.placeLabel!.isNotEmpty)
        ? loc.placeLabel!
        : (settings.cachedPlaceLabel ?? BanglaFormatter.formatCoordLabel(loc.lat, loc.lon));

    final fetched = await fetchOpenMeteo(
      latRounded: loc.lat,
      lonRounded: loc.lon,
    );
    sw.stop();

    final todayIso = fetched.days.isNotEmpty
        ? fetched.days.first.date
        : localTodayIso(nowLocal);
    final checkedAtUtc = DateTime.now().toUtc().toIso8601String();

    await _weatherRepo.pruneExpiredWatchlist(todayIso);

    final existingByDate = <String, WatchlistEntry>{};
    final primaryFallbackByDate = <String, WatchlistEntry>{};
    for (final day in fetched.days) {
      final ex = await _weatherRepo.getEntry(
        date: day.date,
        locationKey: locationKey,
        modelSource: fetched.modelSource,
      );
      if (ex != null) existingByDate[day.date] = ex;
      if (fetched.modelSource == AppConstants.openMeteoModelFallback) {
        final primaryEx = await _weatherRepo.getEntry(
          date: day.date,
          locationKey: locationKey,
          modelSource: AppConstants.openMeteoModelPrimary,
        );
        if (primaryEx != null) primaryFallbackByDate[day.date] = primaryEx;
      }
    }

    final suppressedForNight = isScheduledNightSlot && !settings.nightAlertEnabled;
    final diff = computeWatchlistDiff(
      forecastDays: fetched.days,
      locationKey: locationKey,
      modelSource: fetched.modelSource,
      todayLocalIso: todayIso,
      checkedAtUtcIso: checkedAtUtc,
      existingByDate: existingByDate,
      primaryFallbackByDate: primaryFallbackByDate,
      advanceLastAlerted: !suppressedForNight,
    );

    await _weatherRepo.upsertWatchlistEntries(diff.updatedEntries);
    await _weatherRepo.insertWeatherCheck(
      slotKey: slotKey,
      locationKey: locationKey,
      modelSource: fetched.modelSource,
      latRounded: loc.lat,
      lonRounded: loc.lon,
      days: fetched.days,
      alertTriggered: diff.shouldAlert && !suppressedForNight,
      alertSummaryBn: diff.shouldAlert ? diff.summaryBn : null,
      checkedAtUtcIso: checkedAtUtc,
    );

    await _eventLogRepo.log(
      source: source,
      latencyMs: sw.elapsedMilliseconds,
      status: fetched.modelSource == AppConstants.openMeteoModelPrimary
          ? 'ok'
          : 'fallback',
      message:
          '${fetched.modelSource} HTTP ${fetched.status} ($locationKey)${suppressedForNight ? " [night muted]" : ""}',
    );

    return WeatherFetchOutcome(
      days: fetched.days,
      modelSource: fetched.modelSource,
      latRounded: loc.lat,
      lonRounded: loc.lon,
      locationKey: locationKey,
      placeLabel: placeLabel,
      httpStatus: fetched.status,
      latencyMs: sw.elapsedMilliseconds,
      timezone: fetched.timezone,
      diff: diff,
      skippedDuplicate: false,
      suppressedForNight: suppressedForNight,
      usedCachedLocation: loc.cached,
    );
  }
}
