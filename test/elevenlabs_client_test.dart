import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kotha_bangla_voice/core/errors.dart';
import 'package:kotha_bangla_voice/services/tts/elevenlabs_client.dart';

void main() {
  test('classifies 401 and 404 as disableUntilEdited', () async {
    for (final code in <int>[401, 404]) {
      final client = ElevenLabsClient(
        httpClient: MockClient((_) async => http.Response('err', code)),
      );
      await expectLater(
        () => client.synthesize(
          apiKey: 'k',
          voiceId: 'v',
          modelId: 'eleven_flash_v2_5',
          text: 'test',
        ),
        throwsA(isA<TtsFailure>().having((e) => e.disableUntilEdited, 'disable', isTrue)),
      );
    }
  });

  test('classifies 429 as tripCooldown without disabling permanently', () async {
    final client = ElevenLabsClient(
      httpClient: MockClient((_) async => http.Response('quota', 429)),
    );
    await expectLater(
      () => client.synthesize(
        apiKey: 'k',
        voiceId: 'v',
        modelId: 'eleven_flash_v2_5',
        text: 'test',
      ),
      throwsA(
        isA<TtsFailure>()
            .having((e) => e.tripCooldown, 'cooldown', isTrue)
            .having((e) => e.disableUntilEdited, 'disable', isFalse),
      ),
    );
  });

  test('classifies 400 and 422 as per-call fallback only (no CB)', () async {
    for (final code in <int>[400, 422]) {
      final client = ElevenLabsClient(
        httpClient: MockClient((_) async => http.Response('bad', code)),
      );
      await expectLater(
        () => client.synthesize(
          apiKey: 'k',
          voiceId: 'v',
          modelId: 'eleven_flash_v2_5',
          text: 'test',
        ),
        throwsA(
          isA<TtsFailure>()
              .having((e) => e.tripCooldown, 'cooldown', isFalse)
              .having((e) => e.disableUntilEdited, 'disable', isFalse),
        ),
      );
    }
  });

  test('subscription quota 403 returns null without throwing', () async {
    final client = ElevenLabsClient(
      httpClient: MockClient((_) async => http.Response('forbidden', 403)),
    );
    final quota = await client.fetchSubscriptionQuota(apiKey: 'k');
    expect(quota, isNull);
  });

  test('computes model credit weights accurately', () {
    expect(ElevenLabsClient.creditWeightForModel('eleven_flash_v2_5'), 0.5);
    expect(ElevenLabsClient.creditWeightForModel('eleven_multilingual_v2'), 1.0);
  });
}
