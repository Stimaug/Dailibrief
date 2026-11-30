import 'dart:async';
import 'dart:io';
import '../models/error_type.dart';
import 'gemini_service.dart';

/// ErrorHandler (SKPPL 4.11): menerjemahkan ErrorType menjadi pesan yang
/// mudah dipahami pengguna. (Pencatatan ke Firebase Crashlytics belum
/// dipasang; lihat catatan di README.)
class ErrorHandler {
  String getMessage(ErrorType type) {
    switch (type) {
      case ErrorType.micDenied:
        return 'Izin mikrofon ditolak';
      case ErrorType.noSpeech:
        return 'Tidak ada suara terdeteksi';
      case ErrorType.unknownCommand:
        return 'Perintah tidak dikenali';
      case ErrorType.gpsOff:
        return 'GPS tidak aktif';
      case ErrorType.noInternet:
        return 'Tidak ada koneksi internet';
      case ErrorType.apiError:
        return 'Informasi tidak dapat diambil';
      case ErrorType.ttsError:
        return 'Suara gagal diputar';
      case ErrorType.aiTimeout:
        return 'Maaf, jawaban AI memakan waktu terlalu lama. Coba lagi nanti.';
      case ErrorType.aiQuotaExceeded:
        return 'Maaf, kuota layanan AI sudah habis. Coba lagi nanti.';
      case ErrorType.aiFailed:
        return 'Maaf, layanan jawaban AI sedang tidak tersedia. Coba lagi nanti.';
    }
  }

  /// Petunjuk singkat di bawah pesan kesalahan.
  String getHint(ErrorType type) {
    switch (type) {
      case ErrorType.micDenied:
        return 'Aktifkan izin mikrofon di pengaturan, lalu ketuk layar';
      case ErrorType.gpsOff:
        return 'Aktifkan GPS, lalu ketuk layar untuk mengulang';
      case ErrorType.noInternet:
        return 'Periksa koneksi, lalu ketuk layar untuk mengulang';
      case ErrorType.noSpeech:
        return 'Ketuk layar untuk mencoba lagi';
      case ErrorType.aiTimeout:
        return 'Ketuk layar untuk mencoba lagi.';
      case ErrorType.aiQuotaExceeded:
        return 'Coba lagi nanti, lalu ketuk layar.';
      case ErrorType.aiFailed:
        return 'Ketuk layar untuk mencoba lagi.';
      default:
        return 'Ketuk layar untuk bertanya lagi';
    }
  }

  /// Mengubah exception apa pun menjadi ErrorType.
  ErrorType classify(Object error) {
    if (error is AppException) return error.type;
    if (error is GeminiNoInternet) return ErrorType.noInternet;
    if (error is GeminiTimeout) return ErrorType.aiTimeout;
    if (error is GeminiQuotaExceeded) return ErrorType.aiQuotaExceeded;
    if (error is GeminiException) return ErrorType.aiFailed;
    if (error is SocketException || error is TimeoutException) {
      return ErrorType.noInternet;
    }
    return ErrorType.apiError;
  }
}
