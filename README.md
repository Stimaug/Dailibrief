# DailyBrief (Flutter)

Implementasi aplikasi DailyBrief sesuai SKPPL (Bab VI Perancangan Antarmuka), bertema putih dan simpel.

| Bab 6 | State (Tabel 4.23) | Implementasi |
|---|---|---|
| 6.1 Layar Pembuka | - | `screens/splash_screen.dart` |
| 6.2 Siap Digunakan | Idle | `HomeScreen` (`VoiceState.idle`) |
| 6.3 Mendengarkan | Listening | `HomeScreen` (`VoiceState.listening`) |
| 6.4 Memproses | Processing / Fetching Data | `HomeScreen` (`VoiceState.processing`) |
| 6.5 Berbicara / Hasil | Speaking | `HomeScreen` (`VoiceState.speaking`) + kartu hasil |
| 6.6 Terjadi Kesalahan | Error | `HomeScreen` (`VoiceState.error`) |

Kelas pendukung sesuai class diagram: `VoiceCommandController`, `SpeechService`, `TtsService`, `CommandService` (`CommandType`), `LocationService`, `WeatherService`, `ErrorHandler`, `ErrorType`.

Fitur Aksesibilitas, Riwayat, dan Bantuan tidak dipakai; seluruh sisa kodenya (pembungkus `Semantics`, dll.) sudah dihapus.

## Cara menjalankan di Android Studio

Folder `android/` di sini hanya berisi `AndroidManifest.xml` (izin RECORD_AUDIO, INTERNET, ACCESS_FINE_LOCATION) karena proyek Android lengkap harus dibuat oleh Flutter tool itu sendiri. Langkah paling aman:

1. Buat proyek Flutter kosong:
   ```
   flutter create --org com.dailybrief --project-name dailybrief dailybrief_app
   ```
2. Salin isi folder `lib/` dari sini ke dalam `dailybrief_app/lib/` (timpa `main.dart` yang ada).
3. Salin `pubspec.yaml` dari sini ke `dailybrief_app/pubspec.yaml` (timpa yang ada, lalu sesuaikan bagian `flutter:` assets jika Anda menambah aset sendiri).
4. Salin isi `<manifest>...</manifest>` dari `android/app/src/main/AndroidManifest.xml` di sini ke dalam file yang sama pada `dailybrief_app/android/app/src/main/AndroidManifest.xml` (gabungkan permission & `<queries>` ke manifest yang sudah ada, jangan menimpa seluruh file).
5. Set `minSdkVersion` ke minimal **23** di `dailybrief_app/android/app/build.gradle` (dibutuhkan oleh `speech_to_text` & `geolocator`).
6. Buat `env.json` dulu dari `env.example.json` dan isi `GEMINI_API_KEY` (lihat bagian "Integrasi Gemini" di bawah), lalu jalankan:
   ```
   cd dailybrief_app
   flutter pub get
   flutter run --dart-define-from-file=env.json
   ```
   Untuk Android Studio, tambahkan `--dart-define-from-file=env.json` lewat **Run > Edit Configurations > Additional run args**.
7. Buka di Android Studio via `File > Open` pada folder `dailybrief_app`.

## Integrasi Gemini (pertanyaan mendalam)

Fungsinya: ucapan di luar lima perintah inti, atau pertanyaan penjelasan, dijawab Gemini (2-3 kalimat, dibacakan TTS). Lima perintah inti (hari, tanggal, waktu, cuaca, lokasi) tetap lewat jalur lama tanpa memanggil Gemini.

### Menyiapkan API key

