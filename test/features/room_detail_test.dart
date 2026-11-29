import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jadwal_ruangan/core/theme/app_theme.dart';
import 'package:jadwal_ruangan/core/utils/datetime_utils.dart';
import 'package:jadwal_ruangan/data/models/room.dart';
import 'package:jadwal_ruangan/data/models/schedule_slot.dart';
import 'package:jadwal_ruangan/features/room_detail/schedule_calendar.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  group('RoomScheduleCalendar (FASE 4 & Aturan R2)', () {
    const room = Room(
      id: 'room_01',
      nama: 'Aula Majapahit',
      kode: 'AUL-01',
      lokasi: 'Gedung Utama Lt. 2',
      lantai: 2,
      kapasitas: 100,
      jamBuka: '08:00',
      jamTutup: '12:00',
    );

    testWidgets(
        'slot disetujui tampil merah dan tidak bisa dipilih; slot kosong bisa dipilih',
        (tester) async {
      final targetDay = DateTimeUtils.fromWib(2026, 12, 10, 0, 0);
      final slots = [
        ScheduleSlot(
          id: 'b1',
          bookingId: 'b1',
          roomId: 'room_01',
          roomNama: 'Aula Majapahit',
          judul: 'Rapat Pimpinan Terkunci',
          unitNama: 'Subbag Umum',
          mulai: DateTimeUtils.fromWib(2026, 12, 10, 9, 0),
          selesai: DateTimeUtils.fromWib(2026, 12, 10, 10, 0),
          statusEnum: ScheduleStatus.disetujui,
        ),
      ];

      DateTime? tappedStart;
      DateTime? tappedEnd;

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(
            AppThemePalette.sejuk,
            Brightness.light,
            useGoogleFonts: false,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: RoomScheduleCalendar(
                room: room,
                slots: slots,
                selectedDay: targetDay,
                onSelectedDayChanged: (_) {},
                onEmptySlotTapped: (s, e) {
                  tappedStart = s;
                  tappedEnd = e;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Slot disetujui tampil
      expect(find.text('Rapat Pimpinan Terkunci'), findsOneWidget);

      // Mengetuk blok disetujui TIDAK memanggil onEmptySlotTapped (Aturan R2)
      await tester.tap(find.text('Rapat Pimpinan Terkunci'));
      await tester.pumpAndSettle();
      expect(tappedStart, isNull);

      // Mengetuk slot kosong pertama (08.00–09.00) memanggil onEmptySlotTapped
      await tester.tap(find.text('Tersedia').first);
      await tester.pumpAndSettle();
      expect(tappedStart, DateTimeUtils.fromWib(2026, 12, 10, 8, 0));
      expect(tappedEnd, DateTimeUtils.fromWib(2026, 12, 10, 9, 0));

      // Berpindah ke tab Agenda dan Minggu tanpa error/overflow
      await tester.tap(find.text('Agenda'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Minggu'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
