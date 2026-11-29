import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/datetime_utils.dart';
import '../../data/models/booking.dart';

class RecapSummary {
  const RecapSummary({
    required this.totalBookings,
    required this.totalHours,
    required this.byRoom,
    required this.byUnit,
  });

  final int totalBookings;
  final double totalHours;
  final List<GroupStat> byRoom;
  final List<GroupStat> byUnit;
}

class GroupStat {
  const GroupStat({
    required this.name,
    required this.count,
    required this.hours,
  });

  final String name;
  final int count;
  final double hours;
}

/// Layanan perhitungan rekap, ekspor Excel (.xlsx), ekspor PDF,
/// serta cetak "Surat Bukti Pemakaian" per permohonan (Bagian G3.7 & FASE 8).
class ReportExportService {
  ReportExportService._();

  static RecapSummary computeSummary(List<Booking> bookings) {
    final roomCount = <String, int>{};
    final roomHours = <String, double>{};
    final unitCount = <String, int>{};
    final unitHours = <String, double>{};
    var totalHours = 0.0;

    for (final b in bookings) {
      final hrs = b.durationHours.clamp(0.0, 999.0);
      totalHours += hrs;

      final rName = b.roomNama.isNotEmpty ? b.roomNama : b.roomId;
      roomCount[rName] = (roomCount[rName] ?? 0) + 1;
      roomHours[rName] = (roomHours[rName] ?? 0) + hrs;

      final uName = b.unitNama.isNotEmpty ? b.unitNama : 'Lainnya';
      unitCount[uName] = (unitCount[uName] ?? 0) + 1;
      unitHours[uName] = (unitHours[uName] ?? 0) + hrs;
    }

    final byRoom = roomCount.keys
        .map((k) => GroupStat(name: k, count: roomCount[k]!, hours: roomHours[k]!))
        .toList()
      ..sort((a, b) => b.hours.compareTo(a.hours));

    final byUnit = unitCount.keys
        .map((k) => GroupStat(name: k, count: unitCount[k]!, hours: unitHours[k]!))
        .toList()
      ..sort((a, b) => b.hours.compareTo(a.hours));

    return RecapSummary(
      totalBookings: bookings.length,
      totalHours: totalHours,
      byRoom: byRoom,
      byUnit: byUnit,
    );
  }

  /// Menghasilkan file Excel `.xlsx` dengan 3 lembar: Rekap Pemakaian, Per Ruangan, Per Unit.
  static Uint8List buildRecapExcelBytes({
    required List<Booking> bookings,
    required String periodeLabel,
  }) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();
    const mainSheetName = 'Rekap Pemakaian';
    if (defaultSheet != null) {
      excel.rename(defaultSheet, mainSheetName);
    }
    final mainSheet = excel[mainSheetName];

    mainSheet.appendRow([
      TextCellValue('KANTOR REGIONAL II BKN SURABAYA — REKAP PEMAKAIAN RUANGAN'),
    ]);
    mainSheet.appendRow([TextCellValue('Periode: $periodeLabel')]);
    mainSheet.appendRow([TextCellValue('')]);
    mainSheet.appendRow([
      TextCellValue('No'),
      TextCellValue('Tanggal'),
      TextCellValue('Jam (WIB)'),
      TextCellValue('Ruangan'),
      TextCellValue('Judul Kegiatan'),
      TextCellValue('Unit Kerja'),
      TextCellValue('Pemohon'),
      TextCellValue('Peserta'),
      TextCellValue('Durasi (Jam)'),
      TextCellValue('Status'),
    ]);

    for (var i = 0; i < bookings.length; i++) {
      final b = bookings[i];
      mainSheet.appendRow([
        IntCellValue(i + 1),
        TextCellValue(DateTimeUtils.formatDate(b.mulai)),
        TextCellValue(DateTimeUtils.formatTimeRange(b.mulai, b.selesai)),
        TextCellValue(b.roomNama),
        TextCellValue(b.judul),
        TextCellValue(b.unitNama),
        TextCellValue(b.userNama),
        IntCellValue(b.jumlahPeserta),
        DoubleCellValue(double.parse(b.durationHours.toStringAsFixed(2))),
        TextCellValue(b.statusEnum.label),
      ]);
    }

    final summary = computeSummary(bookings);

    final roomSheet = excel['Per Ruangan'];
    roomSheet.appendRow([
      TextCellValue('Ruangan'),
      TextCellValue('Jumlah Kegiatan'),
      TextCellValue('Total Jam'),
    ]);
    for (final stat in summary.byRoom) {
      roomSheet.appendRow([
        TextCellValue(stat.name),
        IntCellValue(stat.count),
        DoubleCellValue(double.parse(stat.hours.toStringAsFixed(2))),
      ]);
    }

    final unitSheet = excel['Per Unit'];
    unitSheet.appendRow([
      TextCellValue('Unit Kerja'),
      TextCellValue('Jumlah Kegiatan'),
      TextCellValue('Total Jam'),
    ]);
    for (final stat in summary.byUnit) {
      unitSheet.appendRow([
        TextCellValue(stat.name),
        IntCellValue(stat.count),
        DoubleCellValue(double.parse(stat.hours.toStringAsFixed(2))),
      ]);
    }

