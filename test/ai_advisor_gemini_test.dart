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
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final service = AiAdvisorService(
        useGeminiApi: true,
        credentialProvider: () async {
          providerReads++;
          return 'one-time-user-key';
        },
        client: testClient,
      );

      final result = await service.ask(
        profile: null,
        history: [
          {'role': 'user', 'content': 'پرسش قبلی', 'status': 'completed'},
          {'role': 'assistant', 'content': 'پاسخ قبلی', 'status': 'completed'},
        ],
        question: 'پرسش تازه',
      );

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

      final payload =
          jsonDecode((captured as http.Request).body) as Map<String, dynamic>;
      expect(payload['systemInstruction'], isA<Map<String, dynamic>>());
      final contents = payload['contents'] as List<dynamic>;
      expect(contents.map((entry) => (entry as Map<String, dynamic>)['role']), [
        'user',
        'model',
        'user',
      ]);
      expect(
        contents.map(
          (entry) => ((entry as Map<String, dynamic>)['parts'] as List<dynamic>)
              .first['text'],
        ),
        ['پرسش قبلی', 'پاسخ قبلی', 'پرسش تازه'],
      );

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

  test('Gemini mode rejects whitespace in a provider credential', () async {
    var sent = false;
    final service = AiAdvisorService(
      useGeminiApi: true,
      credentialProvider: () async => 'key with spaces',
      client: MockClient((_) async {
        sent = true;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      service.ask(profile: null, history: const [], question: 'یک پرسش آموزشی'),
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
  });

  test('Gemini mode rejects an empty candidates list before .first', () async {
    var sent = false;
    final service = AiAdvisorService(
      useGeminiApi: true,
      credentialProvider: () async => 'one-time-user-key',
      client: MockClient((_) async {
        sent = true;
        return http.Response(jsonEncode({'candidates': <dynamic>[]}), 200);
      }),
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
    expect(sent, isTrue);
    service.dispose();
  });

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
