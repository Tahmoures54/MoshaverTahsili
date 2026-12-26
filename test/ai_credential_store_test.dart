import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:moshaver_tahsili/education/ai_credential_store.dart';
import 'package:moshaver_tahsili/education/education_store.dart';

class _Cipher implements SecureLocalCipher {
  bool failEncrypt = false;
  bool failDecrypt = false;

  @override
  Future<String> encrypt(String plaintext, {required String key}) async {
    if (failEncrypt) throw StateError('crypto failure');
    return '${EducationStore.encryptedPrefix}'
        '${Uri.encodeComponent(key)}:'
        '${Uri.encodeComponent(plaintext)}';
  }

  @override
  Future<String> decrypt(String ciphertext, {required String key}) async {
    if (failDecrypt) throw StateError('keystore unavailable');
    final payload = ciphertext.substring(EducationStore.encryptedPrefix.length);
    final separator = payload.indexOf(':');
    if (separator < 0 ||
        Uri.decodeComponent(payload.substring(0, separator)) != key) {
      throw const FormatException('AAD mismatch');
    }
    return Uri.decodeComponent(payload.substring(separator + 1));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('stores ciphertext only and reads credential on demand', () async {
    final prefs = await SharedPreferences.getInstance();
    final cipher = _Cipher();
    final store = AiCredentialStore(preferences: prefs, cipher: cipher);

    await store.save('AIza-example-user-key');

    expect(await store.hasCredential, isTrue);
    expect(
      prefs.getString(AiCredentialStore.preferenceKey),
      isNot('AIza-example-user-key'),
    );
    expect(await store.read(), 'AIza-example-user-key');
  });

  test('rejects blank and whitespace-containing credentials', () async {
    final store = AiCredentialStore(cipher: _Cipher());

    await expectLater(store.save('  '), throwsFormatException);
    await expectLater(store.save('key with spaces'), throwsFormatException);
    await expectLater(store.save('key\u00a0with-nbsp'), throwsFormatException);
    expect(await store.hasCredential, isFalse);
  });

  test('failed replacement preserves the previous ciphertext', () async {
    final prefs = await SharedPreferences.getInstance();
    final cipher = _Cipher();
    final store = AiCredentialStore(preferences: prefs, cipher: cipher);

    await store.save('old-key');
    final previous = prefs.getString(AiCredentialStore.preferenceKey);
    cipher.failEncrypt = true;

    await expectLater(store.save('new-key'), throwsStateError);
    expect(prefs.getString(AiCredentialStore.preferenceKey), previous);
    expect(await store.read(), 'old-key');
  });

  test('Keystore failure is surfaced as a re-entry requirement', () async {
    final prefs = await SharedPreferences.getInstance();
    final cipher = _Cipher();
    final store = AiCredentialStore(preferences: prefs, cipher: cipher);
    await store.save('valid-key');
    cipher.failDecrypt = true;

    await expectLater(
      store.read(),
      throwsA(isA<AiCredentialUnavailableException>()),
    );
    expect(await store.hasCredential, isTrue);
  });

  test('delete removes only the AI credential', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('student.profile', 'preserve-me');
    final store = AiCredentialStore(preferences: prefs, cipher: _Cipher());

    await store.save('valid-key');
    await store.delete();

    expect(await store.hasCredential, isFalse);
    expect(prefs.getString('student.profile'), 'preserve-me');
  });
}