    final encoded = excel.encode();
    return Uint8List.fromList(encoded ?? const <int>[]);
  }

  static String _pdfText(String input) =>
      input.replaceAll('–', '-').replaceAll('—', '-').replaceAll('•', '|');

  /// Menghasilkan PDF laporan rekap pemakaian ruangan (A4 Landscape).
  static Future<Uint8List> buildRecapPdfBytes({
    required List<Booking> bookings,
    required String periodeLabel,
  }) async {
    final doc = pw.Document();
    final summary = computeSummary(bookings);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => [
          pw.Text(
            'KANTOR REGIONAL II BADAN KEPEGAWAIAN NEGARA SURABAYA',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            _pdfText('REKAP PEMAKAIAN RUANGAN | Periode: $periodeLabel'),
            style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              _pdfKpi('Total Kegiatan', '${summary.totalBookings}'),
              pw.SizedBox(width: 12),
              _pdfKpi(
                'Total Jam Pemakaian',
                '${summary.totalHours.toStringAsFixed(1)} jam',
              ),
              pw.SizedBox(width: 12),
              _pdfKpi('Ruangan Terpakai', '${summary.byRoom.length}'),
              pw.SizedBox(width: 12),
              _pdfKpi('Unit Terlibat', '${summary.byUnit.length}'),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFF0E7C86),
            ),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 6,
              vertical: 5,
            ),
            headers: const [
              'No',
              'Tanggal & Jam (WIB)',
              'Ruangan',
              'Judul Kegiatan',
              'Unit Kerja',
              'Peserta',
              'Durasi',
              'Status',
            ],
            data: List.generate(bookings.length, (i) {
              final b = bookings[i];
              return [
                '${i + 1}',
                _pdfText(DateTimeUtils.formatDateTimeRange(b.mulai, b.selesai)),
                _pdfText(b.roomNama),
                _pdfText(b.judul),
                _pdfText(b.unitNama),
                '${b.jumlahPeserta}',
                '${b.durationHours.toStringAsFixed(1)} j',
                _pdfText(b.statusEnum.label),
              ];
            }),
          ),
          pw.SizedBox(height: 14),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Dicetak pada ${DateTimeUtils.formatFullDate(DateTime.now())}, '
              '${DateTimeUtils.formatTime(DateTime.now())} WIB',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }

  /// Menghasilkan PDF "Surat Bukti Pemakaian Ruangan" untuk satu permohonan (G3.7).
  static Future<Uint8List> buildProofLetterPdfBytes(Booking booking) async {
    final doc = pw.Document();

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Center(
              child: pw.Column(
                children: [
                  pw.Text(
                    'BADAN KEPEGAWAIAN NEGARA',
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'KANTOR REGIONAL II SURABAYA',
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Jl. Letjen S. Parman No. 6, Waru, Sidoarjo, Jawa Timur',
                    style: const pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Divider(thickness: 2, color: const PdfColor.fromInt(0xFF0E7C86)),
            pw.SizedBox(height: 16),
            pw.Center(
              child: pw.Text(
                'SURAT BUKTI PEMAKAIAN RUANGAN',
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                  decoration: pw.TextDecoration.underline,
                ),
              ),
            ),
            pw.Center(
              child: pw.Text(
                'Nomor Referensi: BKN-KR2/${booking.id.toUpperCase()}',
                style: const pw.TextStyle(
                  fontSize: 10,
                  color: PdfColors.grey700,
                ),
              ),
            ),
            pw.SizedBox(height: 20),
            pw.Text(
              'Dengan ini menerangkan bahwa peminjaman ruangan berikut telah tercatat pada sistem Jadwal Pemakaian Ruangan Kantor Regional II BKN Surabaya:',
              style: const pw.TextStyle(fontSize: 11),
            ),
            pw.SizedBox(height: 14),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                children: [
                  _proofRow('Ruangan', booking.roomNama),
                  _proofRow('Judul Kegiatan', booking.judul),
                  _proofRow(
                    'Waktu Pemakaian',
                    _pdfText(
                      DateTimeUtils.formatDateTimeRange(
                        booking.mulai,
                        booking.selesai,
                      ),
                    ),
                  ),
                  _proofRow('Unit Kerja', booking.unitNama),
                  _proofRow('Pemohon', booking.userNama),
                  _proofRow('Jumlah Peserta', '${booking.jumlahPeserta} orang'),
                  if (booking.kebutuhan.isNotEmpty)
                    _proofRow('Kebutuhan', booking.kebutuhan.join(', ')),
                  _proofRow('Status', booking.statusEnum.label),
                  if (booking.catatanAdmin != null &&
                      booking.catatanAdmin!.isNotEmpty)
                    _proofRow('Catatan Pejabat', booking.catatanAdmin!),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            pw.Text(
              'Pemohon diharapkan menjaga kebersihan, keamanan, dan ketertiban ruangan serta mematikan peralatan listrik setelah kegiatan berakhir.',
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.Spacer(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'Surabaya, ${DateTimeUtils.formatDate(DateTime.now())}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      'Pengelola Ruangan / Subbagian Umum',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 48),
                    pw.Text(
                      '( ................................................ )',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return doc.save();
  }

  static pw.Widget _pdfKpi(String label, String value) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          color: const PdfColor.fromInt(0xFFF6FBFB),
          border: pw.Border.all(color: const PdfColor.fromInt(0xFFC7DDDC)),
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                color: const PdfColor.fromInt(0xFF0E7C86),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _proofRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 130,
            child: pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.Text(':  ', style: const pw.TextStyle(fontSize: 10)),
          pw.Expanded(
            child: pw.Text(value, style: const pw.TextStyle(fontSize: 10)),
          ),
        ],
      ),
    );
  }
}
