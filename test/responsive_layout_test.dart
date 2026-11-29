import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jadwal_ruangan/core/theme/app_theme.dart';
import 'package:jadwal_ruangan/core/utils/datetime_utils.dart';
import 'package:jadwal_ruangan/data/models/app_settings.dart';
import 'package:jadwal_ruangan/data/models/app_user.dart';
import 'package:jadwal_ruangan/data/models/booking.dart';
import 'package:jadwal_ruangan/data/models/facility.dart';
import 'package:jadwal_ruangan/data/models/room.dart';
import 'package:jadwal_ruangan/data/providers/badge_providers.dart';
import 'package:jadwal_ruangan/data/repositories/admin_repo.dart';
import 'package:jadwal_ruangan/data/repositories/auth_repo.dart';
import 'package:jadwal_ruangan/data/repositories/booking_repo.dart';
import 'package:jadwal_ruangan/data/repositories/room_repo.dart';
import 'package:jadwal_ruangan/data/repositories/schedule_repo.dart';
import 'package:jadwal_ruangan/features/auth/login_page.dart';
import 'package:jadwal_ruangan/features/booking/booking_form_page.dart';
import 'package:jadwal_ruangan/features/booking/my_bookings_page.dart';
import 'package:jadwal_ruangan/features/catalog/catalog_page.dart';
import 'package:jadwal_ruangan/features/room_detail/room_detail_page.dart';

/// Uji responsif G5.4 & G5.5 pada 6 ukuran layar + text scale 1,3x tanpa overflow.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  const testSizes = [
    Size(360, 640),
    Size(360, 800),
    Size(390, 844),
    Size(412, 915),
    Size(768, 1024),
    Size(1280, 800),
  ];

  const user = AppUser(
    uid: 'u1',
    nip: '199003032015031003',
    nama: 'Pemohon Contoh Satu',
    noHp: '081200000003',
    unitId: 'unit_mutasi',
    role: UserRole.pemohon,
    aktif: true,
  );

  const sampleRoom = Room(
    id: 'room_01',
    nama: 'Aula Majapahit',
    kode: 'AUL-01',
    lokasi: 'Gedung Utama, Lantai 2',
    lantai: 2,
    kapasitas: 100,
    deskripsi: 'Aula utama untuk rapat koordinasi dan sosialisasi kepegawaian.',
    aturan: 'Jaga kebersihan dan matikan perangkat elektronik setelah selesai.',
    fasilitasIds: ['fac_ac', 'fac_wifi'],
  );

  const facs = [
    Facility(id: 'fac_ac', nama: 'AC Sentral', ikon: 'ac'),
    Facility(id: 'fac_wifi', nama: 'Wi-Fi', ikon: 'wifi'),
  ];

  final sampleBookings = [
    Booking(
      id: 'b1',
      roomId: 'room_01',
      roomNama: 'Aula Majapahit',
      userId: 'u1',
      userNama: 'Pemohon Contoh Satu',
      unitId: 'unit_mutasi',
      unitNama: 'Pokja Mutasi',
      noHp: '081200000003',
      judul: 'Rapat Evaluasi Layanan Kepegawaian',
      deskripsi: 'Agenda bulanan.',
      jumlahPeserta: 25,
      kebutuhan: const ['Proyektor'],
      mulai: DateTimeUtils.fromWib(2026, 12, 15, 9, 0),
      selesai: DateTimeUtils.fromWib(2026, 12, 15, 11, 0),
      statusEnum: BookingStatus.menunggu,
    ),
  ];

  Widget wrapPage(Widget child, FakeFirebaseFirestore db, {double textScale = 1.0}) {
    return ProviderScope(
      overrides: [
        currentUserProvider.overrideWith((ref) => Stream.value(user)),
        activeRoomsProvider.overrideWith((ref) => Stream.value(const [sampleRoom])),
        roomDetailProvider('room_01')
            .overrideWith((ref) => Stream.value(sampleRoom)),
        roomScheduleProvider('room_01')
            .overrideWith((ref) => Stream.value(const [])),
        facilitiesProvider.overrideWith((ref) => Stream.value(facs)),
        todayScheduleProvider.overrideWith((ref) => Stream.value(const [])),
        appSettingsProvider
            .overrideWith((ref) => Stream.value(const AppSettings())),
        holidaysProvider.overrideWith((ref) => Stream.value(const [])),
        myBookingsProvider.overrideWith((ref) => Stream.value(sampleBookings)),
        unreadNotificationCountProvider.overrideWith((ref) => Stream.value(1)),
        scheduleRepoProvider
            .overrideWithValue(ScheduleRepository(firestore: db)),
      ],
      child: MaterialApp(
        theme: AppTheme.build(
          AppThemePalette.sejuk,
          Brightness.light,
          useGoogleFonts: false,
        ),
        builder: (ctx, w) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: w ?? const SizedBox.shrink(),
        ),
        home: child,
      ),
    );
  }

  testWidgets('Login, Katalog, Detail, Form & Permohonan Saya bebas overflow pada 6 ukuran + skala teks 1,3x',
      (tester) async {
    final db = FakeFirebaseFirestore();
    addTearDown(tester.view.resetPhysicalSize);

    final pages = <String, Widget>{
      'Login': const LoginPage(),
      'Katalog': const CatalogPage(),
      'Detail': const RoomDetailPage(roomId: 'room_01'),
      'Form': const BookingFormPage(roomId: 'room_01'),
      'PermohonanSaya': const MyBookingsPage(),
    };

    for (final size in testSizes) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      for (final entry in pages.entries) {
        await tester.pumpWidget(
          wrapPage(entry.value, db, textScale: size.width <= 390 ? 1.3 : 1.0),
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Overflow/error pada ${entry.key} ukuran $size',
        );
      }
    }
  });
}
