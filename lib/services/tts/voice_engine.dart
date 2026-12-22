import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart' hide AudioCache;
import 'package:kotha_system/kotha_system.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../data/models/app_settings.dart';
import '../../data/repositories/event_log_repository.dart';
import '../../data/repositories/prefs_repository.dart';
import '../../data/secure_store.dart';
import 'audio_cache.dart';
import 'edge_tts_client.dart';
import 'elevenlabs_client.dart';
import 'offline_tts_client.dart';

enum VoiceTierMode {
  auto,
  elevenLabsOnly,
  edgeOnly,
  offlineOnly,
}

class VoicePlaybackResult {
  const VoicePlaybackResult({
    required this.success,
    required this.sourceTier,
    required this.cacheHit,
    required this.latencyMs,
    required this.charsUsed,
    required this.status,
    required this.message,
    this.missingOfflinePack = false,
  });

  final bool success;
  final String sourceTier; // elevenlabs | edge_tts | offline_tts | none
  final bool cacheHit;
  final int latencyMs;
  final double charsUsed;
  final String status; // ok | fallback | error | skipped
  final String message;
  final bool missingOfflinePack;
}

abstract class AudioPlayerAdapter {
  Future<void> playFile(String path);
  Future<void> stop();
}

class RealAudioPlayerAdapter implements AudioPlayerAdapter {
  RealAudioPlayerAdapter() : _player = AudioPlayer();

  final AudioPlayer _player;
  bool _configured = false;

  Future<void> _ensureConfigured() async {
    if (_configured) return;
    await _player.setAudioContext(
      AudioContext(
        android: const AudioContextAndroid(
          usageType: AndroidUsageType.alarm,
          contentType: AndroidContentType.speech,
          audioFocus: AndroidAudioFocus.gainTransient,
          stayAwake: true,
        ),
      ),
    );
    await _player.setReleaseMode(ReleaseMode.stop);
    _configured = true;
  }

  @override
  Future<void> playFile(String path) async {
    await _ensureConfigured();
    final completer = Completer<void>();
    final sub = _player.onPlayerComplete.listen((_) {
      if (!completer.isCompleted) completer.complete();
    });
    try {
      await _player.play(DeviceFileSource(path));
      await completer.future.timeout(const Duration(seconds: 35));
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {}
  }
}

class VoiceEngine {
  VoiceEngine({
    PrefsRepository? prefsRepo,
    EventLogRepository? eventLogRepo,
    SecureStore? secureStore,
    AudioCache? audioCache,
    ElevenLabsClient? elevenLabsClient,
    EdgeTtsClient? edgeTtsClient,
    OfflineTtsClient? offlineTtsClient,
    AudioPlayerAdapter? audioPlayer,
    DateTime Function()? clockUtc,
    bool manageForegroundService = true,
  })  : _prefsRepo = prefsRepo ?? PrefsRepository(),
        _eventLogRepo = eventLogRepo ?? EventLogRepository(),
        _secureStore = secureStore ?? SecureStore(),
        _audioCache = audioCache ?? AudioCache(),
        _elevenLabs = elevenLabsClient ?? ElevenLabsClient(),
        _edgeTts = edgeTtsClient ?? EdgeTtsClient(),
        _offlineTts = offlineTtsClient ?? OfflineTtsClient(),
        _player = audioPlayer ?? RealAudioPlayerAdapter(),
        _clockUtc = clockUtc ?? (() => DateTime.now().toUtc()),
        _manageFgs = manageForegroundService;

  final PrefsRepository _prefsRepo;
  final EventLogRepository _eventLogRepo;
  final SecureStore _secureStore;
  final AudioCache _audioCache;
  final ElevenLabsClient _elevenLabs;
  final EdgeTtsClient _edgeTts;
  final OfflineTtsClient _offlineTts;
  final AudioPlayerAdapter _player;
  final DateTime Function() _clockUtc;
  final bool _manageFgs;

  bool _cancelled = false;
  StreamSubscription<void>? _stopSub;

  Future<void> stopCurrent() async {
    _cancelled = true;
    await _player.stop();
    await _offlineTts.stop();
    if (_manageFgs) {
      try {
        await KothaSystem.stopMediaService();
      } catch (_) {}
    }
  }

