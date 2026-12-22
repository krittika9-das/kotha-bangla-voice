import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../../core/constants.dart';
import '../../core/errors.dart';

class ElevenLabsQuota {
  const ElevenLabsQuota({
    required this.characterCount,
    required this.characterLimit,
  });

  final int characterCount;
  final int characterLimit;
}

class ElevenLabsClient {
  ElevenLabsClient({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final http.Client _http;

  static double creditWeightForModel(String modelId) {
    return modelId == 'eleven_flash_v2_5' ? 0.5 : 1.0;
  }

  Future<Uint8List> synthesize({
    required String apiKey,
    required String voiceId,
    required String modelId,
    required String text,
    Duration timeout = AppConstants.tier1Timeout,
  }) async {
    final uri = Uri.parse(
      '${AppConstants.elevenLabsBase}/text-to-speech/${Uri.encodeComponent(voiceId)}?output_format=${AppConstants.elevenLabsOutputFormat}',
    );

    final request = http.Request('POST', uri)
      ..headers.addAll(<String, String>{
        'xi-api-key': apiKey,
        'Content-Type': 'application/json',
        'Accept': 'audio/mpeg',
      })
      ..body = jsonEncode(<String, Object?>{
        'text': text,
        'model_id': modelId,
        'voice_settings': <String, Object?>{
          'stability': 0.5,
          'similarity_boost': 0.75,
        },
      });

    try {
      final streamed = await _http.send(request).timeout(timeout);
      final code = streamed.statusCode;

      if (code != 200) {
        if (code == 401 || code == 404) {
          throw TtsFailure(
            code: 'elevenlabs_$code',
            statusCode: code,
            messageEn: code == 401
                ? 'ElevenLabs API key rejected (401). Check your key in Settings.'
                : 'ElevenLabs Voice ID not found (404). Check your Voice ID.',
            messageBn: code == 401
                ? 'ElevenLabs API Key ভুল (401)।'
                : 'ElevenLabs Voice ID পাওয়া যায়নি (404)।',
            disableUntilEdited: true,
          );
        }
        if (code == 429) {
          throw const TtsFailure(
            code: 'elevenlabs_429',
            statusCode: 429,
            messageEn: 'ElevenLabs quota or rate limit reached (429). Switched automatically.',
            messageBn: 'ElevenLabs কোটা শেষ (429); অটো-ফলোব্যাক সক্রিয়।',
            tripCooldown: true,
          );
        }
        if (code == 400 || code == 422) {
          throw TtsFailure(
            code: 'elevenlabs_$code',
            statusCode: code,
            messageEn: 'ElevenLabs rejected this text payload ($code). Falling back for this call.',
            messageBn: 'ElevenLabs এই টেক্সট গ্রহণ করেনি ($code); পরের ইঞ্জিনে সুইচ হচ্ছে।',
          );
        }
        throw TtsFailure(
          code: 'elevenlabs_$code',
          statusCode: code,
          messageEn: 'ElevenLabs server error ($code).',
          messageBn: 'ElevenLabs সার্ভার এরর ($code)।',
          tripCooldown: code >= 500,
        );
      }

      final builder = BytesBuilder(copy: false);
      await for (final chunk in streamed.stream.timeout(timeout)) {
        if (builder.length + chunk.length > AppConstants.maxAudioDownloadBytes) {
          throw const TtsFailure(
            code: 'elevenlabs_payload_too_large',
            messageEn: 'ElevenLabs audio exceeded 2 MB limit.',
            messageBn: 'অডিও ফাইল ২ MB সীমা অতিক্রম করেছে।',
          );
        }
        builder.add(chunk);
      }

      final bytes = builder.takeBytes();
      if (bytes.isEmpty) {
        throw const TtsFailure(
          code: 'elevenlabs_empty_audio',
          messageEn: 'ElevenLabs returned empty audio.',
          messageBn: 'ElevenLabs খালি অডিও পাঠিয়েছে।',
          tripCooldown: true,
        );
      }
      return bytes;
    } on TtsFailure {
      rethrow;
    } on TimeoutException {
      throw const TtsFailure(
        code: 'elevenlabs_timeout',
        messageEn: 'ElevenLabs request timed out.',
        messageBn: 'ElevenLabs রেসপন্স টাইমআউট হয়েছে।',
        tripCooldown: true,
      );
    } on SocketException {
      throw const TtsFailure(
        code: 'elevenlabs_offline',
        messageEn: 'No internet connection for ElevenLabs.',
        messageBn: 'ইন্টারনেট সংযোগ নেই।',
        isOffline: true,
      );
    } on http.ClientException catch (e) {
      throw TtsFailure(
        code: 'elevenlabs_client_error',
        messageEn: 'ElevenLabs network error: ${e.message}',
        messageBn: 'ElevenLabs নেটওয়ার্ক এরর।',
        isOffline: true,
      );
    }
  }

  /// Quota sync errors (incl. missing `user_read` scope) never throw into TTS circuit breakers.
  Future<ElevenLabsQuota?> fetchSubscriptionQuota({
    required String apiKey,
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final uri = Uri.parse('${AppConstants.elevenLabsBase}/user/subscription');
    try {
      final resp = await _http.get(
        uri,
        headers: <String, String>{
          'xi-api-key': apiKey,
          'Accept': 'application/json',
        },
      ).timeout(timeout);
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final count = (data['character_count'] as num?)?.toInt();
      final limit = (data['character_limit'] as num?)?.toInt();
      if (count == null || limit == null || limit <= 0) return null;
      return ElevenLabsQuota(characterCount: count, characterLimit: limit);
    } catch (_) {
      return null;
    }
  }
}
