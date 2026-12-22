import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moshaver_tahsili/education/ai_credential_store.dart';
import 'package:moshaver_tahsili/education/education_store.dart';
import 'package:moshaver_tahsili/education/gemini_api_client.dart';
import 'package:moshaver_tahsili/education/gemini_settings_page.dart';

class _TestCipher implements SecureLocalCipher {
  bool failDecrypt = false;

  @override
  Future<String> encrypt(String plaintext, {required String key}) async =>
      '${EducationStore.encryptedPrefix}${base64Url.encode(utf8.encode('$key:$plaintext'))}';

  @override
  Future<String> decrypt(String ciphertext, {required String key}) async {
    if (failDecrypt) throw StateError('keystore invalidated');
    final payload = utf8.decode(
      base64Url.decode(
        ciphertext.substring(EducationStore.encryptedPrefix.length),
      ),
    );
    final separator = payload.indexOf(':');
    if (payload.substring(0, separator) != key) {
      throw const FormatException('AAD mismatch');
    }
    return payload.substring(separator + 1);
  }
}

class _FakeGeminiApiClient extends GeminiApiClient {
  _FakeGeminiApiClient({this.reject = false});

  final bool reject;
  bool validated = false;

  @override
  Future<void> validateCredential(String credential) async {
    validated = true;
    if (reject) {
      throw const GeminiCredentialException(
        GeminiCredentialError.rejected,
        'Gemini کلید را نپذیرفت.',
      );
    }
  }
}

class _UnavailableCredentialStore extends AiCredentialStore {
  _UnavailableCredentialStore() : super(cipher: _TestCipher());

  @override
  Future<bool> get hasCredential async => true;

  @override
  Future<String?> read() async {
    throw const AiCredentialUnavailableException();
  }
}

http.Response _success() => http.Response(
  jsonEncode({
    'candidates': [
      {
        'content': {
          'parts': [
            {'text': 'OK'},
          ],
        },
      },
    ],
  }),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('validates before saving and never displays the stored key', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final store = AiCredentialStore(
      preferences: preferences,
      cipher: _TestCipher(),
    );
    final api = _FakeGeminiApiClient();

    await tester.pumpWidget(
      MaterialApp(
        home: GeminiSettingsPage(credentialStore: store, apiClient: api),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'user-owned-gemini-key');
    await tester.tap(find.text('بررسی و ذخیره کلید'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    await tester.pump();

    expect(api.validated, isTrue);
    expect(await store.read(), 'user-owned-gemini-key');
    expect(
      preferences.getString(AiCredentialStore.preferenceKey),
      isNot(contains('user-owned-gemini-key')),
    );
    expect(find.text('user-owned-gemini-key'), findsNothing);
    api.dispose();
  });

  testWidgets('does not save a key rejected by the provider', (tester) async {
    final store = AiCredentialStore(cipher: _TestCipher());
    final api = _FakeGeminiApiClient(reject: true);

    await tester.pumpWidget(
      MaterialApp(
        home: GeminiSettingsPage(credentialStore: store, apiClient: api),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'rejected-user-key');
    await tester.tap(find.text('بررسی و ذخیره کلید'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    await tester.pump();

    expect(api.validated, isTrue);
    expect(await store.hasCredential, isFalse);
    expect(find.textContaining('کلید را نپذیرفت'), findsOneWidget);
    api.dispose();
  });

  testWidgets('Keystore loss asks for re-entry and preserves student data', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('student.profile', 'keep-this-record');
    final store = _UnavailableCredentialStore();
    final api = _FakeGeminiApiClient();

    await tester.pumpWidget(
      MaterialApp(
        home: GeminiSettingsPage(credentialStore: store, apiClient: api),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('یک کلید رمزنگاری‌شده روی این دستگاه ذخیره است.'),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('کلید قبلی با کلید امن این دستگاه'),
      findsOneWidget,
    );
    expect(find.text('keep-this-record'), findsNothing);
    expect(preferences.getString('student.profile'), 'keep-this-record');
    expect(await store.hasCredential, isTrue);
    api.dispose();
  });
}
