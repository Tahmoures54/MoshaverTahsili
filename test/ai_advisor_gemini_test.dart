import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:moshaver_tahsili/education/ai_advisor_service.dart';

class _GeminiTestClient extends http.BaseClient {
  _GeminiTestClient(this.handler);

  final Future<http.Response> Function(http.BaseRequest request) handler;
  Object? transportFailure;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    try {
      final body = await request.finalize().toBytes();

      // Rebuild a replayable request for the test handler after finalizing the
      // AbortableRequest supplied by the production service.
      final replay = http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..followRedirects = request.followRedirects
        ..maxRedirects = request.maxRedirects
        ..bodyBytes = body;
      final response = await handler(replay);
      return http.StreamedResponse(
        Stream<List<int>>.value(response.bodyBytes),
        response.statusCode,
        headers: response.headers,
        request: replay,
      );
    } catch (error) {
      transportFailure = error;
      rethrow;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Gemini mode resolves key per request and maps conversation roles',
    () async {
      http.BaseRequest? captured;
      var providerReads = 0;
      final testClient = _GeminiTestClient((request) async {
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
        credentialProvider: () async {
          providerReads++;
          return 'one-time-user-key';
        },
        client: testClient,
      );

      String? askFailure;
      String? result;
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
      } catch (error) {
        askFailure = error.toString();
      }

      expect(
        testClient.transportFailure,
        isNull,
        reason: 'Mock transport failed: ${testClient.transportFailure}',
      );
      expect(askFailure, isNull, reason: 'Service failed: $askFailure');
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

      final body =
          jsonDecode((captured as http.Request).body) as Map<String, dynamic>;
      expect(body['systemInstruction'], isA<Map<String, dynamic>>());
      final contents = body['contents'] as List<dynamic>;
      expect(
        contents.map((entry) => (entry as Map<String, dynamic>)['role']),
        containsAll(['user', 'model']),
      );
      expect(
        ((contents.last as Map<String, dynamic>)['parts'] as List<dynamic>)
            .first['text'],
        'پرسش تازه',
      );
      expect(
        (captured as http.Request).body,
        isNot(contains('one-time-user-key')),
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
        client: _GeminiTestClient((_) async {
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
      client: _GeminiTestClient(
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
