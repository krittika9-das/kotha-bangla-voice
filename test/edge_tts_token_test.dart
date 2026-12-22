import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_bangla_voice/services/tts/edge_tts_client.dart';

void main() {
  test('matches deterministic Sec-MS-GEC test vector for unixSec=1700000000', () {
    final token = EdgeTtsClient.generateSecMsGec(unixSeconds: 1700000000);
    expect(
      token,
      '42301B335578FEFDAE2637DED1ABD614505D432559EC08032B82048483726AFF',
    );
  });

  test('extracts MP3 payload from Edge binary frame with 2-byte header length', () {
    final header = utf8.encode('X-RequestId:abc\r\nContent-Type:audio/mpeg\r\nPath:audio\r\n');
    final mp3 = <int>[0x49, 0x44, 0x33, 0x04];
    final frame = Uint8List(2 + header.length + mp3.length);
    frame[0] = (header.length >> 8) & 0xFF;
    frame[1] = header.length & 0xFF;
    frame.setRange(2, 2 + header.length, header);
    frame.setRange(2 + header.length, frame.length, mp3);

    final extracted = EdgeTtsClient.extractAudioChunk(frame);
    expect(extracted, equals(Uint8List.fromList(mp3)));
  });

  test('ignores non-audio binary frames', () {
    final header = utf8.encode('Path:response\r\n');
    final frame = Uint8List(2 + header.length);
    frame[0] = 0;
    frame[1] = header.length;
    frame.setRange(2, frame.length, header);

    expect(EdgeTtsClient.extractAudioChunk(frame), isNull);
  });

  test('escapes XML inside generated SSML', () {
    final ssml = EdgeTtsClient.buildSsml(
      voiceId: 'bn-IN-TanishaaNeural',
      text: 'A & B <test>',
    );
    expect(ssml, contains('A &amp; B &lt;test&gt;'));
  });
}
