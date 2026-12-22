import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moshaver_tahsili/education/ai_advisor_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Gemini mode resolves the key per request and sends it only in the header',
    () async {
      http.BaseRequest? captured;
      var providerReads = 0;
      Object? transportError;
      final testClient = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'finishReason': 'STOP',
                'content': {
                  'parts': [
                    {'text': 'پاسخ آموزشی'},
                  ],
                },
              },
            ],
          }),
          200,
        );
      });
      final service = AiAdvisorService(
        useGeminiApi: true,
        onTransportErrorForTesting: (error) => transportError = error,
        credentialProvider: () async {
          providerReads++;
          return 'one-time-user-key';
        },
        client: testClient,
      );

      String? result;
      Object? requestError;
      try {
        result = await service.ask(
          profile: null,
          history: [
            {'role': 'user', 'content': 'پرسش قبلی', 'status': 'completed'},
            {
              'role': 'assistant',
              'content': 'پاسخ قبلی',
              'status': 'completed',
            },
          ],
          question: 'پرسش تازه',
        );
      } on Object catch (error) {
        requestError = error;
      }

      expect(
        transportError,
        isNull,
        reason:
            'Transport threw ${transportError.runtimeType}: $transportError',
      );
      expect(requestError, isNull, reason: 'Request failed: $requestError');
      expect(result, 'پاسخ آموزشی');
      expect(providerReads, 1);
      expect(captured!.url.host, 'generativelanguage.googleapis.com');
      expect(
        captured!.url.path,
        contains('models/gemini-3.8-flash:generateContent'),
      );
      expect(captured!.headers['x-goog-api-key'], 'one-time-user-key');
      expect(captured!.headers['Authorization'], isNull);
      expect(captured!.url.query, isEmpty);

      service.dispose();
    },
  );

  test(
    'Gemini mode does not send request when credential is missing',
    () async {
      var sent = false;
      final service = AiAdvisorService(
        useGeminiApi: true,
        credentialProvider: () async => null,
        client: MockClient((_) async {
          sent = true;
          return http.Response('{}', 200);
        }),
      );

      await expectLater(
        service.ask(
          profile: null,
          history: const [],
          question: 'یک پرسش آموزشی',
        ),
        throwsA(
          isA<AiException>().having(
            (error) => error.kind,
            'kind',
            AiErrorKind.configuration,
          ),
        ),
      );
      expect(sent, isFalse);
      service.dispose();
    },
  );

  test('Gemini mode rejects incomplete or blocked candidates', () async {
    final service = AiAdvisorService(
      useGeminiApi: true,
      credentialProvider: () async => 'one-time-user-key',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'candidates': [
              {
                'finishReason': 'SAFETY',
                'content': {
                  'parts': [
                    {'text': 'partial'},
                  ],
                },
              },
            ],
          }),
          200,
        ),
      ),
    );

    await expectLater(
      service.ask(profile: null, history: const [], question: 'یک پرسش آموزشی'),
      throwsA(
        isA<AiException>().having(
          (error) => error.kind,
          'kind',
          AiErrorKind.response,
        ),
      ),
    );
    service.dispose();
  });
}
