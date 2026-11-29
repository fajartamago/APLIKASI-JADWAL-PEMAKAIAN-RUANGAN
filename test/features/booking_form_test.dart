import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jadwal_ruangan/core/theme/app_theme.dart';
import 'package:jadwal_ruangan/core/utils/datetime_utils.dart';
import 'package:jadwal_ruangan/data/models/app_settings.dart';
import 'package:jadwal_ruangan/data/models/app_user.dart';
import 'package:jadwal_ruangan/data/models/room.dart';
import 'package:jadwal_ruangan/data/repositories/admin_repo.dart';
import 'package:jadwal_ruangan/data/repositories/auth_repo.dart';
import 'package:jadwal_ruangan/data/repositories/booking_repo.dart';
import 'package:jadwal_ruangan/data/repositories/room_repo.dart';
import 'package:jadwal_ruangan/data/repositories/schedule_repo.dart';
import 'package:jadwal_ruangan/features/booking/booking_form_page.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  group('BookingFormPage (banner bentrok & responsif 3 langkah / 1 halaman)', () {
    const room = Room(
      id: 'room_01',
      nama: 'Aula Majapahit',
      kode: 'AUL-01',
      lokasi: 'Gedung Utama Lt. 2',
      lantai: 2,
      kapasitas: 80,
      jamBuka: '07:30',
      jamTutup: '16:00',
    );

    const user = AppUser(
      uid: 'u1',
      nip: '1990',
      nama: 'Pemohon Contoh',
      noHp: '081200000001',
      unitId: 'unit_mutasi',
      role: UserRole.pemohon,
      aktif: true,
    );

    testWidgets(
        'menampilkan banner merah bentrok dan menonaktifkan tombol Lanjut bila slot sudah disetujui',
        (tester) async {
      final db = FakeFirebaseFirestore();
      final futureWib =
          DateTimeUtils.toWib(DateTime.now().add(const Duration(days: 5)));
      final start = DateTimeUtils.fromWib(
        futureWib.year,
        futureWib.month,
        futureWib.day,
        9,
        0,
      );
      final end = DateTimeUtils.fromWib(
        futureWib.year,
        futureWib.month,
        futureWib.day,
        11,
        0,
      );

      await db.collection('schedule').doc('locked_1').set({
        'bookingId': 'locked_1',
        'roomId': 'room_01',
        'roomNama': 'Aula Majapahit',
        'judul': 'Rapat Pimpinan Wilayah',
        'unitNama': 'Subbag Umum',
        'mulai': start,
        'selesai': end,
        'status': 'disetujui',
      });

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWith((ref) => Stream.value(user)),
            roomDetailProvider('room_01')
                .overrideWith((ref) => Stream.value(room)),
            appSettingsProvider
                .overrideWith((ref) => Stream.value(const AppSettings())),
            holidaysProvider.overrideWith((ref) => Stream.value(const [])),
            myBookingsProvider.overrideWith((ref) => Stream.value(const [])),
            scheduleRepoProvider
                .overrideWithValue(ScheduleRepository(firestore: db)),
          ],
          child: MaterialApp(
            theme: AppTheme.build(
              AppThemePalette.sejuk,
              Brightness.light,
              useGoogleFonts: false,
            ),
            home: BookingFormPage(
              roomId: 'room_01',
              initialStart: start,
              initialEnd: end,
            ),
          ),
        ),
      );

      // Tunggu debounce 400 ms + query Firestore
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Bentrok dengan Rapat Pimpinan Wilayah'),
        findsOneWidget,
      );

      // Tombol Lanjut harus nonaktif saat bentrok
      final nextBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Lanjut'),
      );
      expect(nextBtn.onPressed, isNull);
      expect(tester.takeException(), isNull);
    });
  });
}
