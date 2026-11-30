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
6. Jalankan:
   ```
   cd dailybrief_app
   flutter pub get
   flutter run
   ```
7. Buka di Android Studio via `File > Open` pada folder `dailybrief_app`.

## Integrasi Gemini

Fitur "tanya Gemini" dipakai untuk pertanyaan penjelasan di luar lima perintah inti (hari, tanggal, waktu, cuaca, lokasi). Kelima perintah inti tetap dijalankan seperti sebelumnya tanpa memanggil Gemini.

### Menyiapkan API key

1. Salin berkas contoh di root repo:
   ```
   copy env.example.json env.json
   ```
2. Isi `env.json` dengan API key dari [Google AI Studio](https://aistudio.google.com/app/apikey):
   ```json
   { "GEMINI_API_KEY": "API_KEY_ANDA" }
   ```
3. Jalankan dari root repo dengan:
   ```
   flutter run --dart-define-from-file=env.json
   ```
   Tanpa berkas, bisa juga:
   ```
   flutter run --dart-define=GEMINI_API_KEY=API_KEY_ANDA
   ```
Untuk build rilis, pakai pola yang sama, misalnya:
   ```
   flutter build apk --dart-define-from-file=env.json
   ```

`env.json` sudah masuk `.gitignore` dan **tidak boleh di-commit**. `env.example.json` hanya berisi placeholder. Tanpa API key, aplikasi tetap berjalan, tetapi pertanyaan AI akan gagal dan menampilkan pesan kesalahan AI. Sebaiknya key juga dibatasi (API key restrictions) di Google Cloud.

### Model dan request

- Model: **`gemini-3.5-flash-lite`**, diatur di `AppConfig.geminiModel` (`lib/config/app_config.dart`).
- Endpoint: REST `v1beta/models/{model}:generateContent` dengan header `x-goog-api-key`.
- `maxOutputTokens: 400`, timeout **10 detik per request**, dan satu kali retry untuk HTTP 500/503 (jadi waktu tunggu maksimal sekitar 20 detik).
- Jawaban dibersihkan dari markdown dan dibatasi 2-3 kalimat agar enak dibacakan TTS.

### Contoh pertanyaan

- "kenapa hujan terjadi"
- "apa itu zona waktu"
- "apa bedanya cuaca dan iklim"
- "jelaskan siklus air"
- "ceritakan sejarah kota Batam"
- "artinya apa?"

Penanda yang mengarahkan ucapan ke Gemini: **kenapa, mengapa, jelaskan, apa itu, apa bedanya, ceritakan, artinya, sejarah**. Kata **"bagaimana"** atau **"apa"** saja tidak dijadikan penanda, sehingga "bagaimana cuaca besok di Medan" tetap menjadi perintah cuaca.

Konteks yang dikirim bersama pertanyaan berasal dari data yang sudah ada: tanggal/jam saat ini, lokasi pengguna (kelurahan/kecamatan/kota dari GPS), tempat terakhir yang ditanyakan, dan cuaca terakhir bila diambil kurang dari 30 menit lalu. Tidak ada request jaringan tambahan hanya untuk menyusun konteks.

Saat menunggu lebih dari 3 detik, aplikasi mengucapkan "Sebentar ya, saya carikan jawabannya." Jawaban tampil di kartu hasil dengan label kecil **"Dijawab oleh Gemini"**; teks yang tampil sama persis dengan yang dibacakan TTS, dan kartunya bisa di-scroll untuk jawaban panjang.

### Batasan tier gratis

- Kuota (request per menit/hari dan token per menit) berbeda per proyek serta dapat berubah; cek angka terbaru di Google AI Studio → **API limits**.
- Bila kuota habis (HTTP 429), aplikasi menyampaikan: "Maaf, kuota layanan AI sudah habis. Coba lagi nanti."
- Model tertentu mungkin tidak tersedia pada tier gratis; HTTP 404 ditampilkan sebagai kesalahan "Model Gemini tidak ditemukan".
- Tetap pantau pemakaian dan jangan menaruh API key di source control.

## Catatan teknis

- **Lokasi (100% gratis, tanpa API key)**: posisi dari GPS akurasi tinggi; alamat sampai jalan dari **OpenStreetMap Nominatim** (reverse geocoding zoom 18). Nama tempat/kota (mis. "Medan") dicari lewat Nominatim, cadangan **Open-Meteo Geocoding**. Google Maps sudah dihapus.
- **Cuaca**: pertanyaan dibaca per tanggal dan per tempat.
  - Hari ini: kondisi saat ini dari **BMKG** (per kelurahan/desa dari lokasi GPS), cadangan Open-Meteo.
  - Besok sampai 3 hari: prakiraan harian BMKG (suhu min-maks, waktu hujan); bila tempat yang disebut hanya nama kota atau BMKG gagal, memakai **Open-Meteo**.
  - 4-15 hari ke depan dan masa lalu sampai 90 hari: **Open-Meteo** (suhu min-maks, peluang hujan).
  - Lebih jauh dari 15 hari (mis. "10 Desember" saat ini bulan Oktober): tidak ada prakiraan yang akurat, sehingga aplikasi mengatakannya terus terang dan memberi **rata-rata historis 5 tahun terakhir** (suhu dan persentase hari hujan) dari arsip Open-Meteo.
  - Sumber data selalu ditampilkan di kartu hasil (BMKG wajib; Open-Meteo CC BY 4.0).
- **Contoh pertanyaan cuaca**: "cuaca", "cuaca besok", "cuaca besok di Medan", "cuaca tanggal 10 Desember", "sepuluh desember di Medan", "tiga hari lagi", "hari Rabu", "apakah besok hujan di Batam", "cuaca lusa di sini".
- Contoh perintah lain: "lokasi saya", "jalan apa ini", "alamat saya", "lokasi Politeknik Negeri Batam", "hari apa besok", "tanggal 25 Desember hari apa".
- **Bahasa**: locale suara & TTS diset ke `id_ID` / `id-ID`. Pastikan perangkat pengujian memiliki Google Text-to-Speech dan paket bahasa Indonesia terpasang, serta koneksi internet aktif untuk speech recognition & cuaca.
- **Firebase** (Analytics & Crashlytics pada SKPPL) belum dipasang karena membutuhkan `google-services.json` dari proyek Firebase tim.

## Struktur folder
```
lib/
  main.dart
  config/app_config.dart
  theme/app_theme.dart
  widgets/brand.dart
  controllers/voice_command_controller.dart
  models/error_type.dart
  services/{speech,tts,command,weather,bmkg,location,gemini}.dart
  services/error_handler.dart
  screens/{splash,home}_screen.dart
```