  Future<VoicePlaybackResult> speak({
    required String text,
    required String source,
    bool repeatTwice = false,
    VoiceTierMode mode = VoiceTierMode.auto,
    bool bypassConsentGateForDiagnostic = false,
    bool allowFgsStart = true,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return const VoicePlaybackResult(
        success: false,
        sourceTier: 'none',
        cacheHit: false,
        latencyMs: 0,
        charsUsed: 0,
        status: 'skipped',
        message: 'Empty speech text.',
      );
    }

    _cancelled = false;
    final sw = Stopwatch()..start();
    final lockOwner = const Uuid().v4();
    var lockHeld = false;

    // Poll cross-isolate SQLite speech lock up to 20s so simultaneous alarms serialize.
    for (var attempt = 0; attempt < 40; attempt++) {
      if (_cancelled) {
        return const VoicePlaybackResult(
          success: false,
          sourceTier: 'none',
          cacheHit: false,
          latencyMs: 0,
          charsUsed: 0,
          status: 'skipped',
          message: 'Cancelled before playback.',
        );
      }
      lockHeld = await _prefsRepo.acquireSpeechLock(lockOwner, nowUtc: _clockUtc());
      if (lockHeld) break;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }

    if (!lockHeld) {
      final res = VoicePlaybackResult(
        success: false,
        sourceTier: 'none',
        cacheHit: false,
        latencyMs: sw.elapsedMilliseconds,
        charsUsed: 0,
        status: 'error',
        message: 'Speech queue busy; timed out waiting for lock.',
      );
      await _eventLogRepo.log(
        source: source,
        status: 'error',
        latencyMs: res.latencyMs,
        message: res.message,
      );
      return res;
    }

    var fgsStarted = false;
    try {
      if (_manageFgs && allowFgsStart) {
        try {
          _stopSub = KothaSystem.onStopPlayback.listen((_) {
            unawaited(stopCurrent());
          });
          fgsStarted = await KothaSystem.startMediaService(
            title: source == 'weather' ? 'বৃষ্টির আপডেট চলছে' : 'টাস্ক রিমাইন্ডার চলছে',
          );
        } catch (_) {
          fgsStarted = false;
        }
      }

      final settings = await _prefsRepo.loadSettings(nowUtc: _clockUtc());
      final creds = await _secureStore.readCredentials();

      final canUseCloud = (bypassConsentGateForDiagnostic ||
              settings.privacyDisclosureSeen) &&
          !settings.offlineOnlyVoice &&
          mode != VoiceTierMode.offlineOnly;

      final result = await _synthesizeAndPlay(
        text: trimmed,
        source: source,
        repeatTwice: repeatTwice,
        mode: mode,
        canUseCloud: canUseCloud,
        settings: settings,
        creds: creds,
        lockOwner: lockOwner,
        sw: sw,
      );

      await _eventLogRepo.log(
        source: source,
        sourceTier: result.sourceTier,
        cacheHit: result.cacheHit,
        charsUsed: result.charsUsed,
        latencyMs: result.latencyMs,
        status: result.status,
        message: result.message,
      );
      return result;
    } finally {
      await _stopSub?.cancel();
      _stopSub = null;
      if (fgsStarted) {
        try {
          await KothaSystem.stopMediaService();
        } catch (_) {}
      }
      await _prefsRepo.releaseSpeechLock(lockOwner);
    }
  }

