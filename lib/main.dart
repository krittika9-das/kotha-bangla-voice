import 'dart:async';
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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppDatabase.instance;
  await AndroidAlarmManager.initialize();
  await Workmanager().initialize(workmanagerCallbackDispatcher);
  await NotificationService.initialize();
  unawaited(AudioCache().sweepStaleTempFiles());
  await KothaSystem.markAppInitialized();
  unawaited(SchedulerService().reconcileAll());

  runApp(const KothaApp());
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
