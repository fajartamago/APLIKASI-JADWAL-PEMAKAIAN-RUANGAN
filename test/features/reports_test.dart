import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jadwal_ruangan/core/utils/datetime_utils.dart';
import 'package:jadwal_ruangan/data/models/booking.dart';
import 'package:jadwal_ruangan/features/reports/export_service.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  group('ReportExportService (FASE 8 Rekap, Excel, PDF & Surat Bukti)', () {
    final bookings = [
      Booking(
        id: 'bk_001',
        roomId: 'room_01',
        roomNama: 'Aula Majapahit',
        userId: 'u1',
        userNama: 'Pemohon Satu',
        unitId: 'unit_mutasi',
        unitNama: 'Pokja Mutasi',
        noHp: '081200000001',
        judul: 'Rapat Koordinasi Mutasi',
        deskripsi: 'Evaluasi layanan.',
        jumlahPeserta: 40,
        kebutuhan: const ['Proyektor', 'Sound System'],
        mulai: DateTimeUtils.fromWib(2026, 12, 10, 9, 0),
        selesai: DateTimeUtils.fromWib(2026, 12, 10, 12, 0),
        statusEnum: BookingStatus.selesai,
      ),
      Booking(
        id: 'bk_002',
        roomId: 'room_02',
        roomNama: 'Ruang Rapat Brawijaya',
        userId: 'u2',
        userNama: 'Pemohon Dua',
        unitId: 'unit_dwp',
        unitNama: 'DWP',
        noHp: '081200000002',
        judul: 'Pertemuan DWP Bulanan',
        deskripsi: 'Koordinasi program.',
        jumlahPeserta: 20,
        kebutuhan: const ['Konsumsi'],
        mulai: DateTimeUtils.fromWib(2026, 12, 11, 13, 0),
        selesai: DateTimeUtils.fromWib(2026, 12, 11, 15, 0),
        statusEnum: BookingStatus.disetujui,
      ),
    ];

    test('computeSummary menghitung total kegiatan, jam, per ruangan & per unit',
        () {
      final summary = ReportExportService.computeSummary(bookings);
      expect(summary.totalBookings, 2);
      expect(summary.totalHours, closeTo(5.0, 0.01));
      expect(summary.byRoom.first.name, 'Aula Majapahit');
      expect(summary.byRoom.first.hours, closeTo(3.0, 0.01));
      expect(summary.byUnit, hasLength(2));
    });

    test('buildRecapExcelBytes menghasilkan file .xlsx valid dengan 3 sheet', () {
      final bytes = ReportExportService.buildRecapExcelBytes(
        bookings: bookings,
        periodeLabel: '01 Des 2026 – 31 Des 2026',
      );
      expect(bytes, isNotEmpty);

      final decoded = Excel.decodeBytes(bytes);
      expect(decoded.tables.keys, contains('Rekap Pemakaian'));
      expect(decoded.tables.keys, contains('Per Ruangan'));
      expect(decoded.tables.keys, contains('Per Unit'));
    });

    test('buildRecapPdfBytes & buildProofLetterPdfBytes menghasilkan PDF valid',
        () async {
      final recapPdf = await ReportExportService.buildRecapPdfBytes(
        bookings: bookings,
        periodeLabel: '01 Des 2026 – 31 Des 2026',
      );
      expect(recapPdf.length, greaterThan(500));
      expect(String.fromCharCodes(recapPdf.take(5)), '%PDF-');

      final proofPdf =
          await ReportExportService.buildProofLetterPdfBytes(bookings.first);
      expect(proofPdf.length, greaterThan(500));
      expect(String.fromCharCodes(proofPdf.take(5)), '%PDF-');
    });
  });
}
