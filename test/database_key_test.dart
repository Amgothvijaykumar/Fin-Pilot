import 'package:finpilot_ai/data/database_key.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('keys are 256 bits and never repeat', () {
    expect(newDatabaseKey(), matches(RegExp(r"^x'[0-9a-f]{64}'$")));
    expect(newDatabaseKey(), isNot(newDatabaseKey()));
  });

  test('the same key is used every time', () async {
    final key = await databaseKey(mayCreate: true);
    expect(await databaseKey(mayCreate: false), key);
    expect(await databaseKey(mayCreate: true), key);
  });

  test('a lost key is reported instead of being replaced', () async {
    await expectLater(databaseKey(mayCreate: false), throwsStateError);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
  });
}
