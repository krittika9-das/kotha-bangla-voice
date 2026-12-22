class AppConstants {
  AppConstants._();

  static const String appNameBn = 'কথা';
  static const String appNameEn = 'Kotha';
  static const String packageId = 'com.krittika.kotha';

  // Alarm IDs (non-overlapping)
  static const int weatherAlarm06Id = 1001;
  static const int weatherAlarm14Id = 1002;
  static const int weatherAlarm22Id = 1003;
  static const int taskAlarmOffset = 10000;
  static const int maxTaskId = 989999;

  // Notification IDs & channels
  static const int fgsNotificationId = 9000;
  static const int weatherNotificationId = 9001;
  static const int ttsPackMissingNotificationId = 9002;
  static const int taskNotificationOffset = 20000;

  static const String channelReminders = 'kotha_voice_reminders';
  static const String channelRainAlerts = 'kotha_rain_alerts';
  static const String channelService = 'kotha_service';

  // Weather schedule hours
  static const List<int> weatherHours = <int>[6, 14, 22];
  static const int rainThresholdPercent = 30;
  static const int rainClearPercent = 20;
  static const int rainHysteresisDelta = 10;
  static const int maxSpokenChangedDays = 3;

  // Open-Meteo
  static const String openMeteoBase = 'https://api.open-meteo.com/v1/forecast';
  static const String openMeteoModelPrimary = 'ecmwf_ifs025';
  static const String openMeteoModelFallback = 'best_match';
  static const Duration weatherFetchTimeout = Duration(seconds: 8);
  static const Duration gpsTimeout = Duration(seconds: 10);

  // ElevenLabs
  static const String elevenLabsBase = 'https://api.elevenlabs.io/v1';
  static const String elevenLabsOutputFormat = 'mp3_44100_64';
  static const String elevenLabsDefaultModel = 'eleven_flash_v2_5';
  static const List<String> elevenLabsModels = <String>[
    'eleven_flash_v2_5',
    'eleven_multilingual_v2',
  ];
  static const String elevenLabsApiKeysUrl =
      'https://elevenlabs.io/app/settings/api-keys';
  static const String elevenLabsGuideVerifiedDate = '2026-12-22';

  // Microsoft Edge TTS (best-effort adapter)
  static const String edgeTtsHost =
      'wss://speech.platform.bing.com/consumer/speech/synthesize/readaloud/edge/v1';
  static const String edgeTrustedClientToken =
      '6A5AA1D4EAFF4E9FB37E23D68491D6F4';
  static const String edgeChromiumVersion = '143.0.3650.75';
  static const String edgeDefaultVoice = 'bn-IN-TanishaaNeural';
  static const List<String> edgeVoices = <String>[
    'bn-IN-TanishaaNeural',
    'bn-IN-BashkarNeural',
  ];
  static const int winEpochSeconds = 11644473600;

  // Timeouts & budgets
  static const Duration tier1Timeout = Duration(seconds: 6);
  static const Duration tier2MaxTimeout = Duration(seconds: 4);
  static const Duration totalNetworkTtsBudget = Duration(seconds: 10);
  static const Duration repeatDelay = Duration(seconds: 2);
  static const Duration speechLockLease = Duration(seconds: 60);
  static const Duration tier1QuotaCooldown = Duration(hours: 6);
  static const Duration tier1TransientCooldown = Duration(minutes: 15);
  static const Duration tier2StrikeCooldown = Duration(hours: 6);
  static const int tier2StrikeLimit = 3;

  // Storage & payload caps
  static const int maxAudioDownloadBytes = 2 * 1024 * 1024;
  static const int maxAudioCacheBytes = 25 * 1024 * 1024;
  static const int maxEventLogRows = 200;
  static const int maxWeatherCheckRows = 90;

  // WorkManager fallback
  static const String workManagerWeatherUniqueName = 'kotha_weather_fallback';
  static const String workManagerWeatherTaskName = 'weatherFallbackCheck';

  // Preference keys
  static const String prefPrivacySeen = 'privacy_disclosure_seen';
  static const String prefOfflineOnly = 'offline_only_voice';
  static const String prefElevenEnabled = 'elevenlabs_enabled';
  static const String prefEdgeEnabled = 'edge_tts_enabled';
  static const String prefWeatherAuto = 'weather_auto_enabled';
  static const String prefNightAlert = 'night_alert_enabled';
  static const String prefDefaultRepeat2x = 'default_repeat_twice';
  static const String prefEdgeVoiceId = 'edge_voice_id';
  static const String prefCachedLat = 'cached_lat';
  static const String prefCachedLon = 'cached_lon';
  static const String prefCachedPlaceLabel = 'cached_place_label';
  static const String prefElevenCharsMonth = 'elevenlabs_chars_month';
  static const String prefElevenCharsPeriod = 'elevenlabs_chars_period';
  static const String prefElevenQuotaLimit = 'elevenlabs_quota_limit';
  static const String prefElevenCbUntil = 'elevenlabs_cb_until';
  static const String prefElevenCbReason = 'elevenlabs_cb_reason';
  static const String prefEdgeCbUntil = 'edge_cb_until';
  static const String prefEdgeFailStreak = 'edge_fail_streak';
  static const String prefKeystoreRecovered = 'keystore_recovered_notice';
  static const String prefSchedulerMode = 'scheduler_mode';
}
