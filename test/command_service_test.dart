import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:dailybrief/models/error_type.dart';
import 'package:dailybrief/services/command_service.dart';
import 'package:dailybrief/services/gemini_service.dart';
import 'package:dailybrief/services/location_service.dart';
import 'package:dailybrief/services/weather_service.dart';

class FakeGemini extends GeminiService {
  FakeGemini({this.error}) : super(apiKey: 'test-key');

  final Object? error;

  int jumlahPanggilan = 0;
  String? pertanyaanTerakhir;
  String? konteksTerakhir;

  @override
  Future<String> ask(String pertanyaan, {String? konteks}) async {
    jumlahPanggilan++;
    pertanyaanTerakhir = pertanyaan;
    konteksTerakhir = konteks;
    if (error != null) throw error!;
    return 'Langit biru karena cahaya dibiasakan atmosfer.';
  }
}

class FakeLocationService extends LocationService {
  FakeLocationService({this.throwOnFind});

  final Object? throwOnFind;

  @override
  Future<LocationResult> getCurrentLocation() async {
    return LocationResult(
      -6.9,
      112.0,
      const AddressDetail(
        road: 'Jalan Merdeka',
        houseNumber: '12',
        kelurahan: 'Kelurahan Sukamaju',
        kecamatan: 'Kecamatan Medan Baru',
        kotaRaw: 'Medan',
        provinsi: 'Sumatera Utara',
      ),
    );
  }

  @override
  Future<PlaceResult> findPlace(String query) async {
    if (throwOnFind != null) throw throwOnFind!;
    return PlaceResult(
      -6.8,
      112.1,
      AddressDetail(
        road: 'Jalan Pahang',
        kelurahan: 'Kelurahan Gajah Mada',
        kotaRaw: query,
      ),
      name: query,
    );
  }
}

class FakeWeatherService extends WeatherService {
  @override
  Future<WeatherResult> getCurrentWeather({
    required double latitude,
    required double longitude,
  }) async {
    return WeatherResult('Cerah', 30);
  }

  @override
  Future<WeatherResult> getDailyWeather({
    required double latitude,
    required double longitude,
    required DateTime date,
    bool archive = false,
  }) async {
    return WeatherResult('Cerah', 31);
  }

  @override
  Future<WeatherResult> getClimatology({
    required double latitude,
    required double longitude,
    required DateTime date,
    int years = 5,
  }) async {
    return WeatherResult('Cerah', 32);
  }
}

