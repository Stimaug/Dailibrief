import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

/// Exception dasar untuk semua kegagalan [GeminiService.ask].
abstract class GeminiException implements Exception {
  const GeminiException([this.message = 'Gagal memanggil Gemini.']);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

class GeminiNoInternet extends GeminiException {
  const GeminiNoInternet() : super('Tidak ada koneksi internet.');
}

class GeminiTimeout extends GeminiException {
  const GeminiTimeout() : super('Permintaan Gemini melebihi batas waktu.');
}

class GeminiQuotaExceeded extends GeminiException {
  const GeminiQuotaExceeded() : super('Kuota Gemini habis (HTTP 429).');
}

class GeminiAuthError extends GeminiException {
  const GeminiAuthError() : super('API key Gemini tidak valid.');
}

class GeminiModelNotFound extends GeminiException {
  const GeminiModelNotFound() : super('Model Gemini tidak ditemukan (HTTP 404).');
}

class GeminiFailed extends GeminiException {
  const GeminiFailed([super.message = 'Respons Gemini tidak valid.']);
}

/// Memanggil REST API Gemini `generateContent`.
///
/// [client] dan [apiKey] bisa disuntikkan untuk keperluan test. Tanpa
/// [apiKey], nilai diambil dari [AppConfig.geminiApiKey].
class GeminiService {
  GeminiService({http.Client? client, String? apiKey})
      : _client = client ?? http.Client(),
        _apiKeyOverride = apiKey;

  final http.Client _client;
  final String? _apiKeyOverride;

  static const String _systemInstruction =
      'Jawab dalam Bahasa Indonesia, maksimal 2-3 kalimat, tanpa markdown, '
      'simbol, emoji, atau daftar karena jawaban akan dibacakan TTS. '
      'Katakan terus terang bila tidak tahu. Jangan mengarang data real-time '
      '(tanggal, jam, cuaca, lokasi) di luar konteks yang diberikan.';

  /// Cukup untuk 2-3 kalimat, dengan ruang jika jawaban sedikit panjang.
  static const int _maxOutputTokens = 400;

  static const int _maxAttempts = 2;
  static const Duration _retryDelay = Duration(seconds: 1);

  Future<String> ask(String pertanyaan, {String? konteks}) async {
    if (_apiKeyOverride == null && AppConfig.geminiApiKey.isEmpty) {
      throw const GeminiAuthError();
    }
    final apiKey = _apiKeyOverride ?? AppConfig.geminiApiKey;
    if (apiKey.isEmpty) throw const GeminiAuthError();

    final teks = pertanyaan.trim();
    if (teks.isEmpty) {
      throw const GeminiFailed('Pertanyaan tidak boleh kosong.');
    }

    final prompt = (konteks != null && konteks.trim().isNotEmpty)
        ? 'Data saat ini:\n${konteks.trim()}\n\nPertanyaan: $teks'
        : teks;

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/'
      '${AppConfig.geminiModel}:generateContent',
    );

    final body = jsonEncode(<String, dynamic>{
      'systemInstruction': <String, dynamic>{
        'parts': <dynamic>[
          <String, String>{'text': _systemInstruction},
        ],
      },
      'contents': <dynamic>[
        <String, dynamic>{
          'role': 'user',
          'parts': <dynamic>[
            <String, String>{'text': prompt},
          ],
        },
      ],
      'generationConfig': <String, dynamic>{
        'maxOutputTokens': _maxOutputTokens,
      },
    });

    final response = await _postWithRetry(
      uri: uri,
      apiKey: apiKey,
      body: body,
    );

    if (response.statusCode == 400 &&
        response.body.contains('API_KEY_INVALID')) {
      throw const GeminiAuthError();
    }
    if (response.statusCode == 429) throw const GeminiQuotaExceeded();
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const GeminiAuthError();
    }
    if (response.statusCode == 404) throw const GeminiModelNotFound();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final suffix = (response.statusCode == 500 || response.statusCode == 503)
          ? ' setelah percobaan ulang'
          : '';
      throw GeminiFailed(
          'Gemini mengembalikan HTTP ${response.statusCode}$suffix.');
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const GeminiFailed('Respons Gemini bukan JSON yang valid.');
    }

    if (decoded is! Map) {
      throw const GeminiFailed('Bentuk respons Gemini tidak dikenali.');
    }

    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw const GeminiFailed('Gemini tidak mengembalikan jawaban.');
    }

    final first = candidates.first;
    final finishReason = first is Map ? first['finishReason'] : null;
    final content = first is Map ? first['content'] : null;
    if (content is! Map) {
      throw const GeminiFailed('Bagian content tidak ditemukan.');
    }

    final parts = content['parts'];
    if (parts is! List) {
      throw const GeminiFailed('Bagian parts tidak ditemukan.');
    }

    // Bagian non-teks (misalnya pesan dengan thoughtSignature) diabaikan.
    final texts = parts
        .whereType<Map>()
        .map((part) => part['text'])
        .whereType<String>()
        .map((text) => text.trim())
        .where((text) => text.isNotEmpty)
        .toList();

    if (texts.isEmpty) {
      if (finishReason == 'MAX_TOKENS') {
        throw const GeminiFailed('Jawaban terpotong sebelum menghasilkan teks.');
      }
      throw const GeminiFailed('Jawaban Gemini kosong.');
    }

    // finishReason MAX_TOKENS tetap diterima selama ada teks yang bisa dibaca.
    return texts
        .join(' ')
        .replaceAll(RegExp(r'[*#`_]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<http.Response> _postWithRetry({
    required Uri uri,
    required String apiKey,
    required String body,
  }) async {
    for (var attempt = 1; ; attempt++) {
      http.Response response;
      try {
        response = await _client
            .post(
              uri,
              headers: <String, String>{
                'x-goog-api-key': apiKey,
                'Content-Type': 'application/json',
              },
              body: body,
            )
            .timeout(AppConfig.geminiTimeout);
      } on TimeoutException {
        throw const GeminiTimeout();
      } on http.ClientException {
        throw const GeminiNoInternet();
      } on IOException {
        throw const GeminiNoInternet();
      }

      final retryable =
          response.statusCode == 500 || response.statusCode == 503;
      if (!retryable || attempt >= _maxAttempts) return response;
      await Future<void>.delayed(_retryDelay);
    }
  }
}
