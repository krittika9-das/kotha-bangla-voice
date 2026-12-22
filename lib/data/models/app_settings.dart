import '../../core/constants.dart';

class AppSettings {
  const AppSettings({
    required this.privacyDisclosureSeen,
    required this.offlineOnlyVoice,
    required this.elevenLabsEnabled,
    required this.edgeTtsEnabled,
    required this.weatherAutoEnabled,
    required this.nightAlertEnabled,
    required this.defaultRepeatTwice,
    required this.edgeVoiceId,
    required this.elevenCharsMonth,
    required this.elevenCharsPeriod,
    required this.elevenQuotaLimit,
    required this.elevenCbUntil,
    required this.elevenCbReason,
    required this.edgeCbUntil,
    required this.edgeFailStreak,
    required this.keystoreRecoveredNotice,
    required this.cachedLat,
    required this.cachedLon,
    required this.cachedPlaceLabel,
    required this.schedulerMode,
  });

  final bool privacyDisclosureSeen;
  final bool offlineOnlyVoice;
  final bool elevenLabsEnabled;
  final bool edgeTtsEnabled;
  final bool weatherAutoEnabled;
  final bool nightAlertEnabled;
  final bool defaultRepeatTwice;
  final String edgeVoiceId;
  final double elevenCharsMonth;
  final String elevenCharsPeriod;
  final int elevenQuotaLimit;
  final String? elevenCbUntil;
  final String? elevenCbReason;
  final String? edgeCbUntil;
  final int edgeFailStreak;
  final bool keystoreRecoveredNotice;
  final double? cachedLat;
  final double? cachedLon;
  final String? cachedPlaceLabel;
  final String schedulerMode;

  bool get isExactScheduler => schedulerMode != 'workmanager_fallback';

  bool isElevenCbActive(DateTime nowUtc) {
    final until = elevenCbUntil;
    if (until == null || until.isEmpty) return false;
    if (until == 'disabled_until_edited') return true;
    final dt = DateTime.tryParse(until);
    return dt != null && nowUtc.isBefore(dt);
  }

  bool isEdgeCbActive(DateTime nowUtc) {
    final until = edgeCbUntil;
    if (until == null || until.isEmpty) return false;
    final dt = DateTime.tryParse(until);
    return dt != null && nowUtc.isBefore(dt);
  }

  factory AppSettings.defaults(String utcPeriod) {
    return AppSettings(
      privacyDisclosureSeen: false,
      offlineOnlyVoice: false,
      elevenLabsEnabled: true,
      edgeTtsEnabled: true,
      weatherAutoEnabled: true,
      nightAlertEnabled: true,
      defaultRepeatTwice: true,
      edgeVoiceId: AppConstants.edgeDefaultVoice,
      elevenCharsMonth: 0,
      elevenCharsPeriod: utcPeriod,
      elevenQuotaLimit: 10000,
      elevenCbUntil: null,
      elevenCbReason: null,
      edgeCbUntil: null,
      edgeFailStreak: 0,
      keystoreRecoveredNotice: false,
      cachedLat: null,
      cachedLon: null,
      cachedPlaceLabel: null,
      schedulerMode: 'exact',
    );
  }
}
