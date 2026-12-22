import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../core/constants.dart';
import 'repositories/event_log_repository.dart';
import 'repositories/prefs_repository.dart';

class ElevenLabsCredentials {
  const ElevenLabsCredentials({
    required this.apiKey,
    required this.voiceId,
    required this.modelId,
  });

  final String apiKey;
  final String voiceId;
  final String modelId;

  bool get isConfigured => apiKey.trim().isNotEmpty && voiceId.trim().isNotEmpty;
}

abstract class SecureKeyValueDriver {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> deleteAll();
}

class FlutterSecureKeyValueDriver implements SecureKeyValueDriver {
  FlutterSecureKeyValueDriver()
      : _storage = const FlutterSecureStorage(
          aOptions: AndroidOptions(
            encryptedSharedPreferences: true,
            resetOnError: false,
          ),
        );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> deleteAll() => _storage.deleteAll();
}

class SecureStore {
  SecureStore({
    SecureKeyValueDriver? driver,
    PrefsRepository? prefsRepo,
    EventLogRepository? eventLogRepo,
  })  : _driver = driver ?? FlutterSecureKeyValueDriver(),
        _prefsRepo = prefsRepo ?? PrefsRepository(),
        _eventLogRepo = eventLogRepo ?? EventLogRepository();

  static const String _keyApiKey = 'elevenlabs_api_key';
  static const String _keyVoiceId = 'elevenlabs_voice_id';
  static const String _keyModelId = 'elevenlabs_model_id';

  final SecureKeyValueDriver _driver;
  final PrefsRepository _prefsRepo;
  final EventLogRepository _eventLogRepo;

  Future<ElevenLabsCredentials> readCredentials() async {
    try {
      final apiKey = (await _driver
              .read(_keyApiKey)
              .timeout(const Duration(seconds: 5))) ??
          '';
      final voiceId = (await _driver
              .read(_keyVoiceId)
              .timeout(const Duration(seconds: 5))) ??
          '';
      final modelId = (await _driver
              .read(_keyModelId)
              .timeout(const Duration(seconds: 5))) ??
          AppConstants.elevenLabsDefaultModel;
      return ElevenLabsCredentials(
        apiKey: apiKey.trim(),
        voiceId: voiceId.trim(),
        modelId: modelId.trim().isEmpty
            ? AppConstants.elevenLabsDefaultModel
            : modelId.trim(),
      );
    } on TimeoutException {
      return const ElevenLabsCredentials(
        apiKey: '',
        voiceId: '',
        modelId: AppConstants.elevenLabsDefaultModel,
      );
    } on PlatformException catch (e) {
      await _recoverCorruptedStorage('Keystore read failed (${e.code})');
      return const ElevenLabsCredentials(
        apiKey: '',
        voiceId: '',
        modelId: AppConstants.elevenLabsDefaultModel,
      );
    } catch (e) {
      await _recoverCorruptedStorage('Keystore unexpected error: $e');
      return const ElevenLabsCredentials(
        apiKey: '',
        voiceId: '',
        modelId: AppConstants.elevenLabsDefaultModel,
      );
    }
  }

  Future<void> saveCredentials({
    required String apiKey,
    required String voiceId,
    required String modelId,
  }) async {
    try {
      await _driver.write(_keyApiKey, apiKey.trim());
      await _driver.write(_keyVoiceId, voiceId.trim());
      await _driver.write(_keyModelId, modelId.trim());
      await _prefsRepo.clearElevenLabsCb();
      await _prefsRepo.setRaw(AppConstants.prefKeystoreRecovered, 'false');
    } on PlatformException catch (e) {
      await _recoverCorruptedStorage('Keystore write failed (${e.code})');
      rethrow;
    }
  }

  Future<void> _recoverCorruptedStorage(String reason) async {
    try {
      await _driver.deleteAll().timeout(const Duration(seconds: 4));
    } catch (_) {
      // Ignore secondary deletion errors.
    }
    try {
      await _prefsRepo.setRaw(AppConstants.prefKeystoreRecovered, 'true');
      await _eventLogRepo.log(
        source: 'system',
        status: 'error',
        message: '$reason; cleared encrypted credentials safely.',
      );
    } catch (_) {
      // Never crash recovery if database logging is unavailable.
    }
  }
}
