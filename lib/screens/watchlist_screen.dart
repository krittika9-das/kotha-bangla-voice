import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/bangla_formatter.dart';
import '../core/constants.dart';
import '../core/theme.dart';
import '../data/models/watchlist_entry.dart';
import '../data/models/weather_check_entry.dart';
import '../widgets/empty_state_card.dart';

class WatchlistScreen extends StatelessWidget {
  const WatchlistScreen({
    super.key,
    required this.latestCheck,
    required this.watchlist,
    required this.recentChecks,
    required this.isLoading,
    required this.onRefresh,
  });

  final WeatherCheckEntry? latestCheck;
  final List<WatchlistEntry> watchlist;
  final List<WeatherCheckEntry> recentChecks;
  final bool isLoading;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = context.kothaColors;
    final activeRainDays = watchlist
        .where((e) => e.lastRainProb >= AppConstants.rainThresholdPercent)
        .toList();

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async => onRefresh(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 96),
          children: <Widget>[
            Row(
              children: <Widget>[
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Rain Watchlist',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Live 7-day forecast & 3x daily change history',
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: isLoading ? null : onRefresh,
                  icon: isLoading
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Refresh'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (latestCheck == null)
              EmptyStateCard(
                icon: Icons.cloud_off_rounded,
                title: 'No Weather Checks Yet',
                subtitle:
                    'Tap Refresh to query live Open-Meteo probabilities for your rounded GPS location.',
                actionLabel: 'Fetch Live Forecast',
                onAction: onRefresh,
              )
            else ...<Widget>[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '7-Day Forecast (${latestCheck!.modelSource})',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Grid: ${latestCheck!.locationKey} • Checked ${_fmtTime(latestCheck!.checkedAt)}',
                        style: KothaTheme.tabular(
                          const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...latestCheck!.days.map((d) {
                        final entry = watchlist
                            .where((e) => e.date == d.date)
                            .firstOrNull;
                        final high = d.rainProb >= AppConstants.rainThresholdPercent;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: <Widget>[
                              SizedBox(
                                width: 88,
                                child: Text(
                                  BanglaFormatter.banglaDayName(
                                    d.date,
                                    referenceDate: DateTime.now(),
                                  ),
                                  style: KothaTheme.bengali(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: d.rainProb / 100.0,
                                    minHeight: 8,
                                    backgroundColor: const Color(0xFFE2E8F0),
                                    color: high
                                        ? colors.brandTeal
                                        : const Color(0xFF94A3B8),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 42,
                                child: Text(
                                  '${d.rainProb}%',
                                  textAlign: TextAlign.end,
                                  style: KothaTheme.tabular(
                                    TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: high
                                          ? const Color(0xFF006A61)
                                          : const Color(0xFF475569),
                                    ),
                                  ),
                                ),
                              ),
                              if (entry != null) ...<Widget>[
                                const SizedBox(width: 8),
                                _trendChip(context, entry.trend),
                              ],
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Active Watchlist (≥ 30% Rain)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              if (activeRainDays.isEmpty)
                const EmptyStateCard(
                  icon: Icons.wb_sunny_outlined,
                  title: 'No High-Rain Days Right Now',
                  subtitle:
                      'All upcoming 7 days are below the 30% threshold. Kotha will alert you automatically when a day crosses 30%.',
                )
              else
                ...activeRainDays.map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    '${BanglaFormatter.banglaDayName(e.date, referenceDate: DateTime.now())} (${e.date})',
                                    style: KothaTheme.bengali(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    e.previousRainProb != null
                                        ? 'Previous: ${e.previousRainProb}% → Current: ${e.lastRainProb}%'
                                        : 'First tracked: ${e.lastRainProb}%',
                                    style: KothaTheme.tabular(
                                      const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF475569),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _trendChip(context, e.trend),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              const Text(
                'Recent Check History',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              ...recentChecks.take(12).map(
                (c) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  c.slotKey.startsWith('manual@')
                                      ? 'Manual Refresh'
                                      : 'Scheduled ${c.slotKey}',
                                  style: KothaTheme.tabular(
                                    const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                _fmtTime(c.checkedAt),
                                style: KothaTheme.tabular(
                                  const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (c.alertSummaryBn != null &&
                              c.alertSummaryBn!.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 6),
                            Text(
                              c.alertSummaryBn!,
                              style: KothaTheme.bengali(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xFF005049),
                              ),
                            ),
                          ] else
                            const Padding(
                              padding: EdgeInsets.only(top: 4),
                              child: Text(
                                'No alert triggered (no meaningful change).',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _trendChip(BuildContext context, WeatherTrend trend) {
    final colors = context.kothaColors;
    final (bg, fg, label) = switch (trend) {
      WeatherTrend.newAlert => (colors.warningBg, colors.warningText, 'New'),
      WeatherTrend.increased => (colors.warningBg, colors.warningText, 'Up ↑'),
      WeatherTrend.decreased => (colors.tealSoft, const Color(0xFF005049), 'Down ↓'),
      WeatherTrend.cleared => (colors.successBg, colors.successText, 'Cleared'),
      WeatherTrend.unchanged => (const Color(0xFFF1F5F9), const Color(0xFF475569), 'Same'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }

  String _fmtTime(String isoUtc) {
    final dt = DateTime.tryParse(isoUtc)?.toLocal();
    if (dt == null) return isoUtc;
    return DateFormat('dd MMM, hh:mm a').format(dt);
  }
}
