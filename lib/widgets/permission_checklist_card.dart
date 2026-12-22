import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../services/permission_service.dart';

class PermissionChecklistCard extends StatelessWidget {
  const PermissionChecklistCard({
    super.key,
    required this.snapshot,
    required this.onRefresh,
    required this.onRequestNotifications,
    required this.onRequestLocationFg,
    required this.onOpenLocationBg,
    required this.onOpenExactAlarm,
    required this.onRequestBattery,
    required this.onOpenTtsSettings,
  });

  final PermissionHealthSnapshot? snapshot;
  final VoidCallback onRefresh;
  final VoidCallback onRequestNotifications;
  final VoidCallback onRequestLocationFg;
  final VoidCallback onOpenLocationBg;
  final VoidCallback onOpenExactAlarm;
  final VoidCallback onRequestBattery;
  final VoidCallback onOpenTtsSettings;

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Expanded(
                  child: Text(
                    'Permission & Battery Health',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  tooltip: 'Recheck',
                ),
              ],
            ),
            if (s == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...<Widget>[
              _row(
                context,
                ok: s.notificationsGranted,
                title: 'Notifications (POST_NOTIFICATIONS)',
                subtitle: 'Needed for Replay / Mark Done / Dismiss controls',
                actionLabel: 'Allow',
                onTap: onRequestNotifications,
              ),
              _row(
                context,
                ok: s.exactAlarmGranted,
                title: 'Exact Alarms',
                subtitle: 'Required for exact 6 AM, 2 PM, 10 PM & task timing',
                actionLabel: 'Open',
                onTap: onOpenExactAlarm,
              ),
              _row(
                context,
                ok: s.locationForegroundGranted,
                title: 'Location (Step 1: While Using)',
                subtitle: 'Rounded 0.1° coords sent only to Open-Meteo',
                actionLabel: 'Allow',
                onTap: onRequestLocationFg,
              ),
              _row(
                context,
                ok: s.locationBackgroundGranted,
                title: 'Location (Step 2: All the Time)',
                subtitle: 'Android 11+ requires opening App Settings manually',
                actionLabel: 'Settings',
                onTap: onOpenLocationBg,
              ),
              _row(
                context,
                ok: s.batteryIgnored,
                title: 'Unrestricted Battery',
                subtitle: 'Prevents Xiaomi/Realme/Samsung from killing alarms',
                actionLabel: 'Allow',
                onTap: onRequestBattery,
              ),
              _row(
                context,
                ok: s.bnTtsInstalled,
                title: 'Offline Bengali (bn-IN) TTS Pack',
                subtitle: s.bnTtsInstalled
                    ? 'Installed and ready for offline fallback'
                    : 'Download Bengali (India) in Android TTS Settings',
                actionLabel: 'TTS Settings',
                onTap: onOpenTtsSettings,
              ),
              _row(
                context,
                ok: !s.alarmAudioStatus.isSilent,
                title: 'Alarm Stream & DND',
                subtitle:
                    'Volume: ${s.alarmAudioStatus.alarmVolume}/${s.alarmAudioStatus.maxAlarmVolume}'
                    '${s.alarmAudioStatus.isDndActive ? " • DND Active" : ""}',
                actionLabel: 'Check',
                onTap: onRefresh,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required bool ok,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onTap,
  }) {
    final colors = context.kothaColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Icon(
            ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
            size: 20,
            color: ok ? colors.successText : colors.warningText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF475569),
                  ),
                ),
              ],
            ),
          ),
          if (!ok)
            TextButton(
              onPressed: onTap,
              child: Text(actionLabel),
            ),
        ],
      ),
    );
  }
}
