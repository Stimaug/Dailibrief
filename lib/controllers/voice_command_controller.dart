import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/error_type.dart';
import '../services/command_service.dart';
import '../services/error_handler.dart';
import '../services/gemini_service.dart';
import '../services/speech_service.dart';
import '../services/tts_service.dart';

typedef UrlLauncher = Future<bool> Function(
  Uri url, {
  LaunchMode mode,
});

/// State aplikasi (SKPPL Tabel 4.23). Fetching Data digabung ke
/// [processing] pada tampilan (Bab 6.4).
enum VoiceState { idle, listening, processing, speaking, error }

/// VoiceCommandController (SKPPL 4.3): pengendali pusat alur dari perintah
/// suara hingga hasil.
class VoiceCommandController extends ChangeNotifier {
  VoiceCommandController({
    SpeechService? speech,
    TtsService? tts,
    GeminiService? gemini,
    UrlLauncher? urlLauncher,
  })  : _speech = speech ?? SpeechService(),
        _tts = tts ?? TtsService(),
        _urlLauncher = urlLauncher ??
            ((uri, {mode = LaunchMode.platformDefault}) =>
                launchUrl(uri, mode: mode)) {
    _commands = CommandService(
      geminiService: gemini,
      onAiWaitStarted: _startAiWaitPrompt,
    );
  }

  final SpeechService _speech;
  final TtsService _tts;
  late final CommandService _commands;
  final ErrorHandler _errors = ErrorHandler();
  final UrlLauncher _urlLauncher;

  VoiceState state = VoiceState.idle;
  String recognizedText = '';
  CommandResult? result;
  String errorMessage = '';
  String errorHint = '';

  /// True setelah hasil selesai dibacakan (kartu hasil tetap tampil).
  bool speakingDone = false;

  /// Kalimat yang diucapkan setelah jawaban selesai dibacakan.
  static const String newQuestionPrompt =
      'Ketuk layar untuk bertanya hal baru.';

  /// Pengumuman singkat bila Gemini belum selesai setelah beberapa detik,
  /// supaya pengguna tunanetra tidak mengira aplikasi macet.
  static const String aiWaitPrompt = 'Sebentar ya, saya carikan jawabannya.';
  static const Duration _aiWaitPromptDelay = Duration(seconds: 3);

  /// Jeda singkat agar audio TTS benar-benar berhenti sebelum mikrofon
  /// dibuka (mencegah mikrofon menangkap sisa suara TTS / status sibuk).
  static const Duration _audioSettleDelay = Duration(milliseconds: 500);

  /// Kalimat sambutan saat aplikasi dibuka (ditampilkan dan diucapkan).
  static const String welcomeMessage =
      'Selamat datang di DailyBrief. Temukan informasi dalam satu sentuhan. '
      'Ketuk untuk memulai pertanyaan.';

  int _session = 0; // membatalkan callback dari sesi lama
  bool _disposed = false;
  Timer? _aiWaitPromptTimer;
  bool _aiWaitPromptSpoken = false;

  bool get isListening => state == VoiceState.listening;

  void _set(VoiceState s) {
    state = s;
    if (!_disposed) notifyListeners();
  }

  void _startAiWaitPrompt() {
    _cancelAiWaitPrompt();
    final session = _session;
    _aiWaitPromptTimer = Timer(_aiWaitPromptDelay, () {
      if (_disposed ||
          session != _session ||
          state != VoiceState.processing ||
          _aiWaitPromptSpoken) {
        return;
      }
      _aiWaitPromptSpoken = true;
      _tts.speak(aiWaitPrompt).catchError((_) {});
    });
  }

  void _cancelAiWaitPrompt() {
    _aiWaitPromptTimer?.cancel();
    _aiWaitPromptTimer = null;
  }

  /// Membacakan sambutan saat layar utama dibuka. Dibatalkan otomatis bila
  /// pengguna sudah mengetuk layar.
  Future<void> greet() async {
    try {
      await _tts.speak(welcomeMessage);
    } catch (_) {
      // Sambutan tetap tampil secara visual.
    }
  }

  /// onMicPressed(): dijalankan saat tombol mikrofon / layar ditekan.
  Future<void> onMicPressed() async {
    _cancelAiWaitPrompt();
    if (state == VoiceState.processing) return;
    if (state == VoiceState.listening) {
      await cancel();
      return;
    }
    final session = ++_session;
    _aiWaitPromptSpoken = false;
    await _tts.stop();
    recognizedText = '';
    result = null;
    speakingDone = false;
    _set(VoiceState.listening);

    await Future.delayed(_audioSettleDelay);
    if (session != _session) return; // dibatalkan selama jeda

    await _speech.startListening(
      onResult: (text) {
        if (session != _session) return;
        _handleText(text, session);
      },
      onError: (type) {
        if (session != _session) return;
        _showError(type, session, speak: true);
      },
    );
  }

  Future<void> cancel() async {
    _cancelAiWaitPrompt();
    _session++;
    await _speech.cancel();
    await _tts.stop();
    _set(VoiceState.idle);
  }

  Future<void> _handleText(String text, int session) async {
    recognizedText = text;
    _set(VoiceState.processing);

    late final CommandResult r;
    try {
      // Termasuk saat menunggu Gemini: state tetap `processing` sampai
      // `_showResult` memindahkannya ke `speaking`.
      r = await _commands.process(text);
    } catch (e) {
      _cancelAiWaitPrompt();
      await _showError(_errors.classify(e), session, speak: true);
      return;
    }
    _cancelAiWaitPrompt();
    if (session != _session) return;

    if (r.isError) {
      await _showError(r.errorType ?? ErrorType.apiError, session, speak: true);
      return;
    }
    await _showResult(r, session);
  }

  /// showResult(text): menampilkan hasil dan membacakannya.
  Future<void> _showResult(CommandResult r, int session) async {
    result = r;
    _set(VoiceState.speaking);
    try {
      await _tts.speak(r.spokenText);
    } catch (_) {
      if (session != _session) return;
      // Skenario alternatif UC-08: suara gagal, tampilkan kesalahan visual.
      await _showError(ErrorType.ttsError, session, speak: false);
      return;
    }
    if (session != _session) return;

    if (r.launchUri != null) {
      try {
        final launched = await _urlLauncher(
          r.launchUri!,
          mode: LaunchMode.externalApplication,
        );
        if (!launched) throw Exception('launch failed');
      } catch (_) {
        if (session != _session) return;
        try {
          await _tts.speak(
            'Maaf, saya tidak bisa membuka Google Maps saat ini.',
          );
        } catch (_) {
          // Pesan tetap ditangani secara visual.
        }
      }
      if (session != _session) return;
    }

    // Jawaban selesai: layar bisa diketuk lagi untuk pertanyaan baru.
    speakingDone = true;
    if (!_disposed) notifyListeners();

    await Future.delayed(const Duration(milliseconds: 400));
    if (session != _session) return;
    try {
      await _tts.speak(newQuestionPrompt);
    } catch (_) {
      // Petunjuk tetap tampil secara visual.
    }
  }

  /// showError(message): menampilkan pesan dan membacakannya.
  Future<void> _showError(ErrorType type, int session,
      {required bool speak}) async {
    errorMessage = _errors.getMessage(type);
    errorHint = _errors.getHint(type);
    _set(VoiceState.error);
    if (!speak) return;
    try {
      await _tts.speak('$errorMessage. $errorHint.');
    } catch (_) {
      // Pesan tetap tampil secara visual.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelAiWaitPrompt();
    _session++;
    _speech.cancel().catchError((_) {});
    _tts.stop().catchError((_) {});
    super.dispose();
  }
}
