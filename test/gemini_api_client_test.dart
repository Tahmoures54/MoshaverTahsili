import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moshaver_tahsili/education/gemini_api_client.dart';

class _SlowBodyClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream<List<int>>.periodic(const Duration(seconds: 1), (_) => <int>[123]),
      200,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('validates with Gemini REST and sends key only in header', () async {
    http.BaseRequest? captured;
    final client = GeminiApiClient(
      client: MockClient((request) async {
        captured = request;
        return http.Response(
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
        );
      }),
    );

    await client.validateCredential('user-secret-key');

    expect(captured!.url.host, 'generativelanguage.googleapis.com');
    expect(
      captured!.url.path,
      contains('models/gemini-3.8-flash:generateContent'),
    );
    expect(captured!.headers['x-goog-api-key'], 'user-secret-key');
    expect(captured!.url.query, isEmpty);
    expect(captured!.headers['Authorization'], isNull);
    final request = captured as http.Request;
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['contents'], isA<List<dynamic>>());
    expect(request.body, isNot(contains('user-secret-key')));
    client.dispose();
  });

  test(
    'maps invalid credentials without exposing provider response body',
    () async {
      final client = GeminiApiClient(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {'message': 'private-provider-detail user-secret-key'},
            }),
            401,
          ),
        ),
      );

      await expectLater(
        client.validateCredential('user-secret-key'),
        throwsA(
          isA<GeminiCredentialException>()
              .having(
                (error) => error.kind,
                'kind',
                GeminiCredentialError.rejected,
              )
              .having(
                (error) => error.message,
                'message',
                isNot(contains('user-secret-key')),
              )
              .having(
                (error) => error.message,
                'message',
                isNot(contains('private-provider-detail')),
              ),
        ),
      );
      client.dispose();
    },
  );

  test('rejects invalid key locally without making a request', () async {
    var sent = false;
    final client = GeminiApiClient(
      client: MockClient((_) async {
        sent = true;
        return http.Response('{}', 200);
      }),
    );

    for (final invalid in ['key with spaces', 'key\u00a0with-nbsp']) {
      await expectLater(
        client.validateCredential(invalid),
        throwsA(isA<GeminiCredentialException>()),
      );
    }
    expect(sent, isFalse);
    client.dispose();
  });

  test('rejects an empty candidates list as an invalid response', () async {
    final client = GeminiApiClient(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'candidates': <dynamic>[]}),
          200,
        ),
      ),
    );

    await expectLater(
      client.validateCredential('user-secret-key'),
      throwsA(
        isA<GeminiCredentialException>().having(
          (error) => error.kind,
          'kind',
          GeminiCredentialError.response,
        ),
      ),
    );
    client.dispose();
  });

  test('times out while waiting for the validation response body', () async {
    final client = GeminiApiClient(
      client: _SlowBodyClient(),
      timeout: const Duration(milliseconds: 10),
    );

    await expectLater(
      client.validateCredential('user-secret-key'),
      throwsA(
        isA<GeminiCredentialException>().having(
          (error) => error.kind,
          'kind',
          GeminiCredentialError.network,
        ),
      ),
    );
    client.dispose();
  });

  test('maps quota responses to a safe fixed message', () async {
    final client = GeminiApiClient(
      client: MockClient(
        (_) async => http.Response('secret provider detail', 429),
      ),
    );

    await expectLater(
      client.validateCredential('user-secret-key'),
      throwsA(
        isA<GeminiCredentialException>().having(
          (error) => error.kind,
          'kind',
          GeminiCredentialError.quota,
        ),
      ),
    );
    client.dispose();
  });
}
