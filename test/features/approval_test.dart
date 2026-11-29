import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jadwal_ruangan/core/theme/app_theme.dart';
import 'package:jadwal_ruangan/core/utils/datetime_utils.dart';
import 'package:jadwal_ruangan/data/models/booking.dart';
import 'package:jadwal_ruangan/data/providers/badge_providers.dart';
import 'package:jadwal_ruangan/data/repositories/booking_repo.dart';
import 'package:jadwal_ruangan/data/repositories/room_repo.dart';
import 'package:jadwal_ruangan/data/repositories/schedule_repo.dart';
import 'package:jadwal_ruangan/features/approval/approval_detail_panel.dart';
import 'package:jadwal_ruangan/features/approval/approval_queue_page.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  group('ApprovalQueuePage (FASE 6 master-detail & penanda bentrok)', () {
    final sampleQueue = [
      Booking(
        id: 'b1',
        roomId: 'room_01',
        roomNama: 'Aula Majapahit',
        userId: 'u1',
        userNama: 'Pemohon Satu',
        unitId: 'unit_mutasi',
        unitNama: 'Pokja Mutasi',
        noHp: '081200000003',
        judul: 'Rapat Koordinasi Kepegawaian',
        deskripsi: 'Evaluasi layanan.',
        jumlahPeserta: 30,
        kebutuhan: const ['Proyektor'],
        mulai: DateTimeUtils.fromWib(2026, 12, 15, 9, 0),
        selesai: DateTimeUtils.fromWib(2026, 12, 15, 11, 0),
        statusEnum: BookingStatus.menunggu,
        flagBentrok: false,
      ),
      Booking(
        id: 'b2',
        roomId: 'room_01',
        roomNama: 'Aula Majapahit',
        userId: 'u2',
        userNama: 'Pemohon Dua',
        unitId: 'unit_dwp',
        unitNama: 'DWP',
        noHp: '081200000004',
        judul: 'Pertemuan Pengurus DWP',
        deskripsi: 'Koordinasi acara.',
        jumlahPeserta: 25,
        kebutuhan: const [],
        mulai: DateTimeUtils.fromWib(2026, 12, 15, 9, 30),
        selesai: DateTimeUtils.fromWib(2026, 12, 15, 11, 30),
        statusEnum: BookingStatus.menunggu,
        flagBentrok: true,
      ),
    ];

    testWidgets(
        'layar lebar menampilkan master-detail, lencana Bentrok, dan tombol Tolak/Revisi/Setujui',
        (tester) async {
      final db = FakeFirebaseFirestore();
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pendingBookingsProvider
                .overrideWith((ref) => Stream.value(sampleQueue)),
            activeRoomsProvider.overrideWith((ref) => Stream.value(const [])),
            unreadNotificationCountProvider
                .overrideWith((ref) => Stream.value(2)),
            scheduleRepoProvider
                .overrideWithValue(ScheduleRepository(firestore: db)),
          ],
          child: MaterialApp(
            theme: AppTheme.build(
              AppThemePalette.sejuk,
              Brightness.light,
              useGoogleFonts: false,
            ),
            home: const ApprovalQueuePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rapat Koordinasi Kepegawaian'), findsNWidgets(2));
      expect(find.text('Pertemuan Pengurus DWP'), findsOneWidget);
      expect(find.text('Bentrok'), findsOneWidget);
      expect(find.byType(ApprovalDetailPanel), findsOneWidget);
      expect(find.text('Tolak'), findsOneWidget);
      expect(find.text('Revisi'), findsOneWidget);
      expect(find.text('Setujui'), findsOneWidget);

      // Pilih permohonan kedua yang bentrok -> panel kanan ikut berubah
      await tester.tap(find.text('Pertemuan Pengurus DWP'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('ditandai beririsan dengan jadwal'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
