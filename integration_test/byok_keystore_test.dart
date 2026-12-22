import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:moshaver_tahsili/education/ai_credential_store.dart';
import 'package:moshaver_tahsili/education/education_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'BYOK key uses real Android Keystore and stays outside student records',
    (_) async {
      // This test runs only on the disposable CI emulator. It clears app
      // preferences before and after execution.
      final preferences = await SharedPreferences.getInstance();
      await preferences.clear();

      try {
        final educationStore = await EducationStore.open(
          preferences: preferences,
        );
        await educationStore.saveProfile({
          'nickname': 'byok-student-data-preserved',
        });

        final credentialStore = AiCredentialStore(
          preferences: preferences,
        );
        const canary = 'simorgh-device-byok-integration-canary';
        await credentialStore.save(canary);

        final ciphertext = preferences.getString(
          AiCredentialStore.preferenceKey,
        );
        expect(ciphertext, isNotNull);
        expect(ciphertext, startsWith(EducationStore.encryptedPrefix));
        expect(ciphertext, isNot(contains(canary)));
        expect(await credentialStore.read(), canary);

        // The credential-specific AAD must reject decryption under a
        // different storage key.
        await expectLater(
          const AndroidKeystoreCipher().decrypt(
            ciphertext!,
            key: 'edu.ai.byok.wrong-aad',
          ),
          throwsA(anything),
        );

        final reopened = await EducationStore.open(
          preferences: preferences,
        );
        expect(
          reopened.profile?['nickname'],
          'byok-student-data-preserved',
        );

        await credentialStore.delete();
        expect(await credentialStore.hasCredential, isFalse);
        expect(
          (await EducationStore.open(preferences: preferences))
              .profile?['nickname'],
          'byok-student-data-preserved',
        );
      } finally {
        await preferences.clear();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
