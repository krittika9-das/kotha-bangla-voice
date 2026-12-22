import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kotha_bangla_voice/data/database.dart';
import 'package:kotha_bangla_voice/data/repositories/prefs_repository.dart';
import 'package:kotha_bangla_voice/data/secure_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _CorruptDriver implements SecureKeyValueDriver {
  bool deleted = false;

  @override
  Future<void> deleteAll() async {
    deleted = true;
  }

  @override
  Future<String?> read(String key) async {
    throw PlatformException(code: 'AEADBadTagException', message: 'corrupt');
  }

  @override
  Future<void> write(String key, String value) async {}
}

void main() {
  setUpAll(() => sqfliteFfiInit());

  setUp(() async {
    AppDatabase.configureForTesting(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await AppDatabase.instance;
  });

  tearDown(() => AppDatabase.resetForTesting());

  test('clears corrupted Keystore safely and sets recovery notice flag', () async {
    final driver = _CorruptDriver();
    final store = SecureStore(driver: driver);
    final creds = await store.readCredentials();

    expect(creds.isConfigured, isFalse);
    expect(driver.deleted, isTrue);

    final settings = await PrefsRepository().loadSettings();
    expect(settings.keystoreRecoveredNotice, isTrue);
  });
}
