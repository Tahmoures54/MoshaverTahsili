import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Minimal, bounded Gemini REST client used to validate a user-owned key.
/// Never includes credentials or raw provider error bodies in exceptions.
class GeminiApiClient {
  GeminiApiClient({
    http.Client? client,
    Duration timeout = const Duration(seconds: 20),
  }) : _ownsClient = client == null,
       _client = client ?? http.Client(),
       _timeout = timeout {
    if (timeout <= Duration.zero) {
      throw ArgumentError.value(
        timeout,
        'timeout',
        'Must be greater than zero.',
      );
    }
  }

  static const model = 'gemini-3.8-flash';
  static const _endpoint =
      'https://generativelanguage.googleapis.com/v1beta/models/'
      '$model:generateContent';
  static const _maxResponseBytes = 64 * 1024;

  final bool _ownsClient;
  final http.Client _client;
  final Duration _timeout;

  Future<void> validateCredential(String credential) async {
    final key = credential.trim();
    if (key.isEmpty ||
        key.length > 512 ||
        RegExp(r'[\u0000-\u0020\u007F]').hasMatch(key)) {
      throw const GeminiCredentialException(
        GeminiCredentialError.invalidInput,
        'کلید واردشده معتبر نیست.',
      );
    }

    final request = http.Request('POST', Uri.parse(_endpoint))
      ..followRedirects = false
      ..headers.addAll({
        'x-goog-api-key': key,
        'Content-Type': 'application/json; charset=utf-8',
        'Accept': 'application/json',
      })
      ..body = jsonEncode({
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': 'Reply with exactly: OK'},
            ],
          },
        ],
        'generationConfig': {'maxOutputTokens': 8, 'temperature': 0},
      });

    http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(_timeout);
    } on Object {
      throw const GeminiCredentialException(
        GeminiCredentialError.network,
        'ارتباط با Gemini برقرار نشد. اینترنت را بررسی کن.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      try {
        await response.stream.listen((_) {}).cancel();
      } on Object {
        // The status code is sufficient; never read provider error bodies.
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const GeminiCredentialException(
          GeminiCredentialError.rejected,
          'Gemini کلید را نپذیرفت. فعال بودن Gemini API و محدودیت کلید را بررسی کن.',
        );
      }
      if (response.statusCode == 429) {
        throw const GeminiCredentialException(
          GeminiCredentialError.quota,
          'سهمیه یا محدودیت درخواست Gemini اجازه آزمون نداد. بعداً دوباره تلاش کن.',
        );
      }
      if (response.statusCode >= 500) {
        throw const GeminiCredentialException(
          GeminiCredentialError.provider,
          'سرویس Gemini موقتاً در دسترس نیست.',
        );
      }
      throw const GeminiCredentialException(
        GeminiCredentialError.rejected,
        'درخواست آزمایشی Gemini پذیرفته نشد. کلید و دسترسی مدل را بررسی کن.',
      );
    }

    try {
      final bytes = await _readResponseBody(response.stream);
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map ||
          decoded['candidates'] is! List ||
          (decoded['candidates'] as List).isEmpty) {
        throw const FormatException();
      }
      final candidate = (decoded['candidates'] as List).first;
      if (candidate is! Map || candidate['content'] is! Map) {
        throw const FormatException();
      }
      final parts = (candidate['content'] as Map)['parts'];
      if (parts is! List ||
          !parts.any(
            (part) =>
                part is Map &&
                part['text'] is String &&
                (part['text'] as String).trim().isNotEmpty,
          )) {
        throw const FormatException();
      }
    } on GeminiCredentialException {
      rethrow;
    } on TimeoutException {
      throw const GeminiCredentialException(
        GeminiCredentialError.network,
        'دریافت پاسخ Gemini بیش از حد طول کشید. دوباره تلاش کن.',
      );
    } on Object {
      throw const GeminiCredentialException(
        GeminiCredentialError.response,
        'پاسخ آزمایشی Gemini معتبر نبود. کلید ذخیره نشد.',
      );
    }
  }

  Future<List<int>> _readResponseBody(Stream<List<int>> stream) {
    final completer = Completer<List<int>>();
    final bytes = BytesBuilder(copy: false);
    late StreamSubscription<List<int>> subscription;

    final timer = Timer(_timeout, () {
      if (!completer.isCompleted) {
        completer.completeError(
          TimeoutException('Gemini response body timed out.'),
        );
        unawaited(subscription.cancel());
      }
    });

    subscription = stream.listen(
      (chunk) {
        if (completer.isCompleted) return;
        if (chunk.length > _maxResponseBytes - bytes.length) {
          completer.completeError(
            const GeminiCredentialException(
              GeminiCredentialError.response,
              'پاسخ آزمایشی Gemini بیش از حد مجاز بود.',
            ),
          );
          unawaited(subscription.cancel());
          return;
        }
        bytes.add(chunk);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      },
      onDone: () {
        if (!completer.isCompleted) {
          completer.complete(bytes.takeBytes());
        }
      },
      cancelOnError: true,
    );

    return completer.future.whenComplete(() {
      timer.cancel();
      return subscription.cancel();
    });
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

enum GeminiCredentialError {
  invalidInput,
  rejected,
  quota,
  network,
  provider,
  response,
}

class GeminiCredentialException implements Exception {
  const GeminiCredentialException(this.kind, this.message);

  final GeminiCredentialError kind;
  final String message;

  @override
  String toString() => message;
}
