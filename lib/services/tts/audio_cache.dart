import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'dart:convert';
import '../../core/bangla_formatter.dart';
import '../../core/constants.dart';

class AudioCacheEntry {
  const AudioCacheEntry({
    required this.filePath,
    required this.tier,
    required this.key,
  });

  final String filePath;
  final String tier;
  final String key;
}

class AudioCache {
  AudioCache({
    Directory? baseDir,
    this.maxBytes = AppConstants.maxAudioCacheBytes,
  }) : _overrideBaseDir = baseDir;

  final Directory? _overrideBaseDir;
  final int maxBytes;

  static String computeKey({
    required String tier,
    required String voiceId,
    required String modelId,
    required String text,
  }) {
    final normalized = BanglaFormatter.normalizeTextForCache(text);
    final raw = '$tier|$voiceId|$modelId|$normalized';
    return sha256.convert(utf8.encode(raw)).toString();
  }

  Future<Directory> _cacheDir() async {
    final root = _overrideBaseDir ?? await getTemporaryDirectory();
    final dir = Directory(p.join(root.path, 'kotha_audio_cache'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _tempDir() async {
    final root = _overrideBaseDir ?? await getTemporaryDirectory();
    final dir = Directory(p.join(root.path, 'kotha_audio_tmp'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File?> getCachedFile({
    required String tier,
    required String voiceId,
    required String modelId,
    required String text,
  }) async {
    final key = computeKey(tier: tier, voiceId: voiceId, modelId: modelId, text: text);
    final dir = await _cacheDir();
    final file = File(p.join(dir.path, '$key.mp3'));
    if (await file.exists() && await file.length() > 0) {
      // Touch modified time for LRU ordering.
      try {
        await file.setLastModified(DateTime.now());
      } catch (_) {}
      return file;
    }
    return null;
  }

  Future<File> putCachedBytes({
    required String tier,
    required String voiceId,
    required String modelId,
    required String text,
    required Uint8List bytes,
  }) async {
    final key = computeKey(tier: tier, voiceId: voiceId, modelId: modelId, text: text);
    final dir = await _cacheDir();
    final tmpPath = p.join(dir.path, '$key.${DateTime.now().microsecondsSinceEpoch}.part');
    final targetPath = p.join(dir.path, '$key.mp3');
    final tmpFile = File(tmpPath);
    try {
      await tmpFile.writeAsBytes(bytes, flush: true);
      final target = await tmpFile.rename(targetPath);
      await evictIfNeeded();
      return target;
    } catch (_) {
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<File> createUniqueTempFile(String prefix) async {
    final dir = await _tempDir();
    return File(p.join(dir.path, '${prefix}_${DateTime.now().microsecondsSinceEpoch}.mp3'));
  }

  Future<void> evictIfNeeded() async {
    final dir = await _cacheDir();
    final files = <({File file, int size, DateTime modified})>[];
    var total = 0;

    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.mp3')) {
        try {
          final stat = await entity.stat();
          total += stat.size;
          files.add((file: entity, size: stat.size, modified: stat.modified));
        } catch (_) {}
      }
    }

    if (total <= maxBytes) return;
    files.sort((a, b) => a.modified.compareTo(b.modified));
    for (final entry in files) {
      if (total <= maxBytes) break;
      try {
        await entry.file.delete();
        total -= entry.size;
      } catch (_) {}
    }
  }

  Future<int> sweepStaleTempFiles({Duration maxAge = const Duration(minutes: 30)}) async {
    final cutoff = DateTime.now().subtract(maxAge);
    var deleted = 0;
    for (final dir in <Directory>[await _tempDir(), await _cacheDir()]) {
      await for (final entity in dir.list()) {
        if (entity is File) {
          final isTemp = dir.path.endsWith('kotha_audio_tmp') ||
              entity.path.endsWith('.part');
          if (!isTemp) continue;
          try {
            final stat = await entity.stat();
            if (stat.modified.isBefore(cutoff)) {
              await entity.delete();
              deleted++;
            }
          } catch (_) {}
        }
      }
    }
    return deleted;
  }

  Future<int> clearAll() async {
    var deleted = 0;
    for (final dir in <Directory>[await _cacheDir(), await _tempDir()]) {
      await for (final entity in dir.list()) {
        if (entity is File) {
          try {
            await entity.delete();
            deleted++;
          } catch (_) {}
        }
      }
    }
    return deleted;
  }

  Future<int> totalCacheBytes() async {
    final dir = await _cacheDir();
    var total = 0;
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.mp3')) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }
}
