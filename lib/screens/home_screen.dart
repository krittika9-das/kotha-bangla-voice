import 'package:flutter/material.dart';
import '../core/bangla_formatter.dart';
import '../core/theme.dart';
import '../data/models/app_settings.dart';
import '../data/models/task_item.dart';
import '../data/models/watchlist_entry.dart';
import '../data/models/weather_check_entry.dart';
import '../widgets/empty_state_card.dart';
import '../widgets/hero_weather_card.dart';
import '../widgets/task_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.settings,
    required this.tasks,
    required this.latestCheck,
    required this.watchlist,
    required this.isWeatherLoading,
    required this.playingTaskId,
    required this.onRefreshWeather,
    required this.onOpenWatchlist,
    required this.onOpenSettings,
    required this.onAddTask,
    required this.onEditTask,
    required this.onToggleDone,
    required this.onPlayTaskVoice,
  });

  final AppSettings settings;
  final List<TaskItem> tasks;
  final WeatherCheckEntry? latestCheck;
  final List<WatchlistEntry> watchlist;
  final bool isWeatherLoading;
  final int? playingTaskId;
  final VoidCallback onRefreshWeather;
  final VoidCallback onOpenWatchlist;
  final VoidCallback onOpenSettings;
  final VoidCallback onAddTask;
  final ValueChanged<TaskItem> onEditTask;
  final ValueChanged<TaskItem> onToggleDone;
  final ValueChanged<TaskItem> onPlayTaskVoice;

  @override
  Widget build(BuildContext context) {
    final colors = context.kothaColors;
    final pending = tasks.where((t) => t.status == TaskStatus.pending).toList();
    final completed = tasks.where((t) => t.status == TaskStatus.completed).toList();
    final placeLabel = settings.cachedPlaceLabel ??
        (settings.cachedLat != null && settings.cachedLon != null
            ? BanglaFormatter.formatCoordLabel(settings.cachedLat!, settings.cachedLon!)
            : 'Location not set');

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async => onRefreshWeather(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 100),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'কথা • Kotha',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(
                              Icons.location_on_outlined,
                              size: 14,
                              color: Color(0xFF006A61),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                placeLabel,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF334155),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onOpenSettings,
                  icon: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: colors.indigoSoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.graphic_eq_rounded,
                      color: Color(0xFF1E1B4B),
                    ),
                  ),
                  tooltip: 'Voice Engine Settings',
                ),
              ],
            ),
            if (!settings.isExactScheduler) ...<Widget>[
              const SizedBox(height: 12),
              _statusBanner(
                bg: colors.warningBg,
                fg: colors.warningText,
                icon: Icons.schedule_send_rounded,
                text: 'Degraded Mode: Exact alarms unavailable. Using approximate WorkManager fallback.',
                onTap: onOpenSettings,
              ),
            ],
            if (settings.keystoreRecoveredNotice) ...<Widget>[
              const SizedBox(height: 10),
              _statusBanner(
                bg: colors.warningBg,
                fg: colors.warningText,
                icon: Icons.key_off_rounded,
                text: 'Encrypted credentials were reset after a Keystore error. Re-enter ElevenLabs key in Settings.',
                onTap: onOpenSettings,
              ),
            ],
            const SizedBox(height: 16),
            HeroWeatherCard(
              latestCheck: latestCheck,
              watchlist: watchlist,
              isLoading: isWeatherLoading,
              onRefresh: onRefreshWeather,
              onOpenWatchlist: onOpenWatchlist,
            ),
            const SizedBox(height: 22),
            Row(
              children: <Widget>[
                const Expanded(
                  child: Text(
                    'Reminders (Voice Only)',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: colors.indigoSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${pending.length} Pending',
                    style: KothaTheme.tabular(
                      const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1E1B4B),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (pending.isEmpty)
              EmptyStateCard(
                icon: Icons.record_voice_over_outlined,
                title: 'No Pending Voice Reminders',
                subtitle:
                    'Tap + to schedule a Bengali reminder spoken aloud with no alarm ringtone.',
                actionLabel: 'Add Reminder',
                onAction: onAddTask,
              )
            else
              ...pending.map(
                (t) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TaskCard(
                    task: t,
                    isPlaying: playingTaskId == t.id,
                    onTapEdit: () => onEditTask(t),
                    onToggleDone: () => onToggleDone(t),
                    onPlayVoice: () => onPlayTaskVoice(t),
                  ),
                ),
              ),
            if (completed.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              const Text(
                'Completed',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 10),
              ...completed.map(
                (t) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TaskCard(
                    task: t,
                    isPlaying: playingTaskId == t.id,
                    onTapEdit: () => onEditTask(t),
                    onToggleDone: () => onToggleDone(t),
                    onPlayVoice: () => onPlayTaskVoice(t),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusBanner({
    required Color bg,
    required Color fg,
    required IconData icon,
    required String text,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, color: fg, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: fg, size: 18),
          ],
        ),
      ),
    );
  }
}
