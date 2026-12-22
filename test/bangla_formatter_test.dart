import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_bangla_voice/core/bangla_formatter.dart';

void main() {
  test('converts ASCII digits to Bengali digits', () {
    expect(BanglaFormatter.toBanglaDigits(55), '৫৫');
    expect(BanglaFormatter.toBanglaDigits('30%'), '৩০%');
    expect(BanglaFormatter.toBanglaDigits(1024), '১০২৪');
  });

  test('normalizes -0.0 in locationKeyFromCoords', () {
    expect(BanglaFormatter.locationKeyFromCoords(-0.01, -0.04), '0.0,0.0');
    expect(BanglaFormatter.locationKeyFromCoords(22.5726, 88.3639), '22.6,88.4');
  });

  test('formats task speech template verbatim', () {
    expect(
      BanglaFormatter.formatTaskSpeech('  সকাল ৭টায় ট্রেনে উঠব  '),
      'মনে করিয়ে দিচ্ছি: সকাল ৭টায় ট্রেনে উঠব',
    );
  });

  test('caps consolidated weather alert to top 3 days with remainder suffix', () {
    final msg = BanglaFormatter.formatConsolidatedWeatherAlert(
      const <WeatherChangeAlert>[
        WeatherChangeAlert(
          dateIso: '2026-12-22',
          trend: WeatherTrend.newAlert,
          previousProb: null,
          newProb: 40,
        ),
        WeatherChangeAlert(
          dateIso: '2026-12-23',
          trend: WeatherTrend.increased,
          previousProb: 35,
          newProb: 55,
        ),
        WeatherChangeAlert(
          dateIso: '2026-12-24',
          trend: WeatherTrend.decreased,
          previousProb: 60,
          newProb: 40,
        ),
        WeatherChangeAlert(
          dateIso: '2026-12-25',
          trend: WeatherTrend.cleared,
          previousProb: 45,
          newProb: 15,
        ),
      ],
      referenceDate: DateTime(2026, 12, 22),
    );
    expect(msg, contains('আজ বৃষ্টির সম্ভাবনা ৪০ শতাংশ'));
    expect(msg, contains('আগামীকাল বৃষ্টির সম্ভাবনা ৩৫ থেকে বেড়ে ৫৫ শতাংশ হয়েছে'));
    expect(msg, contains('এবং আরও ১টি দিনের আপডেট রয়েছে।'));
    expect(msg, isNot(contains('১৫ শতাংশে নেমেছে')));
  });

  test('escapes XML special characters for SSML', () {
    expect(
      BanglaFormatter.escapeXml('A & B <C> "D" \'E\''),
      'A &amp; B &lt;C&gt; &quot;D&quot; &apos;E&apos;',
    );
  });
}
