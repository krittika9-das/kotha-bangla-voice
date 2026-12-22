import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_bangla_voice/services/tts/audio_cache.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('kotha_cache_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('isolates cache keys by tier, voice, model, and normalized text', () {
    final k1 = AudioCache.computeKey(
      tier: 'elevenlabs',
      voiceId: 'v1',
      modelId: 'eleven_flash_v2_5',
      text: '  নমস্কার   কথা ',
    );
    final k2 = AudioCache.computeKey(
      tier: 'elevenlabs',
      voiceId: 'v1',
      modelId: 'eleven_flash_v2_5',
      text: 'নমস্কার কথা',
    );
    final k3 = AudioCache.computeKey(
      tier: 'elevenlabs',
      voiceId: 'v2',
      modelId: 'eleven_flash_v2_5',
      text: 'নমস্কার কথা',
    );
    expect(k1, equals(k2));
    expect(k1, isNot(equals(k3)));
  });

  test('evicts oldest MP3 entries when exceeding maxBytes cap', () async {
    final cache = AudioCache(baseDir: tempDir, maxBytes: 150);
    await cache.putCachedBytes(
      tier: 'elevenlabs',
      voiceId: 'v',
      modelId: 'm',
      text: 'one',
      bytes: Uint8List(80),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await cache.putCachedBytes(
      tier: 'elevenlabs',
      voiceId: 'v',
      modelId: 'm',
      text: 'two',
      bytes: Uint8List(90),
    );

    final total = await cache.totalCacheBytes();
    expect(total, lessThanOrEqualTo(150));
    expect(
      await cache.getCachedFile(
        tier: 'elevenlabs',
        voiceId: 'v',
        modelId: 'm',
        text: 'two',
      ),
      isNotNull,
    );
  });
}
