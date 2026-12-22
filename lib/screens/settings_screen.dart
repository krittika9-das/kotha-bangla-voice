import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/constants.dart';
import '../core/theme.dart';
import '../data/models/app_settings.dart';
import '../data/models/event_log_entry.dart';
import '../data/secure_store.dart';
import '../services/permission_service.dart';
import '../services/tts/voice_engine.dart';
import '../services/weather_service.dart';
import '../widgets/permission_checklist_card.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.credentials,
    required this.permissions,
    required this.eventLog,
    required this.cacheBytes,
    required this.onSaveCredentials,
    required this.onUpdatePref,
    required this.onRefreshPermissions,
    required this.onRequestNotifications,
    required this.onRequestLocationFg,
    required this.onOpenLocationBg,
    required this.onOpenExactAlarm,
    required this.onRequestBattery,
    required this.onOpenTtsSettings,
    required this.onClearCache,
    required this.onRunLiveWeatherTest,
    required this.onRunLiveVoiceTest,
    required this.onReconcileScheduler,
  });

  final AppSettings settings;
  final ElevenLabsCredentials credentials;
  final PermissionHealthSnapshot? permissions;
  final List<EventLogEntry> eventLog;
  final int cacheBytes;
  final Future<String> Function(String apiKey, String voiceId, String modelId)
      onSaveCredentials;
  final Future<void> Function(String key, String value) onUpdatePref;
  final VoidCallback onRefreshPermissions;
  final VoidCallback onRequestNotifications;
  final VoidCallback onRequestLocationFg;
  final VoidCallback onOpenLocationBg;
  final VoidCallback onOpenExactAlarm;
  final VoidCallback onRequestBattery;
  final VoidCallback onOpenTtsSettings;
  final Future<int> Function() onClearCache;
  final Future<WeatherFetchOutcome> Function() onRunLiveWeatherTest;
  final Future<VoicePlaybackResult> Function(VoiceTierMode mode) onRunLiveVoiceTest;
  final Future<void> Function() onReconcileScheduler;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _apiKeyCtrl;
  late final TextEditingController _voiceIdCtrl;
  late String _modelId;
  bool _obscureKey = true;
  bool _savingCreds = false;
  bool _runningWeather = false;
  bool _runningVoice = false;
  String? _credsMessage;
  String? _weatherDiag;
  String? _voiceDiag;

  @override
  void initState() {
    super.initState();
    _apiKeyCtrl = TextEditingController(text: widget.credentials.apiKey);
    _voiceIdCtrl = TextEditingController(text: widget.credentials.voiceId);
    _modelId = AppConstants.elevenLabsModels.contains(widget.credentials.modelId)
        ? widget.credentials.modelId
        : AppConstants.elevenLabsDefaultModel;
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.credentials.apiKey != widget.credentials.apiKey &&
        _apiKeyCtrl.text.isEmpty) {
      _apiKeyCtrl.text = widget.credentials.apiKey;
    }
    if (oldWidget.credentials.voiceId != widget.credentials.voiceId &&
        _voiceIdCtrl.text.isEmpty) {
      _voiceIdCtrl.text = widget.credentials.voiceId;
    }
  }

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    _voiceIdCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveCreds() async {
    setState(() {
      _savingCreds = true;
      _credsMessage = null;
    });
    try {
      final msg = await widget.onSaveCredentials(
        _apiKeyCtrl.text.trim(),
        _voiceIdCtrl.text.trim(),
        _modelId,
      );
      if (mounted) setState(() => _credsMessage = msg);
    } catch (e) {
      if (mounted) setState(() => _credsMessage = 'Save failed: $e');
    } finally {
      if (mounted) setState(() => _savingCreds = false);
    }
  }

  Future<void> _openElevenLabsDocs() async {
    final uri = Uri.parse(AppConstants.elevenLabsApiKeysUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _testWeather() async {
    setState(() {
      _runningWeather = true;
      _weatherDiag = null;
    });
    try {
      final res = await widget.onRunLiveWeatherTest();
      if (mounted) {
        setState(() {
          _weatherDiag =
              'HTTP ${res.httpStatus} • ${res.modelSource} • ${res.latencyMs}ms\n'
              'Grid: ${res.locationKey} (${res.usedCachedLocation ? "cached" : "live GPS"}) • ${res.timezone}\n'
              'Days: ${res.days.map((d) => "${d.date.substring(5)}:${d.rainProb}%").join(", ")}';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _weatherDiag = 'Weather test failed: $e');
    } finally {
      if (mounted) setState(() => _runningWeather = false);
    }
  }

  Future<void> _testVoice(VoiceTierMode mode) async {
    setState(() {
      _runningVoice = true;
      _voiceDiag = null;
    });
    try {
      final res = await widget.onRunLiveVoiceTest(mode);
      if (mounted) {
        setState(() {
          _voiceDiag =
              '${res.success ? "OK" : "ERROR"} • Tier: ${res.sourceTier}'
              '${res.cacheHit ? " (cache hit)" : ""} • ${res.latencyMs}ms\n'
              '${res.message}';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _voiceDiag = 'Voice test failed: $e');
    } finally {
      if (mounted) setState(() => _runningVoice = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.kothaColors;
    final s = widget.settings;
    final quotaRatio = s.elevenQuotaLimit > 0
        ? (s.elevenCharsMonth / s.elevenQuotaLimit).clamp(0.0, 1.0)
        : 0.0;
    final cacheMb = (widget.cacheBytes / (1024 * 1024)).toStringAsFixed(2);
    final nowUtc = DateTime.now().toUtc();

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 96),
        children: <Widget>[
          const Text(
            'Voice & Engine Settings',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 16),
          if (s.keystoreRecoveredNotice)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.warningBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Keystore recovery ran after a decryption error. Please re-enter your ElevenLabs API key and Voice ID.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.warningText,
                  ),
                ),
              ),
            ),
          // ElevenLabs card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: Text(
                          'ElevenLabs AI Voice',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Switch(
                        value: s.elevenLabsEnabled,
                        onChanged: (v) => widget.onUpdatePref(
                          AppConstants.prefElevenEnabled,
                          v.toString(),
                        ),
                      ),
                    ],
                  ),
                  if (s.isElevenCbActive(nowUtc))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: colors.warningBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Paused by circuit breaker (${s.elevenCbReason ?? "cooldown"})',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: colors.warningText,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _apiKeyCtrl,
                    obscureText: _obscureKey,
                    decoration: InputDecoration(
                      labelText: 'API Key (Keystore Encrypted)',
                      prefixIcon: const Icon(Icons.key_rounded, size: 18),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _obscureKey = !_obscureKey),
                        icon: Icon(
                          _obscureKey ? Icons.visibility_off : Icons.visibility,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _voiceIdCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Voice ID',
                            hintText: 'Paste ElevenLabs Voice ID',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _modelId,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Model'),
                          items: AppConstants.elevenLabsModels
                              .map(
                                (m) => DropdownMenuItem<String>(
                                  value: m,
                                  child: Text(
                                    m,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _modelId = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: Text(
                          'Monthly Quota (UTC)',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${s.elevenCharsMonth.toStringAsFixed(0)} / ${s.elevenQuotaLimit} credits',
                        style: KothaTheme.tabular(
                          const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: quotaRatio,
                      minHeight: 7,
                      backgroundColor: const Color(0xFFE2E8F0),
                      color: colors.brandTeal,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text(
                      'How to get API Key? (Setup Guide)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF006A61),
                      ),
                    ),
                    children: <Widget>[
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                          '1. Sign in to ElevenLabs and open API Keys.\n'
                          '2. Create a key with text_to_speech permission (add user_read for live quota sync).\n'
                          '3. Copy a multilingual Voice ID from your Voice Library.\n'
                          '4. Paste both above and tap Save & Validate.\n'
                          'Tip: eleven_flash_v2_5 uses ~0.5 credit/char.\n'
                          'Last verified: ${AppConstants.elevenLabsGuideVerifiedDate}',
                          style: TextStyle(fontSize: 12, height: 1.45),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _openElevenLabsDocs,
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: const Text('Open elevenlabs.io API Keys'),
                        ),
                      ),
                    ],
                  ),
                  if (_credsMessage != null) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      _credsMessage!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF005049),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _savingCreds ? null : _saveCreds,
                    icon: _savingCreds
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_rounded, size: 18),
                    label: Text(_savingCreds ? 'Validating...' : 'Save & Validate'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Edge TTS Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: Text(
                          'Microsoft Edge TTS (Tier 2)',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Switch(
                        value: s.edgeTtsEnabled,
                        onChanged: (v) => widget.onUpdatePref(
                          AppConstants.prefEdgeEnabled,
                          v.toString(),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: s.isEdgeCbActive(nowUtc)
                          ? colors.warningBg
                          : colors.successBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      s.isEdgeCbActive(nowUtc)
                          ? 'Circuit Breaker Active (6h cooldown)'
                          : 'Auto-Fallback Ready (Best-Effort)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: s.isEdgeCbActive(nowUtc)
                            ? colors.warningText
                            : colors.successText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: AppConstants.edgeVoices.contains(s.edgeVoiceId)
                        ? s.edgeVoiceId
                        : AppConstants.edgeDefaultVoice,
                    decoration: const InputDecoration(labelText: 'Bangla Neural Voice'),
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem<String>(
                        value: 'bn-IN-TanishaaNeural',
                        child: Text('Tanishaa (bn-IN Female)'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'bn-IN-BashkarNeural',
                        child: Text('Bashkar (bn-IN Male)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        widget.onUpdatePref(AppConstants.prefEdgeVoiceId, v);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Privacy & Automation Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Privacy & Automation',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Offline-Only Voice (Strict Privacy)',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Never send task or weather text to cloud TTS; bypasses cloud MP3 cache.',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: s.offlineOnlyVoice,
                    onChanged: (v) => widget.onUpdatePref(
                      AppConstants.prefOfflineOnly,
                      v.toString(),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      '3× Daily Weather Check (6 AM, 2 PM, 10 PM)',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    value: s.weatherAutoEnabled,
                    onChanged: (v) async {
                      await widget.onUpdatePref(
                        AppConstants.prefWeatherAuto,
                        v.toString(),
                      );
                      await widget.onReconcileScheduler();
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      '10:00 PM Voice Alerts',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'When OFF, 10 PM still updates Watchlist silently until 6 AM.',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: s.nightAlertEnabled,
                    onChanged: (v) => widget.onUpdatePref(
                      AppConstants.prefNightAlert,
                      v.toString(),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Default Repeat Voice 2 Times (2s delay)',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    value: s.defaultRepeatTwice,
                    onChanged: (v) => widget.onUpdatePref(
                      AppConstants.prefDefaultRepeat2x,
                      v.toString(),
                    ),
                  ),
                  const Divider(),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Cached MP3 Audio: $cacheMb MB / 25 MB',
                          style: KothaTheme.tabular(
                            const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final deleted = await widget.onClearCache();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Cleared $deleted cached file(s).')),
                            );
                          }
                        },
                        child: const Text('Clear Voice Cache'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          PermissionChecklistCard(
            snapshot: widget.permissions,
            onRefresh: widget.onRefreshPermissions,
            onRequestNotifications: widget.onRequestNotifications,
            onRequestLocationFg: widget.onRequestLocationFg,
            onOpenLocationBg: widget.onOpenLocationBg,
            onOpenExactAlarm: widget.onOpenExactAlarm,
            onRequestBattery: widget.onRequestBattery,
            onOpenTtsSettings: widget.onOpenTtsSettings,
          ),
          const SizedBox(height: 14),
          // Real Diagnostics & Live Test (no fake simulation!)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Diagnostics & Live Test',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Runs real Open-Meteo API calls and real TTS voice synthesis.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _runningWeather ? null : _testWeather,
                    icon: _runningWeather
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_sync_rounded, size: 18),
                    label: const Text('Fetch Live Weather (GPS → Open-Meteo)'),
                  ),
                  if (_weatherDiag != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _weatherDiag!,
                        style: KothaTheme.tabular(const TextStyle(fontSize: 11.5)),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      _diagBtn('Auto Voice', VoiceTierMode.auto),
                      _diagBtn('Tier 1 (EL)', VoiceTierMode.elevenLabsOnly),
                      _diagBtn('Tier 2 (Edge)', VoiceTierMode.edgeOnly),
                      _diagBtn('Tier 3 (Offline)', VoiceTierMode.offlineOnly),
                    ],
                  ),
                  if (_voiceDiag != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _voiceDiag!,
                        style: KothaTheme.tabular(const TextStyle(fontSize: 11.5)),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Event Log
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Recent Activity Log (Last 20)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  if (widget.eventLog.isEmpty)
                    const Text(
                      'No events recorded yet.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    )
                  else
                    ...widget.eventLog.map(
                      (e) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '${_fmtTime(e.timestamp)} • ${e.source} • ${e.sourceTier}'
                              '${e.cacheHit ? " (cache)" : ""} • ${e.status}'
                              '${e.latencyMs != null ? " • ${e.latencyMs}ms" : ""}',
                              style: KothaTheme.tabular(
                                const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF1E1B4B),
                                ),
                              ),
                            ),
                            if (e.message != null)
                              Text(
                                e.message!,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF475569),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _diagBtn(String label, VoiceTierMode mode) {
    return OutlinedButton.icon(
      onPressed: _runningVoice ? null : () => _testVoice(mode),
      icon: const Icon(Icons.volume_up_rounded, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  String _fmtTime(String isoUtc) {
    final dt = DateTime.tryParse(isoUtc)?.toLocal();
    if (dt == null) return isoUtc;
    return DateFormat('dd MMM HH:mm:ss').format(dt);
  }
}
