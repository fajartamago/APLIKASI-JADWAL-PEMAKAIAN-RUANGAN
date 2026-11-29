import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jadwal_ruangan/core/theme/theme_controller.dart';
import 'package:jadwal_ruangan/core/utils/datetime_utils.dart';
import 'package:jadwal_ruangan/data/models/app_settings.dart';
import 'package:jadwal_ruangan/data/models/room.dart';
import 'package:jadwal_ruangan/data/models/schedule_slot.dart';
import 'package:jadwal_ruangan/data/repositories/admin_repo.dart';
import 'package:jadwal_ruangan/data/repositories/room_repo.dart';
import 'package:jadwal_ruangan/data/repositories/schedule_repo.dart';
import 'package:jadwal_ruangan/features/board/board_page.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  group('BoardPage TV /papan (FASE 7, G4 & Aturan R8)', () {
    const rooms = [
      Room(
        id: 'room_01',
        nama: 'Aula Majapahit',
        kode: 'AUL-01',
        lokasi: 'Lt. 2',
        lantai: 2,
        kapasitas: 100,
      ),
      Room(
        id: 'room_02',
        nama: 'Ruang Rapat Brawijaya',
        kode: 'RR-01',
        lokasi: 'Lt. 1',
        lantai: 1,
        kapasitas: 30,
      ),
    ];

    testWidgets(
        'menampilkan kegiatan sedang berlangsung, selanjutnya, ruangan kosong, tanpa kontak pada TV 1920x1080',
        (tester) async {
      final fakeNow = DateTimeUtils.fromWib(2026, 12, 10, 10, 0);
      final slots = [
        ScheduleSlot(
          id: 's1',
          bookingId: 's1',
          roomId: 'room_01',
          roomNama: 'Aula Majapahit',
          judul: 'Sosialisasi Manajemen ASN',
          unitNama: 'Pokja Pengembangan',
          mulai: DateTimeUtils.fromWib(2026, 12, 10, 9, 0),
          selesai: DateTimeUtils.fromWib(2026, 12, 10, 11, 0),
          statusEnum: ScheduleStatus.disetujui,
        ),
        ScheduleSlot(
          id: 's2',
          bookingId: 's2',
          roomId: 'room_02',
          roomNama: 'Ruang Rapat Brawijaya',
          judul: 'Rapat Sore Mutasi',
          unitNama: 'Pokja Mutasi',
          mulai: DateTimeUtils.fromWib(2026, 12, 10, 13, 0),
          selesai: DateTimeUtils.fromWib(2026, 12, 10, 15, 0),
          statusEnum: ScheduleStatus.disetujui,
        ),
      ];

      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            boardClockProvider.overrideWithValue(() => fakeNow),
            useGoogleFontsProvider.overrideWithValue(false),
            appSettingsProvider
                .overrideWith((ref) => Stream.value(const AppSettings())),
            activeRoomsProvider.overrideWith((ref) => Stream.value(rooms)),
            todayApprovedScheduleProvider
                .overrideWith((ref) => Stream.value(slots)),
          ],
          child: const MaterialApp(
            home: BoardPage(temaParam: 'biru', modeParam: 'gelap'),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('KANTOR REGIONAL II BKN SURABAYA'), findsOneWidget);
      expect(find.text('SEDANG BERLANGSUNG (1)'), findsOneWidget);
      expect(find.text('Sosialisasi Manajemen ASN'), findsOneWidget);
      expect(find.text('SELANJUTNYA HARI INI'), findsOneWidget);
      expect(find.text('Rapat Sore Mutasi'), findsOneWidget);
      // Room 2 sedang kosong saat pukul 10.00 WIB
      expect(find.text('RUANGAN KOSONG SAAT INI (1)'), findsOneWidget);
      expect(find.text('Ruang Rapat Brawijaya'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('di luar tvJamAktif menampilkan layar standby jam gelap saja',
        (tester) async {
      final afterHours = DateTimeUtils.fromWib(2026, 12, 10, 20, 15);
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            boardClockProvider.overrideWithValue(() => afterHours),
            useGoogleFontsProvider.overrideWithValue(false),
            appSettingsProvider
                .overrideWith((ref) => Stream.value(const AppSettings())),
            activeRoomsProvider.overrideWith((ref) => Stream.value(rooms)),
            todayApprovedScheduleProvider
                .overrideWith((ref) => Stream.value(const [])),
          ],
          child: const MaterialApp(home: BoardPage()),
        ),
      );
      await tester.pump();

      expect(find.text('20:15:00'), findsOneWidget);
      expect(find.text('SEDANG BERLANGSUNG (0)'), findsNothing);
    });
  });
}
