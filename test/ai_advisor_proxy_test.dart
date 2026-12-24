import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moshaver_tahsili/education/ai_advisor_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'external gateway receives no provider credential from the app',
    () async {
      http.BaseRequest? captured;
      final service = AiAdvisorService(
        useProxyApi: true,
        endpoint: 'https://ai.example.test/v1/chat/completions',
        model: 'simorgh-educational',
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'finish_reason': 'stop',
                  'message': {'content': 'پاسخ آموزشی سیمرغ'},
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      expect(service.isConfigured, isTrue);
      expect(
        await service.ask(
          profile: null,
          history: const [],
          question: 'چطور کسرها را یاد بگیرم؟',
        ),
        'پاسخ آموزشی سیمرغ',
      );

      expect(
        captured!.url.toString(),
        'https://ai.example.test/v1/chat/completions',
      );
      expect(captured!.headers.containsKey('authorization'), isFalse);
      expect(captured!.headers.containsKey('x-goog-api-key'), isFalse);
      expect(captured!.headers['content-type'], contains('application/json'));
      final payload =
          jsonDecode((captured as http.Request).body) as Map<String, dynamic>;
      expect(payload['model'], 'simorgh-educational');
      expect(payload['messages'], isA<List<dynamic>>());
      service.dispose();
    },
  );

  test(
    'external gateway refuses an unconfigured endpoint before network',
    () async {
      var sent = false;
      final service = AiAdvisorService(
        useProxyApi: true,
        endpoint: '',
        client: MockClient((_) async {
          sent = true;
          return http.Response('{}', 200);
        }),
      );

      expect(service.isConfigured, isFalse);
      await expectLater(
        service.ask(profile: null, history: const [], question: 'پرسش'),
        throwsA(isA<AiException>()),
      );
      expect(sent, isFalse);
      service.dispose();
    },
  );

  test('external gateway rejects non-HTTPS endpoints', () async {
    final service = AiAdvisorService(
      useProxyApi: true,
      endpoint: 'http://ai.example.test/v1/chat/completions',
    );

    expect(service.isConfigured, isFalse);
    service.dispose();
  });
}
