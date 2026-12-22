import 'dart:async';
import 'package:flutter/material.dart';
import '../core/bangla_formatter.dart';
import '../core/constants.dart';
import '../core/theme.dart';
import '../data/models/app_settings.dart';
import '../data/models/event_log_entry.dart';
import '../data/models/task_item.dart';
import '../data/models/watchlist_entry.dart';
import '../data/models/weather_check_entry.dart';
import '../data/repositories/event_log_repository.dart';
import '../data/repositories/prefs_repository.dart';
import '../data/repositories/task_repository.dart';
import '../data/repositories/weather_repository.dart';
import '../data/secure_store.dart';
import '../services/notification_service.dart';
import '../services/permission_service.dart';
import '../services/scheduler_service.dart';
import '../services/tts/audio_cache.dart';
import '../services/tts/elevenlabs_client.dart';
import '../services/tts/voice_engine.dart';
import '../services/weather_service.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'task_editor_sheet.dart';
import 'watchlist_screen.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> with WidgetsBindingObserver {
  final _taskRepo = TaskRepository();
  final _weatherRepo = WeatherRepository();
  final _prefsRepo = PrefsRepository();
  final _eventLogRepo = EventLogRepository();
  final _secureStore = SecureStore();
  final _weatherService = WeatherService();
  final _audioCache = AudioCache();
  final _permissionService = PermissionService();
  final _scheduler = SchedulerService();
  late final VoiceEngine _voiceEngine = VoiceEngine(
    manageForegroundService: false,
  );

  int _tabIndex = 0;
  bool _loading = true;
  bool _weatherLoading = false;
  int? _playingTaskId;
  String? _loadError;

  AppSettings _settings = AppSettings.defaults(
    BanglaFormatter.utcPeriodKey(DateTime.now().toUtc()),
  );
  ElevenLabsCredentials _credentials = const ElevenLabsCredentials(
    apiKey: '',
    voiceId: '',
    modelId: AppConstants.elevenLabsDefaultModel,
  );
  List<TaskItem> _tasks = const <TaskItem>[];
  List<WatchlistEntry> _watchlist = const <WatchlistEntry>[];
  List<WeatherCheckEntry> _recentChecks = const <WeatherCheckEntry>[];
  List<EventLogEntry> _eventLog = const <EventLogEntry>[];
  PermissionHealthSnapshot? _permissions;
  int _cacheBytes = 0;
  bool _privacyDialogShown = false;
  StreamSubscription<String>? _routeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _routeSub = NotificationService.routeController.stream.listen(_handleRoute);
    unawaited(_loadAll());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_routeSub?.cancel());
    unawaited(_voiceEngine.stopCurrent());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshPermissions());
      unawaited(_loadAll());
    }
  }

  void _handleRoute(String route) {
    if (!mounted) return;
    setState(() {
      if (route == 'watchlist') {
        _tabIndex = 1;
      } else if (route.startsWith('settings')) {
        _tabIndex = 2;
      } else {
        _tabIndex = 0;
      }
    });
  }

  Future<void> _loadAll() async {
    try {
      final settings = await _prefsRepo.loadSettings().timeout(const Duration(seconds: 6));
      final creds = await _secureStore.readCredentials().timeout(const Duration(seconds: 8));
      final tasks = await _taskRepo.getAllTasks().timeout(const Duration(seconds: 6));
      final checks = await _weatherRepo.getRecentChecks(limit: 20).timeout(const Duration(seconds: 6));
      final latest = checks.isNotEmpty ? checks.first : null;
      final watchlist = latest != null
          ? await _weatherRepo.getWatchlistForLocation(
              latest.locationKey,
              todayLocalIso: WeatherService.localTodayIso(DateTime.now()),
            )
          : const <WatchlistEntry>[];
      final logs = await _eventLogRepo.getRecent(limit: 20);
      final cacheBytes = await _audioCache.totalCacheBytes();

      if (!mounted) return;
      setState(() {
        _settings = settings;
        _credentials = creds;
        _tasks = tasks;
        _recentChecks = checks;
        _watchlist = watchlist;
        _eventLog = logs;
        _cacheBytes = cacheBytes;
        _loadError = null;
        _loading = false;
      });

      if (!settings.privacyDisclosureSeen && !_privacyDialogShown && mounted) {
        _privacyDialogShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_showPrivacyDisclosureDialog());
        });
      }
      unawaited(_refreshPermissions());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Failed to load local data: $e';
        _loading = false;
      });
    }
  }

  Future<void> _refreshPermissions() async {
    try {
      final snap = await _permissionService.checkAll();
      if (mounted) setState(() => _permissions = snap);
    } catch (_) {}
  }

  Future<void> _showPrivacyDisclosureDialog() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Privacy & Outbound Data Notice'),
        content: const Text(
          'All tasks and rain history stay locally on your device.\n\n'
          '• Weather: Rounded coordinates (0.1°) are sent to Open-Meteo over HTTPS.\n'
          '• Cloud Voice: When Offline-Only Voice is OFF, spoken Bengali text is sent to ElevenLabs or Edge TTS for synthesis.\n\n'
          'You can enable Offline-Only Voice anytime in Settings.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () async {
              await _prefsRepo.setRaw(AppConstants.prefOfflineOnly, 'true');
              await _prefsRepo.setRaw(AppConstants.prefPrivacySeen, 'true');
              if (ctx.mounted) Navigator.of(ctx).pop();
              await _loadAll();
            },
            child: const Text('Use Offline Only'),
          ),
          FilledButton(
            onPressed: () async {
              await _prefsRepo.setRaw(AppConstants.prefPrivacySeen, 'true');
              if (ctx.mounted) Navigator.of(ctx).pop();
              await _loadAll();
            },
            child: const Text('Accept & Continue'),
          ),
        ],
      ),
    );
  }

  Future<WeatherFetchOutcome> _refreshWeather({String source = 'weather'}) async {
    setState(() => _weatherLoading = true);
    try {
      final slotKey = 'manual@${DateTime.now().millisecondsSinceEpoch}';
      final outcome = await _weatherService.runCheck(
        slotKey: slotKey,
        isScheduledNightSlot: false,
        isManual: true,
        source: source,
      );
      await _loadAll();
      if (mounted && source == 'weather') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Updated (${outcome.modelSource}, ${outcome.latencyMs}ms).',
            ),
          ),
        );
      }
      return outcome;
    } catch (e) {
      if (mounted && source == 'weather') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Weather update failed: $e')),
        );
      }
      rethrow;
    } finally {
      if (mounted) setState(() => _weatherLoading = false);
    }
  }

  Future<void> _openTaskEditor([TaskItem? existing]) async {
    final result = await showModalBottomSheet<TaskEditorResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TaskEditorSheet(
        existing: existing,
        defaultRepeatTwice: _settings.defaultRepeatTwice,
      ),
    );
    if (result == null) return;

    if (existing != null && result.delete) {
      await _scheduler.cancelTask(existing);
      await NotificationService.cancelTaskNotification(existing.id);
      await _taskRepo.deleteTask(existing.id);
    } else if (existing == null) {
      final created = await _taskRepo.createTask(
        title: result.title,
        hour: result.hour,
        minute: result.minute,
        repeatMode: result.repeatMode,
        scheduledDate: result.scheduledDate,
        repeatTwice: result.repeatTwice,
      );
      await _scheduler.scheduleTask(created);
    } else {
      final updated = await _taskRepo.updateTask(
        existing.copyWith(
          title: result.title,
          hour: result.hour,
          minute: result.minute,
          repeatMode: result.repeatMode,
          scheduledDate: result.scheduledDate,
          clearScheduledDate: result.repeatMode != TaskRepeatMode.once,
          repeatTwice: result.repeatTwice,
          isEnabled: result.isEnabled,
        ),
      );
      if (updated.isEnabled && updated.status == TaskStatus.pending) {
        await _scheduler.scheduleTask(updated);
      } else {
        await _scheduler.cancelTask(updated);
      }
    }
    await _loadAll();
  }

  Future<void> _toggleTaskDone(TaskItem task) async {
    if (task.status == TaskStatus.completed && !task.isRepeating) {
      final reopened = await _taskRepo.updateTask(
        task.copyWith(status: TaskStatus.pending, isEnabled: true),
      );
      await _scheduler.scheduleTask(reopened);
    } else {
      final updated = await _taskRepo.markTaskCompleted(task.id);
      await NotificationService.cancelTaskNotification(task.id);
      if (updated != null && updated.isRepeating) {
        await _scheduler.scheduleTask(updated);
      } else if (updated != null) {
        await _scheduler.cancelTask(updated);
      }
    }
    await _loadAll();
  }

  Future<void> _playTaskVoice(TaskItem task) async {
    setState(() => _playingTaskId = task.id);
    try {
      final res = await _voiceEngine.speak(
        text: BanglaFormatter.formatTaskSpeech(task.title),
        source: 'diagnostic',
        repeatTwice: false,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${res.sourceTier}${res.cacheHit ? " (cached)" : ""}: ${res.message}',
            ),
          ),
        );
      }
      await _loadAll();
    } finally {
      if (mounted) setState(() => _playingTaskId = null);
    }
  }

  Future<String> _saveElevenLabsCreds(
    String apiKey,
    String voiceId,
    String modelId,
  ) async {
    await _secureStore.saveCredentials(
      apiKey: apiKey,
      voiceId: voiceId,
      modelId: modelId,
    );
    var message = 'Credentials saved securely in Android Keystore.';
    if (apiKey.isNotEmpty) {
      final quota = await ElevenLabsClient().fetchSubscriptionQuota(apiKey: apiKey);
      if (quota != null) {
        await _prefsRepo.setRaw(
          AppConstants.prefElevenQuotaLimit,
          quota.characterLimit.toString(),
        );
        await _prefsRepo.setRaw(
          AppConstants.prefElevenCharsMonth,
          quota.characterCount.toString(),
        );
        message =
            'Saved & synced quota: ${quota.characterCount} / ${quota.characterLimit} credits.';
      }
    }
    await _loadAll();
    return message;
  }

  Future<void> _updatePref(String key, String value) async {
    await _prefsRepo.setRaw(key, value);
    await _loadAll();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kothaColors;
    final latestCheck = _recentChecks.isNotEmpty ? _recentChecks.first : null;

    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadError != null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(Icons.error_outline_rounded, size: 48, color: Color(0xFFBA1A1A)),
                  const SizedBox(height: 12),
                  const Text(
                    'কথা চালু করতে সমস্যা হয়েছে',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _loadError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      setState(() {
                        _loading = true;
                        _loadError = null;
                      });
                      unawaited(_loadAll());
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: <Widget>[
          HomeScreen(
            settings: _settings,
            tasks: _tasks,
            latestCheck: latestCheck,
            watchlist: _watchlist,
            isWeatherLoading: _weatherLoading,
            playingTaskId: _playingTaskId,
            onRefreshWeather: () => unawaited(_refreshWeather()),
            onOpenWatchlist: () => setState(() => _tabIndex = 1),
            onOpenSettings: () => setState(() => _tabIndex = 2),
            onAddTask: () => unawaited(_openTaskEditor()),
            onEditTask: (t) => unawaited(_openTaskEditor(t)),
            onToggleDone: (t) => unawaited(_toggleTaskDone(t)),
            onPlayTaskVoice: (t) => unawaited(_playTaskVoice(t)),
          ),
          WatchlistScreen(
            latestCheck: latestCheck,
            watchlist: _watchlist,
            recentChecks: _recentChecks,
            isLoading: _weatherLoading,
            onRefresh: () => unawaited(_refreshWeather()),
          ),
          SettingsScreen(
            settings: _settings,
            credentials: _credentials,
            permissions: _permissions,
            eventLog: _eventLog,
            cacheBytes: _cacheBytes,
            onSaveCredentials: _saveElevenLabsCreds,
            onUpdatePref: _updatePref,
            onRefreshPermissions: () => unawaited(_refreshPermissions()),
            onRequestNotifications: () async {
              await _permissionService.requestNotifications();
              await _refreshPermissions();
            },
            onRequestLocationFg: () async {
              await _permissionService.requestForegroundLocation();
              await _refreshPermissions();
            },
            onOpenLocationBg: () =>
                unawaited(_permissionService.openBackgroundLocationSettings()),
            onOpenExactAlarm: () =>
                unawaited(_permissionService.openExactAlarmSettings()),
            onRequestBattery: () async {
              await _permissionService.requestIgnoreBatteryOptimizations();
              await _refreshPermissions();
            },
            onOpenTtsSettings: () =>
                unawaited(_permissionService.openTtsSettings()),
            onClearCache: () async {
              final count = await _audioCache.clearAll();
              await _loadAll();
              return count;
            },
            onRunLiveWeatherTest: () => _refreshWeather(source: 'diagnostic'),
            onRunLiveVoiceTest: (mode) async {
              final res = await _voiceEngine.speak(
                text: 'নমস্কার, কথা ভয়েস ইঞ্জিন সঠিকভাবে কাজ করছে।',
                source: 'diagnostic',
                mode: mode,
                bypassConsentGateForDiagnostic: true,
              );
              await _loadAll();
              return res;
            },
            onReconcileScheduler: () => _scheduler.reconcileAll(),
          ),
        ],
      ),
      floatingActionButton: _tabIndex == 0
          ? FloatingActionButton(
              onPressed: () => unawaited(_openTaskEditor()),
              backgroundColor: colors.brandTeal,
              foregroundColor: Colors.white,
              shape: const CircleBorder(),
              tooltip: 'Add voice reminder',
              child: const Icon(Icons.add_rounded, size: 28),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.cloud_outlined),
            selectedIcon: Icon(Icons.cloud_rounded),
            label: 'Watchlist',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