CommandService buildService({
  required FakeGemini gemini,
  DateTime Function()? now,
  FakeLocationService? locationService,
}) {
  return CommandService(
    geminiService: gemini,
    locationService: locationService ?? FakeLocationService(),
    weatherService: FakeWeatherService(),
    now: now,
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  test('perintah inti hari tetap ditangani tanpa Gemini', () async {
    final gemini = FakeGemini();
    final service = buildService(gemini: gemini);

    final result = await service.process('hari ini hari apa');

    expect(result.type, CommandType.hari);
    expect(result.isError, isFalse);
    expect(gemini.jumlahPanggilan, 0);
  });

  test('ucapan di luar perintah inti dikirim ke Gemini dengan konteks lokal',
      () async {
    final gemini = FakeGemini();
    final service = buildService(gemini: gemini);

    final result = await service.process('jelaskan kenapa langit biru');

    expect(result.type, CommandType.askAI);
    expect(result.spokenText, 'Langit biru karena cahaya dibiasakan atmosfer.');
    expect(gemini.jumlahPanggilan, 1);
    expect(gemini.pertanyaanTerakhir, contains('langit biru'));
    expect(gemini.konteksTerakhir, contains('Tanggal dan jam saat ini'));
  });

  test('kegagalan Gemini menghasilkan ErrorType yang sesuai', () async {
    final gemini = FakeGemini(error: const GeminiTimeout());
    final service = buildService(gemini: gemini);

    final result = await service.process('jelaskan sesuatu');

    expect(result.isError, isTrue);
    expect(result.errorType, ErrorType.aiTimeout);
    expect(gemini.jumlahPanggilan, 1);
  });

  test('penanda penjelasan dirutekan ke Gemini', () async {
    for (final ucapan in <String>[
      'kenapa hujan terjadi',
      'apa itu zona waktu',
      'kenapa siang lebih panas',
    ]) {
      final gemini = FakeGemini();
      final result = await buildService(gemini: gemini).process(ucapan);

      expect(result.type, CommandType.askAI, reason: ucapan);
      expect(gemini.jumlahPanggilan, 1, reason: ucapan);
    }
  });

  test('perintah inti tidak kalah oleh routing penjelasan', () async {
    final pasangan = <MapEntry<String, CommandType>>[
      MapEntry('cuaca besok', CommandType.cuaca),
      MapEntry('hari ini hari apa', CommandType.hari),
      MapEntry('bagaimana cuaca besok di Medan', CommandType.cuaca),
    ];

    for (final pasangan in pasangan) {
      final gemini = FakeGemini();
      final result = await buildService(gemini: gemini).process(pasangan.key);

      expect(result.type, pasangan.value, reason: pasangan.key);
      expect(gemini.jumlahPanggilan, 0, reason: pasangan.key);
    }
  });

  test('konteks memisahkan lokasi GPS dari tempat yang ditanyakan', () async {
    final gemini = FakeGemini();
    final service = buildService(gemini: gemini);

    await service.process('cuaca besok di Medan');
    await service.process('lokasi saya');
    await service.process('jelaskan cuaca di tempat itu');

    final konteks = gemini.konteksTerakhir ?? '';
    expect(konteks, contains('Lokasi pengguna:'));
    expect(konteks, contains('Kelurahan Sukamaju'));
    expect(konteks, contains('Kecamatan Medan Baru'));
    expect(konteks, contains('Medan'));
    expect(konteks, isNot(contains('Jalan Merdeka')));
    expect(konteks, isNot(contains('12')));
    expect(konteks, contains('Tempat yang terakhir ditanyakan:'));
    expect(konteks, contains('Jalan Pahang'));
  });

  test('konteks cuaca memuat jam pengambilan dan kedaluwarsa setelah 30 menit',
      () async {
    var sekarang = DateTime(2026, 11, 30, 10, 0);
    final gemini = FakeGemini();
    final service = buildService(gemini: gemini, now: () => sekarang);

    await service.process('cuaca besok');
    await service.process('jelaskan cuacanya');

    expect(gemini.konteksTerakhir, contains('diambil pukul 10:00'));

    sekarang = sekarang.add(const Duration(minutes: 31));
    await service.process('jelaskan cuacanya lagi');

    expect(gemini.konteksTerakhir, isNot(contains('Cuaca terakhir')));
  });

  test('hanya jalur Gemini yang memberi tahu controller saat mulai menunggu',
      () async {
    var dipanggil = 0;
    final gemini = FakeGemini();
    final service = CommandService(
      geminiService: gemini,
      locationService: FakeLocationService(),
      weatherService: FakeWeatherService(),
      onAiWaitStarted: () => dipanggil++,
    );

    await service.process('hari ini hari apa');
    expect(dipanggil, 0);

    await service.process('kenapa hujan terjadi');
    expect(dipanggil, 1);
  });

  test('rute ke Politeknik Negeri Batam menghasilkan CommandType.rute', () async {
    final gemini = FakeGemini();
    final service = buildService(gemini: gemini);

    final result = await service.process('rute ke Politeknik Negeri Batam');

    expect(result.type, CommandType.rute);
    expect(result.isError, isFalse);
    expect(gemini.jumlahPanggilan, 0);
    expect(result.spokenText,
        'Membuka Google Maps untuk rute ke Politeknik Negeri Batam.');
    expect(result.displayValue, 'Politeknik Negeri Batam');
  });

  test('lokasi Politeknik Negeri Batam tetap CommandType.lokasi', () async {
    final gemini = FakeGemini();
    final service = buildService(gemini: gemini);

    final result = await service.process('lokasi Politeknik Negeri Batam');

    expect(result.type, CommandType.lokasi);
    expect(result.isError, isFalse);
    expect(gemini.jumlahPanggilan, 0);
  });

  test('navigasi ke bandara jalan kaki menghasilkan mode walking', () async {
    final gemini = FakeGemini();
    final service = buildService(gemini: gemini);

    final result = await service.process('navigasi ke bandara jalan kaki');

    expect(result.type, CommandType.rute);
    expect(result.isError, isFalse);
    expect(result.launchUri, isNotNull);
    expect(result.launchUri!.queryParameters['travelmode'], 'walking');
    expect(result.launchUri!.queryParameters['api'], '1');
    expect(result.launchUri!.queryParameters['dir_action'], 'navigate');
  });

  test('tempat rute tidak ditemukan menghasilkan error ramah', () async {
    final gemini = FakeGemini();
    final service = buildService(
      gemini: gemini,
      locationService: FakeLocationService(
        throwOnFind: AppException(ErrorType.apiError),
      ),
    );

    final result = await service.process('rute ke tempat tidak ada');

    expect(result.type, CommandType.rute);
    expect(result.isError, isTrue);
    expect(result.errorType, ErrorType.apiError);
    expect(result.spokenText.toLowerCase(), contains('tidak bisa menemukan'));
    expect(gemini.jumlahPanggilan, 0);
  });

  test('URL rute yang dihasilkan benar', () async {
    final gemini = FakeGemini();
    final service = buildService(gemini: gemini);

    final result = await service.process('rute ke Politeknik Negeri Batam');

    expect(result.launchUri, isNotNull);
    final uri = result.launchUri!;
    expect(uri.scheme, 'https');
    expect(uri.host, 'www.google.com');
    expect(uri.path, '/maps/dir/');
    expect(uri.queryParameters['api'], '1');
    expect(uri.queryParameters['destination'], '-6.8,112.1');
    expect(uri.queryParameters['travelmode'], 'driving');
    expect(uri.queryParameters['dir_action'], 'navigate');
  });
}
