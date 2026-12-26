import 'package:flutter_test/flutter_test.dart';
import 'package:moshaver_tahsili/education/ai_credential_validator.dart';

void main() {
  test('normalizes surrounding whitespace without changing the key', () {
    expect(
      normalizeValidAiCredential('  user-secret-key\n'),
      'user-secret-key',
    );
  });

  test('rejects empty, overlong, whitespace and control-character keys', () {
    for (final value in [
      '',
      '   ',
      'key with spaces',
      'key\twith-tab',
      'key\nwith-newline',
      'key\u00a0with-nbsp',
      'key\u0000with-control',
      List.filled(maxAiCredentialLength + 1, 'x').join(),
    ]) {
      expect(normalizeValidAiCredential(value), isNull, reason: value);
    }

    expect(
      normalizeValidAiCredential(
        List.filled(maxAiCredentialLength, 'x').join(),
      ),
      isNotNull,
    );
  });
}
