import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_bangla_voice/core/constants.dart';
import 'package:kotha_bangla_voice/core/errors.dart';
import 'package:kotha_bangla_voice/data/database.dart';
import 'package:kotha_bangla_voice/data/repositories/prefs_repository.dart';
import 'package:kotha_bangla_voice/data/secure_store.dart';
import 'package:kotha_bangla_voice/services/tts/audio_cache.dart';
import 'package:kotha_bangla_voice/services/tts/edge_tts_client.dart';
import 'package:kotha_bangla_voice/services/tts/elevenlabs_client.dart';
import 'package:kotha_bangla_voice/services/tts/offline_tts_client.dart';
import 'package:kotha_bangla_voice/services/tts/voice_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemSecureDriver implements SecureKeyValueDriver {
  final Map<String, String> data = <String, String>{};
  @override
  Future<void> deleteAll() async => data.clear();
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

class _FakePlayer implements AudioPlayerAdapter {
  int plays = 0;
  @override
  Future<void> playFile(String path) async => plays++;
  @override
  Future<void> stop() async {}
}

class _FakeElevenLabs extends ElevenLabsClient {
  _FakeElevenLabs(this.fn);
  final Future<Uint8List> Function() fn;
  int calls = 0;

  @override
  Future<Uint8List> synthesize({
    required String apiKey,
    required String voiceId,
    required String modelId,
    required String text,
    Duration timeout = AppConstants.tier1Timeout,
  }) async {
    calls++;
    return fn();
  }
}

class _FakeEdge extends EdgeTtsClient {
  _FakeEdge(this.fn);
  final Future<Uint8List> Function() fn;
  int calls = 0;

  @override
  Future<Uint8List> synthesize({
    required String voiceId,
    required String text,
    required Duration timeout,
  }) async {
    calls++;
    return fn();
  }
}

class _FakeOffline extends OfflineTtsClient {
  int speaks = 0;
  @override
  Future<bool> isBanglaAvailable() async => true;
  @override
  Future<void> speak(String text, {Duration timeout = const Duration(seconds: 25)}) async {
    speaks++;
  }
}

void main() {
  late Directory cacheDir;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
  });

  setUp(() async {
    AppDatabase.configureForTesting(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await AppDatabase.instance;
    cacheDir = await Directory.systemTemp.createTemp('kotha_ve_test_');
  });

  tearDown(() async {
    await AppDatabase.resetForTesting();
    if (await cacheDir.exists()) {
      await cacheDir.delete(recursive: true);
    }
  });

  test('bypasses cloud TTS completely before privacy consent', () async {
    final el = _FakeElevenLabs(() async => Uint8List.fromList(<int>[1, 2, 3]));
    final edge = _FakeEdge(() async => Uint8List.fromList(<int>[1, 2, 3]));
    final offline = _FakeOffline();
    final engine = VoiceEngine(
      secureStore: SecureStore(driver: _MemSecureDriver()),
      audioCache: AudioCache(baseDir: cacheDir),
      elevenLabsClient: el,
      edgeTtsClient: edge,
      offlineTtsClient: offline,
      audioPlayer: _FakePlayer(),
      manageForegroundService: false,
    );
    final res = await engine.speak(text: 'নমস্কার', source: 'task');
    expect(res.sourceTier, 'offline_tts');
    expect(el.calls, 0);
    expect(edge.calls, 0);
    expect(offline.speaks, 1);
  });

  test('replays cached MP3 on 2x repeat without second ElevenLabs API call', () async {
    await PrefsRepository().setRaw(AppConstants.prefPrivacySeen, 'true');
    final driver = _MemSecureDriver();
    final store = SecureStore(driver: driver);
    await store.saveCredentials(
      apiKey: 'test-key',
      voiceId: 'voice-id',
      modelId: 'eleven_flash_v2_5',
    );
    final el = _FakeElevenLabs(() async => Uint8List.fromList(<int>[1, 2, 3, 4]));
    final player = _FakePlayer();
    final engine = VoiceEngine(
      secureStore: store,
      audioCache: AudioCache(baseDir: cacheDir),
      elevenLabsClient: el,
      edgeTtsClient: _FakeEdge(() async => Uint8List(0)),
      offlineTtsClient: _FakeOffline(),
      audioPlayer: player,
      manageForegroundService: false,
    );
    final res = await engine.speak(
      text: 'নমস্কার',
      source: 'task',
      repeatTwice: true,
    );
    expect(res.sourceTier, 'elevenlabs');
    expect(el.calls, 1);
    expect(player.plays, 2);

    // Second invocation hits cache directly with zero network call.
    final res2 = await engine.speak(text: 'নমস্কার', source: 'task');
    expect(res2.cacheHit, isTrue);
    expect(res2.charsUsed, 0);
    expect(el.calls, 1);
  });

  test('falls back Tier 1 (429) -> Tier 2 (403) -> Tier 3 offline', () async {
    await PrefsRepository().setRaw(AppConstants.prefPrivacySeen, 'true');
    final store = SecureStore(driver: _MemSecureDriver());
    await store.saveCredentials(
      apiKey: 'test-key',
      voiceId: 'voice-id',
      modelId: 'eleven_flash_v2_5',
    );
    final el = _FakeElevenLabs(
      () async => throw const TtsFailure(
        code: 'elevenlabs_429',
        statusCode: 429,
        messageEn: 'quota',
        messageBn: 'quota',
        tripCooldown: true,
      ),
    );
    final edge = _FakeEdge(
      () async => throw const TtsFailure(
        code: 'edge_403',
        statusCode: 403,
        messageEn: 'blocked',
        messageBn: 'blocked',
        tripCooldown: true,
      ),
    );
    final offline = _FakeOffline();
    final engine = VoiceEngine(
      secureStore: store,
      audioCache: AudioCache(baseDir: cacheDir),
      elevenLabsClient: el,
      edgeTtsClient: edge,
      offlineTtsClient: offline,
      audioPlayer: _FakePlayer(),
      manageForegroundService: false,
    );
    final res = await engine.speak(text: 'বৃষ্টি আসবে', source: 'weather');
    expect(res.success, isTrue);
    expect(res.sourceTier, 'offline_tts');
    expect(res.status, 'fallback');
    expect(offline.speaks, 1);
  });
}
