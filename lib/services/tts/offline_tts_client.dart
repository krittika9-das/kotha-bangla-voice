import 'dart:async';
import 'package:flutter_tts/flutter_tts.dart';
import '../../core/errors.dart';

class OfflineTtsClient {
  OfflineTtsClient({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  bool _configured = false;

  Future<void> _ensureConfigured() async {
    if (_configured) return;
    await _tts.setLanguage('bn-IN');
    await _tts.setSpeechRate(0.48);
    await _tts.setPitch(1.0);
    await _tts.setVolume(1.0);
    await _tts.awaitSpeakCompletion(true);
    try {
      await _tts.setAudioAttributesForNavigation();
    } catch (_) {
      // Ignore if platform rejects attribute override.
    }
    _configured = true;
  }

  Future<bool> isBanglaAvailable() async {
    try {
      final result = await _tts.isLanguageAvailable('bn-IN');
      return result == true || result == 1;
    } catch (_) {
      return false;
    }
  }

  Future<void> speak(String text, {Duration timeout = const Duration(seconds: 25)}) async {
    await _ensureConfigured();
    final available = await isBanglaAvailable();
    if (!available) {
      throw const TtsFailure(
        code: 'offline_bn_pack_missing',
        messageEn: 'Offline Bengali (bn-IN) voice pack is not installed on this device.',
        messageBn: 'ডিভাইসে বাংলা (bn-IN) অফলাইন ভয়েস প্যাক ইনস্টল নেই।',
      );
    }
    await _tts.speak(text).timeout(timeout);
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
