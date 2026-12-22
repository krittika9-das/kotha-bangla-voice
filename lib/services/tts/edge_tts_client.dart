import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/io.dart';
import '../../core/bangla_formatter.dart';
import '../../core/constants.dart';
import '../../core/errors.dart';

class EdgeTtsClient {
  EdgeTtsClient({Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Uuid _uuid;

  /// Deterministic Sec-MS-GEC generator (verified by edge_tts_token_test.dart).
  static String generateSecMsGec({required int unixSeconds}) {
    final winSec = ((unixSeconds + AppConstants.winEpochSeconds) ~/ 300) * 300;
    final ticks = winSec * 10000000;
    final payload = '$ticks${AppConstants.edgeTrustedClientToken}';
    return sha256.convert(ascii.encode(payload)).toString().toUpperCase();
  }

  static String buildSsml({
    required String voiceId,
    required String text,
  }) {
    final escaped = BanglaFormatter.escapeXml(text);
    return "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='bn-IN'>"
        "<voice name='$voiceId'>"
        "<prosody pitch='+0Hz' rate='+0%' volume='+0%'>$escaped</prosody>"
        '</voice></speak>';
  }

  /// Parses an Edge TTS binary frame (2-byte big-endian header length + UTF-8 headers + MP3 bytes).
  static Uint8List? extractAudioChunk(Uint8List frame) {
    if (frame.length < 2) return null;
    final headerLen = (frame[0] << 8) | frame[1];
    if (headerLen <= 0 || frame.length < 2 + headerLen) return null;
    final headerText = utf8.decode(
      frame.sublist(2, 2 + headerLen),
      allowMalformed: true,
    );
    if (!headerText.contains('Path:audio')) return null;
    final audioStart = 2 + headerLen;
    if (audioStart >= frame.length) return Uint8List(0);
    return frame.sublist(audioStart);
  }

  Future<Uint8List> synthesize({
    required String voiceId,
    required String text,
    required Duration timeout,
  }) async {
    if (timeout <= Duration.zero) {
      throw const TtsFailure(
        code: 'edge_budget_exhausted',
        messageEn: 'Skipped Edge TTS: cumulative network budget exhausted.',
        messageBn: 'টাইমআউট বাজেট শেষ হওয়ায় সরাসরি অফলাইন ভয়েসে যাওয়া হচ্ছে।',
      );
    }

    final connectionId = _uuid.v4().replaceAll('-', '');
    final requestId = _uuid.v4().replaceAll('-', '');
    final unixSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final secMsGec = generateSecMsGec(unixSeconds: unixSec);

    final uri = Uri.parse(AppConstants.edgeTtsHost).replace(
      queryParameters: <String, String>{
        'TrustedClientToken': AppConstants.edgeTrustedClientToken,
        'ConnectionId': connectionId,
        'Sec-MS-GEC': secMsGec,
        'Sec-MS-GEC-Version': '1-${AppConstants.edgeChromiumVersion}',
      },
    );

    IOWebSocketChannel? channel;
    final completer = Completer<Uint8List>();
    final audioBuilder = BytesBuilder(copy: false);

    try {
      final ws = await WebSocket.connect(
        uri.toString(),
        headers: const <String, dynamic>{
          'Origin': 'chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold',
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
                  '(KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 '
                  'Edg/${AppConstants.edgeChromiumVersion}',
          'Pragma': 'no-cache',
          'Cache-Control': 'no-cache',
        },
      ).timeout(timeout);

      // Closed in finally block below.
      channel = IOWebSocketChannel(ws);

      final sub = channel.stream.listen(
        (dynamic message) {
          if (completer.isCompleted) return;
          if (message is String) {
            if (message.contains('Path:turn.end')) {
              final bytes = audioBuilder.takeBytes();
              if (bytes.isEmpty) {
                completer.completeError(
                  const TtsFailure(
                    code: 'edge_empty_audio',
                    messageEn: 'Edge TTS returned turn.end with no audio.',
                    messageBn: 'Edge TTS খালি অডিও পাঠিয়েছে।',
                    tripCooldown: true,
                  ),
                );
              } else {
                completer.complete(bytes);
              }
            }
          } else if (message is List<int>) {
            final frame = message is Uint8List ? message : Uint8List.fromList(message);
            final chunk = extractAudioChunk(frame);
            if (chunk != null && chunk.isNotEmpty) {
              if (audioBuilder.length + chunk.length > AppConstants.maxAudioDownloadBytes) {
                completer.completeError(
                  const TtsFailure(
                    code: 'edge_payload_too_large',
                    messageEn: 'Edge TTS audio exceeded 2 MB limit.',
                    messageBn: 'Edge TTS অডিও ২ MB সীমা অতিক্রম করেছে।',
                  ),
                );
                return;
              }
              audioBuilder.add(chunk);
            }
          }
        },
        onError: (Object error) {
          if (!completer.isCompleted) {
            completer.completeError(
              TtsFailure(
                code: 'edge_ws_error',
                messageEn: 'Edge TTS stream error: $error',
                messageBn: 'Edge TTS কানেকশন এরর।',
                tripCooldown: true,
              ),
            );
          }
        },
        onDone: () {
          if (!completer.isCompleted) {
            final bytes = audioBuilder.takeBytes();
            if (bytes.isNotEmpty) {
              completer.complete(bytes);
            } else {
              completer.completeError(
                const TtsFailure(
                  code: 'edge_closed_early',
                  messageEn: 'Edge TTS WebSocket closed before audio arrived.',
                  messageBn: 'Edge TTS অডিও ছাড়াই বন্ধ হয়েছে।',
                  tripCooldown: true,
                ),
              );
            }
          }
        },
        cancelOnError: true,
      );

      final timestamp = DateTime.now().toUtc().toIso8601String();
      final configPayload =
          'X-Timestamp:$timestamp\r\n'
          'Content-Type:application/json; charset=utf-8\r\n'
          'Path:speech.config\r\n\r\n'
          '{"context":{"synthesis":{"audio":{"metadataoptions":{"sentenceBoundaryEnabled":"false","wordBoundaryEnabled":"false"},"outputFormat":"audio-24khz-48kbitrate-mono-mp3"}}}}';

      final ssml = buildSsml(voiceId: voiceId, text: text);
      final ssmlPayload =
          'X-RequestId:$requestId\r\n'
          'Content-Type:application/ssml+xml\r\n'
          'X-Timestamp:$timestamp\r\n'
          'Path:ssml\r\n\r\n'
          '$ssml';

      channel.sink.add(configPayload);
      channel.sink.add(ssmlPayload);

      final result = await completer.future.timeout(timeout);
      await sub.cancel();
      return result;
    } on TtsFailure {
      rethrow;
    } on TimeoutException {
      throw const TtsFailure(
        code: 'edge_timeout',
        messageEn: 'Edge TTS timed out.',
        messageBn: 'Edge TTS টাইমআউট হয়েছে।',
        tripCooldown: true,
      );
    } on WebSocketException catch (e) {
      final is403 = e.message.contains('403');
      throw TtsFailure(
        code: is403 ? 'edge_403' : 'edge_ws_exception',
        statusCode: is403 ? 403 : null,
        messageEn: 'Edge TTS rejected handshake (${e.message}).',
        messageBn: is403
            ? 'Edge TTS সার্ভার 403 দিয়ে ব্লক করেছে; অফলাইন ভয়েসে সুইচ হচ্ছে।'
            : 'Edge TTS হ্যান্ডশেক ব্যর্থ।',
        tripCooldown: true,
      );
    } on SocketException {
      throw const TtsFailure(
        code: 'edge_offline',
        messageEn: 'No internet connection for Edge TTS.',
        messageBn: 'ইন্টারনেট সংযোগ নেই।',
        isOffline: true,
      );
    } finally {
      try {
        await channel?.sink.close();
      } catch (_) {}
    }
  }
}
