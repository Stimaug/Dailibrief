import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:dailybrief/services/gemini_service.dart';

void main() {
  const apiKey = 'test-key';

  group('GeminiService.ask', () {
    test('sukses: mengirim POST, memakai konteks, dan membersihkan markdown',
        () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(
          request.url.toString(),
          contains('/v1beta/models/gemini-3.5-flash-lite:generateContent'),
        );
        expect(request.headers['Content-Type'], 'application/json');
        expect(request.headers['x-goog-api-key'], apiKey);
        expect(request.body, contains('Data saat ini'));
        expect(request.body, contains('Jam 10.00'));
        expect(request.body, contains('"maxOutputTokens":400'));

        return http.Response(
          '{"candidates":[{"content":{"parts":[{"text":"**Halo** #dunia`!"}]}}]}',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });

      final result = await GeminiService(client: client, apiKey: apiKey).ask(
        'Apa kabar?',
        konteks: 'Jam 10.00',
      );

      expect(result, 'Halo dunia!');
      expect(result, isNot(contains(RegExp(r'[*#`_]'))));
    });

    test('API key kosong -> GeminiAuthError tanpa request', () async {
      var called = false;
      final client = MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      });

      expect(
        () => GeminiService(client: client, apiKey: '').ask('Halo'),
        throwsA(isA<GeminiAuthError>()),
      );
      expect(called, isFalse);
    });

    test('HTTP 400 API_KEY_INVALID -> GeminiAuthError', () async {
      final client = MockClient(
        (_) async => http.Response(
          '{"error":{"message":"API_KEY_INVALID"}}',
          400,
        ),
      );

      expect(
        () => GeminiService(client: client, apiKey: apiKey).ask('Halo'),
        throwsA(isA<GeminiAuthError>()),
      );
    });

    test('HTTP 429 -> GeminiQuotaExceeded', () async {
      final client = MockClient(
        (_) async => http.Response('{"error":{"code":429}}', 429),
      );

      expect(
        () => GeminiService(client: client, apiKey: apiKey).ask('Halo'),
        throwsA(isA<GeminiQuotaExceeded>()),
      );
    });

    test('timeout -> GeminiTimeout', () async {
      final client = MockClient((_) async {
        throw TimeoutException('simulated timeout');
      });

      expect(
        () => GeminiService(client: client, apiKey: apiKey).ask('Halo'),
        throwsA(isA<GeminiTimeout>()),
      );
    });

    test('respons tanpa kandidat -> GeminiFailed', () async {
      final client = MockClient(
        (_) async => http.Response('{"candidates":[]}', 200),
      );

      expect(
        () => GeminiService(client: client, apiKey: apiKey).ask('Halo'),
        throwsA(isA<GeminiFailed>()),
      );
    });

    test('bagian dengan thoughtSignature diabaikan', () async {
      final client = MockClient(
        (_) async => http.Response(
          '{"candidates":[{"content":{"parts":['
          '{"thoughtSignature":"abc"},'
          '{"text":"Saya tidak tahu."}'
          ']}}]}',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        ),
      );

      final result =
          await GeminiService(client: client, apiKey: apiKey).ask('Halo');

      expect(result, 'Saya tidak tahu.');
    });

    test('finishReason MAX_TOKENS dengan teks tetap dikembalikan', () async {
      final client = MockClient(
        (_) async => http.Response(
          '{"candidates":[{"finishReason":"MAX_TOKENS",'
          '"content":{"parts":[{"text":"Cuaca besok tidak diketahui."}]}}]}',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        ),
      );

      final result =
          await GeminiService(client: client, apiKey: apiKey).ask('Cuaca besok?');

      expect(result, 'Cuaca besok tidak diketahui.');
    });
  });
}