1. Buat key di [Google AI Studio](https://aistudio.google.com/app/apikey).
2. Salin `env.example.json` menjadi `env.json`:
   ```
   copy env.example.json env.json
   ```
3. Isi `GEMINI_API_KEY` di `env.json` dengan key Anda. Jangan commit `env.json`, dan jangan isi key asli di `env.example.json` (`env.json` sudah masuk `.gitignore`).

### Cara menjalankan

- CLI:
  ```
  flutter run --dart-define-from-file=env.json
  ```
- Android Studio: tambahkan `--dart-define-from-file=env.json` lewat **Run > Edit Configurations > Additional run args**.

Untuk build rilis, pakai pola yang sama, misalnya `flutter build apk --dart-define-from-file=env.json`.

### Catatan

- Model diatur di `lib/config/app_config.dart` (`AppConfig.geminiModel`, saat ini **`gemini-3.5-flash-lite`**), dengan timeout **10 detik per request** dan satu kali retry untuk HTTP 500/503.
- Batas tier gratis (request per menit/hari dan token per menit) berbeda per proyek dan dapat berubah; cek angka terbaru di Google AI Studio → **API limits**. Bila kuota habis (HTTP 429), aplikasi menyampaikan: "Maaf, kuota layanan AI sudah habis. Coba lagi nanti."
- Saat offline/tidak ada koneksi internet, permintaan Gemini gagal dan aplikasi menampilkan pesan kesalahan yang sesuai (mis. "Tidak ada koneksi internet").
- Teks pertanyaan pengguna dikirim ke layanan Google Gemini untuk diproses; konteks lokal yang disertakan hanya data yang sudah ada (tanggal/jam saat ini, lokasi pengguna kelurahan/kecamatan/kota, tempat terakhir yang ditanyakan, dan cuaca terakhir bila diambil < 30 menit lalu).

### Penanda pertanyaan penjelasan

Penanda yang mengarahkan ucapan ke Gemini: **kenapa, mengapa, jelaskan, apa itu, apa bedanya, ceritakan, artinya, sejarah**. Kata **"bagaimana"** atau **"apa"** saja tidak dijadikan penanda, sehingga "bagaimana cuaca besok di Medan" tetap menjadi perintah cuaca. Saat menunggu lebih dari 3 detik, aplikasi mengucapkan "Sebentar ya, saya carikan jawabannya."

### Contoh pertanyaan mendalam

- "kenapa hujan terjadi"
- "apa itu zona waktu"
- "apa bedanya cuaca dan iklim"
- "jelaskan siklus air"
- "ceritakan sejarah kota Batam"

## Catatan teknis

- **Lokasi & cuaca (tanpa API key)**: klaim "tanpa API key" berlaku untuk lokasi dan cuaca. Posisi dari GPS akurasi tinggi; alamat sampai jalan dari **OpenStreetMap Nominatim** (reverse geocoding zoom 18). Nama tempat/kota (mis. "Medan") dicari lewat Nominatim, cadangan **Open-Meteo Geocoding**. Data cuaca memakai BMKG/Open-Meteo. **Fitur Gemini membutuhkan API key** (`GEMINI_API_KEY` via `env.json`/dart-define).
- **Cuaca**: pertanyaan dibaca per tanggal dan per tempat.
  - Hari ini: kondisi saat ini dari **BMKG** (per kelurahan/desa dari lokasi GPS), cadangan Open-Meteo.
  - Besok sampai 3 hari: prakiraan harian BMKG (suhu min-maks, waktu hujan); bila tempat yang disebut hanya nama kota atau BMKG gagal, memakai **Open-Meteo**.
  - 4-15 hari ke depan dan masa lalu sampai 90 hari: **Open-Meteo** (suhu min-maks, peluang hujan).
  - Lebih jauh dari 15 hari (mis. "10 Desember" saat ini bulan Oktober): tidak ada prakiraan yang akurat, sehingga aplikasi mengatakannya terus terang dan memberi **rata-rata historis 5 tahun terakhir** (suhu dan persentase hari hujan) dari arsip Open-Meteo.
  - Sumber data selalu ditampilkan di kartu hasil (BMKG wajib; Open-Meteo CC BY 4.0).
- **Contoh pertanyaan cuaca**: "cuaca", "cuaca besok", "cuaca besok di Medan", "cuaca tanggal 10 Desember", "sepuluh desember di Medan", "tiga hari lagi", "hari Rabu", "apakah besok hujan di Batam", "cuaca lusa di sini".
- Contoh perintah lain: "lokasi saya", "jalan apa ini", "alamat saya", "lokasi Politeknik Negeri Batam", "hari apa besok", "tanggal 25 Desember hari apa".
- **Contoh pertanyaan mendalam (Gemini)**: "kenapa hujan terjadi", "apa itu zona waktu", "apa bedanya cuaca dan iklim", "jelaskan siklus air", "ceritakan sejarah kota Batam".
- **Bahasa**: locale suara & TTS diset ke `id_ID` / `id-ID`. Pastikan perangkat pengujian memiliki Google Text-to-Speech dan paket bahasa Indonesia terpasang, serta koneksi internet aktif untuk speech recognition & cuaca.
- **Firebase** (Analytics & Crashlytics pada SKPPL) belum dipasang karena membutuhkan `google-services.json` dari proyek Firebase tim.

## Struktur folder
```
lib/
  main.dart
  config/
    app_config.dart
  controllers/
    voice_command_controller.dart
  models/
    command_history_item.dart
    error_type.dart
  providers/
    accessibility_provider.dart
    history_provider.dart
  screens/
    accessibility_screen.dart
    help_screen.dart
    history_screen.dart
    home_screen.dart
    listening_screen.dart
    result_screen.dart
    splash_screen.dart
  services/
    accessibility_command_service.dart
    bmkg_service.dart
    command_service.dart
    error_handler.dart
    gemini_service.dart
    location_service.dart
    speech_service.dart
    tts_service.dart
    weather_service.dart
  theme/
    app_theme.dart
  widgets/
    brand.dart
```
