import 'dart:async';
import 'dart:ui';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/material.dart';
import 'package:kotha_system/kotha_system.dart';
import 'package:workmanager/workmanager.dart';
import 'core/theme.dart';
import 'data/database.dart';
import 'screens/shell_screen.dart';
import 'services/background_entrypoints.dart';
import 'services/notification_service.dart';
import 'services/scheduler_service.dart';
import 'services/tts/audio_cache.dart';

class StartupBootstrap {
  StartupBootstrap._();

  static final List<String> errors = <String>[];
  static Future<void>? _future;

  static Future<void> run() {
    return _future ??= _execute();
  }

  static Future<void> _guard(String label, Future<void> Function() step) async {
    try {
      await step().timeout(const Duration(seconds: 6));
    } catch (e) {
      errors.add('$label: $e');
    }
  }

  static Future<void> _execute() async {
    await _guard('Database', () async {
      await AppDatabase.instance;
    });
    await _guard('AlarmManager', () async {
      await AndroidAlarmManager.initialize();
    });
    await _guard('Workmanager', () async {
      await Workmanager().initialize(workmanagerCallbackDispatcher);
    });
    await _guard('Notifications', () async {
      await NotificationService.initialize();
    });
    await _guard('SystemFlag', () async {
      await KothaSystem.markAppInitialized();
    });
    unawaited(
      AudioCache().sweepStaleTempFiles().catchError((Object _) => 0),
    );
    unawaited(
      SchedulerService().reconcileAll().catchError((Object e) {
        errors.add('Reconcile: $e');
      }),
    );
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    StartupBootstrap.errors.add('FlutterError: ${details.exceptionAsString()}');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    StartupBootstrap.errors.add('PlatformError: $error');
    return true;
  };

  // Start app UI immediately so Android never hangs on the native splash logo.
  runApp(const KothaApp());
  unawaited(StartupBootstrap.run());
}

class KothaApp extends StatelessWidget {
  const KothaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'কথা • Kotha',
      debugShowCheckedModeBanner: false,
      theme: KothaTheme.light(),
      home: const ShellScreen(),
    );
  }
}
