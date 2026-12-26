/// Shared validation for user-owned AI provider credentials.
///
/// Callers must not log or include the returned value in errors. Surrounding
/// whitespace is ignored at the input boundary, matching the existing store,
/// Gemini client and advisor behavior. Whitespace or control characters inside
/// a credential are rejected so HTTP headers cannot be malformed or injected.
const int maxAiCredentialLength = 512;

final RegExp _invalidAiCredentialCharacters = RegExp(
  r'[\u0000-\u0020\u007F-\u009F\s]',
);

/// Returns the normalized credential, or null when it is not safe to use.
///
/// This is deliberately a validation helper, not a provider-specific key
/// format check: provider keys can use different alphabets and punctuation.
String? normalizeValidAiCredential(String value) {
  final normalized = value.trim();

  if (normalized.isEmpty || normalized.length > maxAiCredentialLength) {
    return null;
  }

  if (_invalidAiCredentialCharacters.hasMatch(normalized)) return null;

  return normalized;
}
