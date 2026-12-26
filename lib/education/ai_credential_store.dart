import 'package:shared_preferences/shared_preferences.dart';

import 'ai_credential_validator.dart';
import 'education_store.dart';

/// Stores a user-owned provider credential separately from student records.
///
/// Only the authenticated ciphertext is persisted in SharedPreferences.
/// The encryption key remains in Android Keystore through [AndroidKeystoreCipher].
class AiCredentialStore {
  AiCredentialStore({SharedPreferences? preferences, SecureLocalCipher? cipher})
    : _preferences = preferences,
      _cipher = cipher ?? const AndroidKeystoreCipher();

  static const storageKey = 'edu.ai.byok.gemini.v1';
  static const preferenceKey = 'simorgh.ai.byok.gemini.v1';

  final SharedPreferences? _preferences;
  final SecureLocalCipher _cipher;

  Future<SharedPreferences> get _prefs async =>
      _preferences ?? SharedPreferences.getInstance();

  /// Returns true when an encrypted credential record exists.
  Future<bool> get hasCredential async {
    final prefs = await _prefs;
    final value = prefs.getString(preferenceKey);
    return value != null && value.isNotEmpty;
  }

  /// Decrypts only when the AI request is about to be made.
  ///
  /// Keystore invalidation or authentication failures are deliberately not
  /// converted into an empty credential: callers must ask the user to re-enter.
  Future<String?> read() async {
    final prefs = await _prefs;
    final ciphertext = prefs.getString(preferenceKey);
    if (ciphertext == null || ciphertext.isEmpty) return null;

    try {
      final plaintext = await _cipher.decrypt(ciphertext, key: storageKey);
      final normalized = normalizeValidAiCredential(plaintext);
      if (normalized == null) {
        throw const AiCredentialUnavailableException();
      }
      return normalized;
    } on AiCredentialUnavailableException {
      rethrow;
    } on Object {
      throw const AiCredentialUnavailableException();
    }
  }

  /// Encrypt first, then replace the stored value.
  ///
  /// A failed encryption leaves the previous credential untouched.
  Future<void> save(String credential) async {
    final normalized = normalizeValidAiCredential(credential);
    if (normalized == null) {
      throw const FormatException('کلید واردشده معتبر نیست.');
    }

    final ciphertext = await _cipher.encrypt(normalized, key: storageKey);
    if (ciphertext.isEmpty ||
        !ciphertext.startsWith(EducationStore.encryptedPrefix)) {
      throw const AiCredentialUnavailableException();
    }

    final prefs = await _prefs;
    final saved = await prefs.setString(preferenceKey, ciphertext);
    if (!saved) {
      throw const AiCredentialUnavailableException();
    }
  }

  Future<void> delete() async {
    final prefs = await _prefs;
    await prefs.remove(preferenceKey);
  }
}

/// Safe, fixed-message error for missing or unavailable Keystore material.
class AiCredentialUnavailableException implements Exception {
  const AiCredentialUnavailableException();

  @override
  String toString() =>
      'کلید امن این دستگاه در دسترس نیست؛ برای اتصال دوباره، کلید AI را وارد کنید.';
}
