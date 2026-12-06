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
        nama: 'Aula',
        kode: 'AUL-01',
        lokasi: 'Lt. 2',
        lantai: 2,
        kapasitas: 100,
      ),
      Room(
        id: 'room_02',
        nama: 'Ruang Rapat 1',
        kode: 'RR-01',
        lokasi: 'Lt. 1',
        lantai: 1,
        kapasitas: 30,
      ),
      Room(
        id: 'room_03',
        nama: 'Ruang Rapat 2',
        kode: 'RR-02',
        lokasi: 'Lt. 1',
        lantai: 1,
        kapasitas: 24,
      ),
      Room(
        id: 'room_04',
        nama: 'Ruang DWP',
        kode: 'DWP-01',
        lokasi: 'Lt. 1',
        lantai: 1,
        kapasitas: 20,
      ),
      Room(
        id: 'room_05',
        nama: 'Ruang Diskusi',
        kode: 'RD-01',
        lokasi: 'Lt. 1',
        lantai: 1,
        kapasitas: 12,
      ),
      Room(
        id: 'room_06',
        nama: 'Ruang Rapat 3',
        kode: 'RR-03',
        lokasi: 'Lt. 2',
        lantai: 2,
        kapasitas: 24,
      ),
    ];

    testWidgets(
        'menampilkan tata letak 3 kartu sedang berlangsung, selanjutnya, ruangan kosong, & footer INFO pada 1920x1080 dan 1280x720',
        (tester) async {
      final fakeNow = DateTimeUtils.fromWib(2026, 11, 28, 10, 52);
      final slots = [
        ScheduleSlot(
          id: 's1',
          bookingId: 's1',
          roomId: 'room_01',
          roomNama: 'Aula',
          judul: 'Rapat Koordinasi Pokja Mutasi',
          unitNama: 'Pokja Mutasi',
          mulai: DateTimeUtils.fromWib(2026, 11, 28, 9, 0),
          selesai: DateTimeUtils.fromWib(2026, 11, 28, 12, 0),
          statusEnum: ScheduleStatus.disetujui,
        ),
        ScheduleSlot(
          id: 's2',
          bookingId: 's2',
          roomId: 'room_02',
          roomNama: 'Ruang Rapat 1',
          judul: 'Rapat Pengurus DWP',
          unitNama: 'Dharma Wanita Persatuan',
          mulai: DateTimeUtils.fromWib(2026, 11, 28, 10, 0),
          selesai: DateTimeUtils.fromWib(2026, 11, 28, 11, 30),
          statusEnum: ScheduleStatus.disetujui,
        ),
        ScheduleSlot(
          id: 's3',
          bookingId: 's3',
          roomId: 'room_03',
          roomNama: 'Ruang Rapat 2',
          judul: 'Pembahasan Anggaran Subbag Umum',
          unitNama: 'Subbag Umum',
          mulai: DateTimeUtils.fromWib(2026, 11, 28, 10, 30),
          selesai: DateTimeUtils.fromWib(2026, 11, 28, 12, 0),
          statusEnum: ScheduleStatus.disetujui,
        ),
        ScheduleSlot(
          id: 's4',
          bookingId: 's4',
          roomId: 'room_03',
          roomNama: 'Ruang Rapat 2',
          judul: 'Sosialisasi Korpri',
          unitNama: 'Korpri',
          mulai: DateTimeUtils.fromWib(2026, 11, 28, 13, 0),
          selesai: DateTimeUtils.fromWib(2026, 11, 28, 14, 0),
          statusEnum: ScheduleStatus.disetujui,
        ),
        ScheduleSlot(
          id: 's5',
          bookingId: 's5',
          roomId: 'room_01',
          roomNama: 'Aula',
          judul: 'Pelatihan Kearsipan',
          unitNama: 'Subbag Umum',
          mulai: DateTimeUtils.fromWib(2026, 11, 28, 14, 0),
          selesai: DateTimeUtils.fromWib(2026, 11, 28, 15, 30),
          statusEnum: ScheduleStatus.disetujui,
        ),
        ScheduleSlot(
          id: 's6',
          bookingId: 's6',
          roomId: 'room_04',
          roomNama: 'Ruang DWP',
          judul: 'Pertemuan Rutin DWP',
          unitNama: 'DWP',
          mulai: DateTimeUtils.fromWib(2026, 11, 28, 15, 30),
          selesai: DateTimeUtils.fromWib(2026, 11, 28, 16, 30),
          statusEnum: ScheduleStatus.disetujui,
        ),
      ];

      for (final size in const [Size(1920, 1080), Size(1280, 720)]) {
        tester.view.physicalSize = size;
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
              home: BoardPage(),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('KANTOR REGIONAL II BKN SURABAYA'), findsOneWidget);
        expect(find.text('Jadwal Pemakaian Ruangan'), findsOneWidget);
        expect(find.text('10.52'), findsOneWidget);
        expect(find.text('WIB'), findsOneWidget);
        expect(find.text('Sabtu, 28 November 2026'), findsOneWidget);
        expect(find.text('SEDANG BERLANGSUNG'), findsOneWidget);
        expect(find.text('3 kegiatan'), findsOneWidget);
        expect(find.text('RUANGAN'), findsNWidgets(3));
        expect(find.text('Rapat Koordinasi Pokja Mutasi'), findsOneWidget);
        expect(find.text('sisa 1 jam 8 menit'), findsNWidgets(2));
        expect(find.text('sisa 38 menit'), findsOneWidget);
        expect(find.text('SELANJUTNYA HARI INI'), findsOneWidget);
        expect(find.text('Sosialisasi Korpri'), findsOneWidget);
        expect(find.text('RUANGAN KOSONG SAAT INI'), findsOneWidget);
        expect(find.text('Ruang Diskusi'), findsOneWidget);
        expect(find.text('Ruang Rapat 3'), findsOneWidget);
        expect(find.text('INFO'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('mendukung mode gelap via parameter URL tanpa overflow',
        (tester) async {
      final fakeNow = DateTimeUtils.fromWib(2026, 12, 10, 10, 0);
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
                .overrideWith((ref) => Stream.value(const [])),
          ],
          child: const MaterialApp(
            home: BoardPage(temaParam: 'biru', modeParam: 'gelap'),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('SEDANG BERLANGSUNG'), findsOneWidget);
      expect(find.text('0 kegiatan'), findsOneWidget);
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
      expect(find.text('SEDANG BERLANGSUNG'), findsNothing);
    });
  });
}
