import 'dart:async';
import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../core/constants.dart';
import 'background_entrypoints.dart';

class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static Future<void>? _initFuture;

  static final StreamController<String> routeController =
      StreamController<String>.broadcast();

  static Future<void> initialize({bool isBackground = false}) {
    if (_initialized) return Future<void>.value();
    final inFlight = _initFuture;
    if (inFlight != null) return inFlight;
    final future = _initializeInternal(isBackground: isBackground);
    _initFuture = future;
    future.whenComplete(() {
      if (identical(_initFuture, future)) {
        _initFuture = null;
      }
    });
    return future;
  }

  static Future<void> _initializeInternal({bool isBackground = false}) async {
    const androidSettings = AndroidInitializationSettings('ic_stat_kotha');
    const settings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        if (!isBackground && response.actionId == null && response.payload != null) {
          _emitRouteFromPayload(response.payload!);
        } else {
          handleNotificationActionResponse(response);
        }
      },
      onDidReceiveBackgroundNotificationResponse:
          onDidReceiveBackgroundNotificationResponse,
    );

    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          AppConstants.channelReminders,
          'Voice Task Reminders',
          description: 'Voice-only task reminders (no alarm ringtone)',
          importance: Importance.high,
          playSound: false,
          enableVibration: true,
        ),
      );
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          AppConstants.channelRainAlerts,
          'Smart Rain Alerts',
          description: 'Bengali voice weather updates (no notification chime)',
          importance: Importance.high,
          playSound: false,
          enableVibration: true,
        ),
      );
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          AppConstants.channelService,
          'Kotha Voice Playback',
          description: 'Active while Kotha speaks a reminder or rain alert',
          importance: Importance.low,
          playSound: false,
          enableVibration: false,
        ),
      );
    }

    _initialized = true;
  }

  static void _emitRouteFromPayload(String payload) {
    try {
      final map = jsonDecode(payload) as Map<String, dynamic>;
      final route = map['route'] as String?;
      if (route != null && route.isNotEmpty) {
        routeController.add(route);
      }
    } catch (_) {
      routeController.add('home');
    }
  }

  static Future<void> showTaskReminder({
    required int taskId,
    required String title,
    required String speechText,
    required String tierLabel,
    required bool repeatTwice,
  }) async {
    await initialize();
    final payload = jsonEncode(<String, Object?>{
      'route': 'home',
      'kind': 'task',
      'taskId': taskId,
      'text': speechText,
      'repeatTwice': repeatTwice,
    });

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        AppConstants.channelReminders,
        'Voice Task Reminders',
        icon: 'ic_stat_kotha',
        importance: Importance.high,
        priority: Priority.high,
        playSound: false,
        enableVibration: true,
        ongoing: false,
        subText: tierLabel,
        styleInformation: BigTextStyleInformation(speechText),
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            'replay',
            'Replay',
            showsUserInterface: false,
            cancelNotification: false,
          ),
          AndroidNotificationAction(
            'mark_done',
            'Mark Done',
            showsUserInterface: false,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            'dismiss',
            'Dismiss',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      ),
    );

    await _plugin.show(
      AppConstants.taskNotificationOffset + taskId,
      title,
      speechText,
      details,
      payload: payload,
    );
  }

  static Future<void> showWeatherAlert({
    required String summaryBn,
    required String tierLabel,
  }) async {
    await initialize();
    final payload = jsonEncode(<String, Object?>{
      'route': 'watchlist',
      'kind': 'weather',
      'text': summaryBn,
    });

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        AppConstants.channelRainAlerts,
        'Smart Rain Alerts',
        icon: 'ic_stat_kotha',
        importance: Importance.high,
        priority: Priority.high,
        playSound: false,
        enableVibration: true,
        subText: tierLabel,
        styleInformation: BigTextStyleInformation(summaryBn),
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            'replay',
            'Replay',
            showsUserInterface: false,
            cancelNotification: false,
          ),
          AndroidNotificationAction(
            'dismiss',
            'Dismiss',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      ),
    );

    await _plugin.show(
      AppConstants.weatherNotificationId,
      'কথা • বৃষ্টির আপডেট',
      summaryBn,
      details,
      payload: payload,
    );
  }

  static Future<void> showMissingBengaliPackNotice() async {
    await initialize();
    final payload = jsonEncode(<String, Object?>{
      'route': 'settings/permissions',
      'kind': 'tts_missing',
    });

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        AppConstants.channelRainAlerts,
        'Smart Rain Alerts',
        icon: 'ic_stat_kotha',
        importance: Importance.high,
        priority: Priority.high,
        playSound: false,
      ),
    );

    await _plugin.show(
      AppConstants.ttsPackMissingNotificationId,
      'বাংলা অফলাইন ভয়েস প্যাক নেই',
      'Settings থেকে Android TTS সেটিংসে গিয়ে Bengali (India) ভয়েস ডাউনলোড করুন।',
      details,
      payload: payload,
    );
  }

  static Future<void> cancelTaskNotification(int taskId) async {
    await initialize();
    await _plugin.cancel(AppConstants.taskNotificationOffset + taskId);
  }

  static Future<void> cancel(int notificationId) async {
    await initialize();
    await _plugin.cancel(notificationId);
  }
}