  Future<VoicePlaybackResult> _synthesizeAndPlay({
    required String text,
    required String source,
    required bool repeatTwice,
    required VoiceTierMode mode,
    required bool canUseCloud,
    required AppSettings settings,
    required ElevenLabsCredentials creds,
    required String lockOwner,
    required Stopwatch sw,
  }) async {
    final errors = <String>[];
    final nowUtc = _clockUtc();
    var networkElapsed = Duration.zero;
    var usedFallback = false;

    // Helper to replay a local MP3 file 1x or 2x cleanly.
    Future<void> playMp3(String filePath) async {
      await _player.playFile(filePath);
      if (repeatTwice && !_cancelled) {
        await _prefsRepo.extendSpeechLock(lockOwner, nowUtc: _clockUtc());
        if (_manageFgs) {
          try {
            await KothaSystem.extendMediaService();
          } catch (_) {}
        }
        await Future<void>.delayed(AppConstants.repeatDelay);
        if (!_cancelled) {
          await _player.playFile(filePath);
        }
      }
    }

    // Tier 1: ElevenLabs (only when cloud allowed)
    final tryTier1 = canUseCloud &&
        (mode == VoiceTierMode.auto || mode == VoiceTierMode.elevenLabsOnly) &&
        settings.elevenLabsEnabled &&
        creds.isConfigured;

    if (tryTier1) {
      final cached = await _audioCache.getCachedFile(
        tier: 'elevenlabs',
        voiceId: creds.voiceId,
        modelId: creds.modelId,
        text: text,
      );
      if (cached != null) {
        try {
          await playMp3(cached.path);
          return VoicePlaybackResult(
            success: true,
            sourceTier: 'elevenlabs',
            cacheHit: true,
            latencyMs: sw.elapsedMilliseconds,
            charsUsed: 0,
            status: 'ok',
            message: 'Played cached ElevenLabs MP3 (${creds.modelId}).',
          );
        } catch (e) {
          errors.add('Tier 1 cache playback failed: $e');
          usedFallback = true;
        }
      } else if (mode == VoiceTierMode.elevenLabsOnly ||
          !settings.isElevenCbActive(nowUtc)) {
        final t1Sw = Stopwatch()..start();
        try {
          final bytes = await _elevenLabs.synthesize(
            apiKey: creds.apiKey,
            voiceId: creds.voiceId,
            modelId: creds.modelId,
            text: text,
            timeout: AppConstants.tier1Timeout,
          );
          t1Sw.stop();
          networkElapsed += t1Sw.elapsed;

          final file = await _audioCache.putCachedBytes(
            tier: 'elevenlabs',
            voiceId: creds.voiceId,
            modelId: creds.modelId,
            text: text,
            bytes: bytes,
          );
          final credits = text.runes.length *
              ElevenLabsClient.creditWeightForModel(creds.modelId);
          await _prefsRepo.addElevenLabsUsage(credits, nowUtc: _clockUtc());
          await _prefsRepo.clearElevenLabsCb();

          await playMp3(file.path);
          return VoicePlaybackResult(
            success: true,
            sourceTier: 'elevenlabs',
            cacheHit: false,
            latencyMs: sw.elapsedMilliseconds,
            charsUsed: credits,
            status: 'ok',
            message: 'ElevenLabs (${creds.modelId}) spoke (${credits.toStringAsFixed(1)} cr).',
          );
        } on TtsFailure catch (e) {
          t1Sw.stop();
          networkElapsed += t1Sw.elapsed;
          errors.add(e.messageEn);
          usedFallback = true;
          if (!e.isOffline) {
            if (e.disableUntilEdited) {
              await _prefsRepo.setElevenLabsCb(
                until: 'disabled_until_edited',
                reason: e.code,
              );
            } else if (e.tripCooldown) {
              final duration = e.statusCode == 429
                  ? AppConstants.tier1QuotaCooldown
                  : AppConstants.tier1TransientCooldown;
              await _prefsRepo.setElevenLabsCb(
                until: _clockUtc().add(duration).toIso8601String(),
                reason: e.code,
              );
            }
          }
          if (mode == VoiceTierMode.elevenLabsOnly) {
            return VoicePlaybackResult(
              success: false,
              sourceTier: 'elevenlabs',
              cacheHit: false,
              latencyMs: sw.elapsedMilliseconds,
              charsUsed: 0,
              status: 'error',
              message: e.messageEn,
            );
          }
        } catch (e) {
          t1Sw.stop();
          networkElapsed += t1Sw.elapsed;
          errors.add('ElevenLabs unexpected error: $e');
          usedFallback = true;
          if (mode == VoiceTierMode.elevenLabsOnly) {
            return VoicePlaybackResult(
              success: false,
              sourceTier: 'elevenlabs',
              cacheHit: false,
              latencyMs: sw.elapsedMilliseconds,
              charsUsed: 0,
              status: 'error',
              message: errors.last,
            );
          }
        }
      } else {
        errors.add('Tier 1 paused by circuit breaker (${settings.elevenCbReason ?? "cooldown"}).');
        usedFallback = true;
      }
    } else if (mode == VoiceTierMode.elevenLabsOnly) {
      return VoicePlaybackResult(
        success: false,
        sourceTier: 'none',
        cacheHit: false,
        latencyMs: sw.elapsedMilliseconds,
        charsUsed: 0,
        status: 'error',
        message: 'ElevenLabs disabled or missing API key/Voice ID.',
      );
    }

    // Tier 2: Microsoft Edge TTS (strict cumulative ≤10s network budget)
    final tryTier2 = canUseCloud &&
        (mode == VoiceTierMode.auto || mode == VoiceTierMode.edgeOnly) &&
        settings.edgeTtsEnabled;

    if (tryTier2) {
      final cached = await _audioCache.getCachedFile(
        tier: 'edge_tts',
        voiceId: settings.edgeVoiceId,
        modelId: 'edge_neural',
        text: text,
      );
      if (cached != null) {
        try {
          await playMp3(cached.path);
          return VoicePlaybackResult(
            success: true,
            sourceTier: 'edge_tts',
            cacheHit: true,
            latencyMs: sw.elapsedMilliseconds,
            charsUsed: 0,
            status: usedFallback ? 'fallback' : 'ok',
            message: 'Played cached Edge TTS MP3 (${settings.edgeVoiceId}).',
          );
        } catch (e) {
          errors.add('Tier 2 cache playback failed: $e');
          usedFallback = true;
        }
      } else if (mode == VoiceTierMode.edgeOnly ||
          !settings.isEdgeCbActive(nowUtc)) {
        final remainingMs =
            AppConstants.totalNetworkTtsBudget.inMilliseconds -
                networkElapsed.inMilliseconds;
        final clampedTimeout = mode == VoiceTierMode.edgeOnly
            ? AppConstants.tier2MaxTimeout
            : Duration(
                milliseconds: remainingMs <= 0
                    ? 0
                    : remainingMs.clamp(0, AppConstants.tier2MaxTimeout.inMilliseconds),
              );

        final t2Sw = Stopwatch()..start();
        File? fallbackTemp;
        try {
          final Uint8List bytes = await _edgeTts.synthesize(
            voiceId: settings.edgeVoiceId,
            text: text,
            timeout: clampedTimeout,
          );
          t2Sw.stop();
          await _prefsRepo.resetEdgeFailureStreak();

          File playable;
          try {
            playable = await _audioCache.putCachedBytes(
              tier: 'edge_tts',
              voiceId: settings.edgeVoiceId,
              modelId: 'edge_neural',
              text: text,
              bytes: bytes,
            );
          } catch (_) {
            fallbackTemp = await _audioCache.createUniqueTempFile('edge');
            await fallbackTemp.writeAsBytes(bytes, flush: true);
            playable = fallbackTemp;
          }

          await playMp3(playable.path);
          return VoicePlaybackResult(
            success: true,
            sourceTier: 'edge_tts',
            cacheHit: false,
            latencyMs: sw.elapsedMilliseconds,
            charsUsed: 0,
            status: usedFallback ? 'fallback' : 'ok',
            message: usedFallback
                ? 'Fallback Edge TTS (${settings.edgeVoiceId}) spoke.'
                : 'Edge TTS (${settings.edgeVoiceId}) spoke.',
          );
        } on TtsFailure catch (e) {
          t2Sw.stop();
          errors.add(e.messageEn);
          usedFallback = true;
          if (!e.isOffline && e.tripCooldown) {
            await _prefsRepo.recordEdgeFailure(nowUtc: _clockUtc());
          }
          if (mode == VoiceTierMode.edgeOnly) {
            return VoicePlaybackResult(
              success: false,
              sourceTier: 'edge_tts',
              cacheHit: false,
              latencyMs: sw.elapsedMilliseconds,
              charsUsed: 0,
              status: 'error',
              message: e.messageEn,
            );
          }
        } catch (e) {
          t2Sw.stop();
          errors.add('Edge TTS unexpected error: $e');
          usedFallback = true;
          if (mode == VoiceTierMode.edgeOnly) {
            return VoicePlaybackResult(
              success: false,
              sourceTier: 'edge_tts',
              cacheHit: false,
              latencyMs: sw.elapsedMilliseconds,
              charsUsed: 0,
              status: 'error',
              message: errors.last,
            );
          }
        } finally {
          if (fallbackTemp != null && await fallbackTemp.exists()) {
            try {
              await fallbackTemp.delete();
            } catch (_) {}
          }
        }
      } else {
        errors.add('Tier 2 paused by circuit breaker (6h cooldown).');
        usedFallback = true;
      }
    } else if (mode == VoiceTierMode.edgeOnly) {
      return VoicePlaybackResult(
        success: false,
        sourceTier: 'none',
        cacheHit: false,
        latencyMs: sw.elapsedMilliseconds,
        charsUsed: 0,
        status: 'error',
        message: 'Edge TTS disabled in Settings or Offline-Only Voice is active.',
      );
    }

    // Tier 3: On-device offline flutter_tts (bn-IN)
    try {
      await _offlineTts.speak(text);
      if (repeatTwice && !_cancelled) {
        await _prefsRepo.extendSpeechLock(lockOwner, nowUtc: _clockUtc());
        await Future<void>.delayed(AppConstants.repeatDelay);
        if (!_cancelled) {
          await _offlineTts.speak(text);
        }
      }
      final reasonSuffix = errors.isEmpty ? '' : ' (${errors.join(" | ")})';
      return VoicePlaybackResult(
        success: true,
        sourceTier: 'offline_tts',
        cacheHit: false,
        latencyMs: sw.elapsedMilliseconds,
        charsUsed: 0,
        status: usedFallback ? 'fallback' : 'ok',
        message: 'Offline TTS (bn-IN) spoke$reasonSuffix',
      );
    } on TtsFailure catch (e) {
      return VoicePlaybackResult(
        success: false,
        sourceTier: 'offline_tts',
        cacheHit: false,
        latencyMs: sw.elapsedMilliseconds,
        charsUsed: 0,
        status: 'error',
        message: e.messageEn,
        missingOfflinePack: e.code == 'offline_bn_pack_missing',
      );
    } catch (e) {
      return VoicePlaybackResult(
        success: false,
        sourceTier: 'offline_tts',
        cacheHit: false,
        latencyMs: sw.elapsedMilliseconds,
        charsUsed: 0,
        status: 'error',
        message: 'Offline TTS failed: $e',
      );
    }
  }
}
