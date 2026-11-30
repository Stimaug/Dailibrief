/// Konfigurasi fitur "tanya Gemini".
///
/// API key tidak disimpan di source control: suntikkan lewat
/// `--dart-define-from-file=env.json` (atau `--dart-define=GEMINI_API_KEY=...`).
class AppConfig {
  const AppConfig._();

  /// Diisi dari env.json / --dart-define; kosong bila tidak diset.
  static const String geminiApiKey = String.fromEnvironment('GEMINI_API_KEY');

  /// Nama model; ubah di sini bila ingin memakai model lain.
  static const String geminiModel = 'gemini-3.5-flash-lite';

  /// Batas waktu untuk setiap request Gemini.
  static const Duration geminiTimeout = Duration(seconds: 10);
}
