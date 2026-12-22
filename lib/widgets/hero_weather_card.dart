import 'package:flutter/material.dart';
import '../core/bangla_formatter.dart';
import '../core/constants.dart';
import '../core/theme.dart';
import '../data/models/watchlist_entry.dart';
import '../data/models/weather_check_entry.dart';

class HeroWeatherCard extends StatelessWidget {
  const HeroWeatherCard({
    super.key,
    required this.latestCheck,
    required this.watchlist,
    required this.isLoading,
    required this.onRefresh,
    required this.onOpenWatchlist,
  });

  final WeatherCheckEntry? latestCheck;
  final List<WatchlistEntry> watchlist;
  final bool isLoading;
  final VoidCallback onRefresh;
  final VoidCallback onOpenWatchlist;

  @override
  Widget build(BuildContext context) {
    final colors = context.kothaColors;
    final check = latestCheck;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            const Color(0xFF1E1B4B),
            const Color(0xFF16375E),
            colors.brandTeal,
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF1E1B4B).withValues(alpha: 0.16),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: check == null ? _buildColdStart() : _buildLive(context, check),
    );
  }

  Widget _buildColdStart() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _topPill(),
        const SizedBox(height: 16),
        const Row(
          children: <Widget>[
            Icon(Icons.cloud_outlined, color: Colors.white, size: 42),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'No Live Forecast Yet',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Fetch real Open-Meteo rain probabilities for your rounded GPS area.',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: isLoading ? null : onRefresh,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF1E1B4B),
          ),
          icon: isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.my_location_rounded, size: 18),
          label: Text(isLoading ? 'Fetching live data...' : 'Fetch Live Forecast'),
        ),
      ],
    );
  }

  Widget _buildLive(BuildContext context, WeatherCheckEntry check) {
    final colors = context.kothaColors;
    final days = check.days;
    // Highlight the highest rain probability day in the next 7 days.
    var peakIdx = 0;
    for (var i = 1; i < days.length; i++) {
      if (days[i].rainProb > days[peakIdx].rainProb) {
        peakIdx = i;
      }
    }
    final peak = days[peakIdx];
    final peakDayLabel = BanglaFormatter.shortEnglishDay(peak.date);
    final peakEntry = watchlist.where((e) => e.date == peak.date).firstOrNull;
    final exceedsThreshold = peak.rainProb >= AppConstants.rainThresholdPercent;

    return InkWell(
      onTap: onOpenWatchlist,
      borderRadius: BorderRadius.circular(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: _topPill()),
              IconButton(
                onPressed: isLoading ? null : onRefresh,
                icon: isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded, color: Colors.white),
                tooltip: 'Refresh weather',
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Icon(
                exceedsThreshold
                    ? Icons.thunderstorm_rounded
                    : Icons.wb_cloudy_outlined,
                color: Colors.white,
                size: 48,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '$peakDayLabel: ${peak.rainProb}% Rain',
                      style: KothaTheme.tabular(
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _deltaText(peakEntry, check.modelSource),
                      style: KothaTheme.tabular(
                        const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: exceedsThreshold
                            ? colors.warningBg
                            : Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        exceedsThreshold
                            ? '⚠ 30% Threshold Exceeded'
                            : 'Below 30% Watchlist Threshold',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: exceedsThreshold
                              ? colors.warningText
                              : Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List<Widget>.generate(days.length, (i) {
              final d = days[i];
              final isPeak = i == peakIdx && exceedsThreshold;
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: isPeak ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: <Widget>[
                      Text(
                        BanglaFormatter.shortEnglishDay(d.date),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isPeak
                              ? const Color(0xFF1E1B4B)
                              : Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Icon(
                        d.rainProb >= 30
                            ? Icons.water_drop_rounded
                            : d.rainProb >= 15
                                ? Icons.cloud_outlined
                                : Icons.wb_sunny_outlined,
                        size: 16,
                        color: isPeak
                            ? const Color(0xFF006A61)
                            : Colors.white,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${d.rainProb}%',
                        style: KothaTheme.tabular(
                          TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isPeak
                                ? const Color(0xFF1E1B4B)
                                : Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  String _deltaText(WatchlistEntry? entry, String model) {
    if (entry?.previousRainProb != null) {
      final prev = entry!.previousRainProb!;
      final cur = entry.lastRainProb;
      if (cur > prev) return 'Up from $prev% ↑  •  $model';
      if (cur < prev) return 'Down from $prev% ↓  •  $model';
      return 'Unchanged ($cur%)  •  $model';
    }
    return 'Model: $model';
  }

  Widget _topPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.schedule_rounded, color: Colors.white, size: 13),
          SizedBox(width: 5),
          Flexible(
            child: Text(
              '3x Daily Check: 6 AM | 2 PM | 10 PM',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
