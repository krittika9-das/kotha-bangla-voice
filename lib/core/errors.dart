class AppFailure implements Exception {
  const AppFailure({
    required this.code,
    required this.messageEn,
    required this.messageBn,
    this.statusCode,
  });

  final String code;
  final String messageEn;
  final String messageBn;
  final int? statusCode;

  @override
  String toString() => '[$code] $messageEn';
}

class TtsFailure extends AppFailure {
  const TtsFailure({
    required super.code,
    required super.messageEn,
    required super.messageBn,
    super.statusCode,
    this.tripCooldown = false,
    this.disableUntilEdited = false,
    this.isOffline = false,
  });

  final bool tripCooldown;
  final bool disableUntilEdited;
  final bool isOffline;
}
