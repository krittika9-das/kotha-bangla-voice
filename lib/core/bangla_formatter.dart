import 'constants.dart';

enum WeatherTrend {
  newAlert('new'),
  increased('increased'),
  decreased('decreased'),
  cleared('cleared'),
  unchanged('unchanged');

  const WeatherTrend(this.dbValue);
  final String dbValue;

  static WeatherTrend fromDb(String value) {
    return WeatherTrend.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => WeatherTrend.unchanged,
    );
  }
}

class WeatherChangeAlert {
  const WeatherChangeAlert({
    required this.dateIso,
    required this.trend,
    required this.previousProb,
    required this.newProb,
  });

  final String dateIso;
  final WeatherTrend trend;
  final int? previousProb;
  final int newProb;
}

class BanglaFormatter {
  BanglaFormatter._();

  static const List<String> _bnDigits = <String>[
    '০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯',
  ];

  static const Map<int, String> _bnWeekdays = <int, String>{
    DateTime.monday: 'সোমবার',
    DateTime.tuesday: 'মঙ্গলবার',
    DateTime.wednesday: 'বুধবার',
    DateTime.thursday: 'বৃহস্পতিবার',
    DateTime.friday: 'শুক্রবার',
    DateTime.saturday: 'শনিবার',
    DateTime.sunday: 'রবিবার',
  };

  static const Map<int, String> _shortEnWeekdays = <int, String>{
    DateTime.monday: 'Mon',
    DateTime.tuesday: 'Tue',
    DateTime.wednesday: 'Wed',
    DateTime.thursday: 'Thu',
    DateTime.friday: 'Fri',
    DateTime.saturday: 'Sat',
    DateTime.sunday: 'Sun',
  };

  static String toBanglaDigits(Object value) {
    final s = value.toString();
    final out = StringBuffer();
    for (final code in s.runes) {
      final ch = String.fromCharCode(code);
      final digit = int.tryParse(ch);
      if (digit != null) {
        out.write(_bnDigits[digit]);
      } else {
        out.write(ch);
      }
    }
    return out.toString();
  }

  static String shortEnglishDay(String dateIso) {
    final dt = DateTime.tryParse(dateIso);
    if (dt == null) return dateIso;
    return _shortEnWeekdays[dt.weekday] ?? dateIso;
  }

  static String banglaDayName(String dateIso, {DateTime? referenceDate}) {
    final dt = DateTime.tryParse(dateIso);
    if (dt == null) return dateIso;
    if (referenceDate != null) {
      final ref = DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
      final target = DateTime(dt.year, dt.month, dt.day);
      final diff = target.difference(ref).inDays;
      if (diff == 0) return 'আজ';
      if (diff == 1) return 'আগামীকাল';
    }
    return _bnWeekdays[dt.weekday] ?? dateIso;
  }

  static String formatTaskSpeech(String title) {
    return 'মনে করিয়ে দিচ্ছি: ${title.trim()}';
  }

  static String formatConsolidatedWeatherAlert(
    List<WeatherChangeAlert> changes, {
    DateTime? referenceDate,
  }) {
    if (changes.isEmpty) return '';
    final sorted = List<WeatherChangeAlert>.from(changes)
      ..sort((a, b) => a.dateIso.compareTo(b.dateIso));

    final visible = sorted.take(AppConstants.maxSpokenChangedDays).toList();
    final remaining = sorted.length - visible.length;

    final parts = <String>[];
    for (final c in visible) {
      final dayName = banglaDayName(c.dateIso, referenceDate: referenceDate);
      final newBn = toBanglaDigits(c.newProb);
      final prevBn = c.previousProb != null ? toBanglaDigits(c.previousProb!) : '';
      switch (c.trend) {
        case WeatherTrend.newAlert:
          parts.add('$dayName বৃষ্টির সম্ভাবনা $newBn শতাংশ');
        case WeatherTrend.increased:
          parts.add('$dayName বৃষ্টির সম্ভাবনা $prevBn থেকে বেড়ে $newBn শতাংশ হয়েছে');
        case WeatherTrend.decreased:
          parts.add('$dayName বৃষ্টির সম্ভাবনা $prevBn থেকে কমে $newBn শতাংশ হয়েছে');
        case WeatherTrend.cleared:
          parts.add('$dayName বৃষ্টির সম্ভাবনা কমে $newBn শতাংশে নেমেছে');
        case WeatherTrend.unchanged:
          continue;
      }
    }

    if (parts.isEmpty) return '';
    final base = 'বৃষ্টির আপডেট: ${parts.join('; ')}।';
    if (remaining > 0) {
      return '$base এবং আরও ${toBanglaDigits(remaining)}টি দিনের আপডেট রয়েছে।';
    }
    return base;
  }

  static String formatTime12h(int hour, int minute) {
    final period = hour >= 12 ? 'PM' : 'AM';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    return '${h12.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')} $period';
  }

  static String formatCoordLabel(double lat, double lon) {
    final ns = lat >= 0 ? 'N' : 'S';
    final ew = lon >= 0 ? 'E' : 'W';
    return '${lat.abs().toStringAsFixed(1)}°$ns, ${lon.abs().toStringAsFixed(1)}°$ew';
  }

  static String locationKeyFromCoords(double lat, double lon) {
    double round1(double v) {
      final rounded = double.parse(v.toStringAsFixed(1));
      return rounded == 0.0 ? 0.0 : rounded;
    }

    final rLat = round1(lat).toStringAsFixed(1);
    final rLon = round1(lon).toStringAsFixed(1);
    final normLat = rLat == '-0.0' ? '0.0' : rLat;
    final normLon = rLon == '-0.0' ? '0.0' : rLon;
    return '$normLat,$normLon';
  }

  static String escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String normalizeTextForCache(String input) {
    return input.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  static String utcPeriodKey(DateTime utcNow) {
    final u = utcNow.toUtc();
    return '${u.year.toString().padLeft(4, '0')}-${u.month.toString().padLeft(2, '0')}';
  }
}
