import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:dailybrief/controllers/voice_command_controller.dart';
import 'package:dailybrief/models/error_type.dart';
import 'package:dailybrief/services/gemini_service.dart';
import 'package:dailybrief/services/speech_service.dart';
import 'package:dailybrief/services/tts_service.dart';

class FakeTts extends TtsService {
  final List<String> spoken = <String>[];
  int stopCalls = 0;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }
}

class FakeSpeech extends SpeechService {
  FakeSpeech(this.text);

  final String text;

  @override
  Future<void> startListening({
    required void Function(String recognizedText) onResult,
    required void Function(ErrorType type) onError,
    String localeId = 'id_ID',
  }) async {
    onResult(text);
  }

  @override
  Future<void> cancel() async {}
}

/// Gemini yang jawabannya baru datang bila test melepaskan [complete].
class SlowGemini extends GeminiService {
  SlowGemini() : super(apiKey: 'test-key');

  final Completer<String> _jawaban = Completer<String>();

  void complete(String teks) => _jawaban.complete(teks);

  @override
  Future<String> ask(String pertanyaan, {String? konteks}) => _jawaban.future;
}

VoiceCommandController buildController({
  required String ucapan,
  required FakeTts tts,
  required GeminiService gemini,
}) {
  return VoiceCommandController(
    speech: FakeSpeech(ucapan),
    tts: tts,
    gemini: gemini,
  );
}

void main() {
  // FlutterTts dibuat oleh konstruktor TtsService meski method-nya di-fake.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  test('AI lambat: ucapan tunggu setelah 3 detik, sekali, lalu jawaban', () {
    fakeAsync((async) {
      final tts = FakeTts();
      final gemini = SlowGemini();
      final c = buildController(
        ucapan: 'kenapa hujan terjadi',
        tts: tts,
        gemini: gemini,
      );

      c.onMicPressed();
      async.flushMicrotasks();
      // Jeda audio 500 ms sebelum startListening; timer mulai setelahnya.
      async.elapse(const Duration(milliseconds: 500));
      async.flushMicrotasks();

      expect(tts.spoken, isEmpty, reason: 'belum 3 detik');

      async.elapse(const Duration(milliseconds: 2900));
      async.flushMicrotasks();
      expect(tts.spoken, isEmpty, reason: 'baru 2,9 detik sejak processing');

      async.elapse(const Duration(milliseconds: 100));
      async.flushMicrotasks();
      expect(tts.spoken, <String>[VoiceCommandController.aiWaitPrompt]);

      // Timer sudah sekali jalan; lewati waktu tambahan tetap tidak mengulang.
      async.elapse(const Duration(seconds: 4));
      async.flushMicrotasks();
      expect(
        tts.spoken.where((s) => s == VoiceCommandController.aiWaitPrompt),
        hasLength(1),
      );

      gemini.complete('Hujan terjadi karena uap air mengembun.');
      async.flushMicrotasks();
      expect(tts.spoken.last, 'Hujan terjadi karena uap air mengembun.');

      c.dispose();
    });
  });

  test('jawaban datang lebih dulu membatalkan ucapan tunggu', () {
    fakeAsync((async) {
      final tts = FakeTts();
      final gemini = SlowGemini();
      final c = buildController(
        ucapan: 'jelaskan siklus air',
        tts: tts,
        gemini: gemini,
      );

      c.onMicPressed();
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 500));
      async.flushMicrotasks();

      gemini.complete('Air menguap, mengembun, lalu jatuh lagi.');
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 4));
      async.flushMicrotasks();

      expect(tts.spoken, isNot(contains(VoiceCommandController.aiWaitPrompt)));
      c.dispose();
    });
  });

  test('perintah inti tidak memicu ucapan tunggu', () {
    fakeAsync((async) {
      final tts = FakeTts();
      final gemini = SlowGemini();
      final c = buildController(
        ucapan: 'hari ini hari apa',
        tts: tts,
        gemini: gemini,
      );

      c.onMicPressed();
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 500));
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 4));
      async.flushMicrotasks();

      expect(tts.spoken, isNot(contains(VoiceCommandController.aiWaitPrompt)));
      c.dispose();
    });
  });

  test('pembatalan menghentikan ucapan tunggu dan menolak jawaban terlambat',
      () {
    fakeAsync((async) {
      final tts = FakeTts();
      final gemini = SlowGemini();
      final c = buildController(
        ucapan: 'kenapa langit biru',
        tts: tts,
        gemini: gemini,
      );

      c.onMicPressed();
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 500));
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 3));
      async.flushMicrotasks();
      expect(tts.spoken, contains(VoiceCommandController.aiWaitPrompt));

      final stopSebelum = tts.stopCalls;
      c.cancel();
      async.flushMicrotasks();
      expect(tts.stopCalls, greaterThan(stopSebelum));

      gemini.complete('Jawaban terlambat.');
      async.flushMicrotasks();
      expect(tts.spoken, isNot(contains('Jawaban terlambat.')));

      async.elapse(const Duration(seconds: 4));
      async.flushMicrotasks();
      expect(
        tts.spoken.where((s) => s == VoiceCommandController.aiWaitPrompt),
        hasLength(1),
      );
      c.dispose();
    });
  });
}
