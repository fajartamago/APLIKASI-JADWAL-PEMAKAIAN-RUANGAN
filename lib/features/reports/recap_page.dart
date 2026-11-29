import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../core/utils/datetime_utils.dart';
import '../../core/utils/responsive.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/status_chip.dart';
import '../../data/models/booking.dart';
import '../../data/models/room.dart';
import '../../data/models/unit.dart';
import '../../data/repositories/admin_repo.dart';
import '../../data/repositories/booking_repo.dart';
import '../../data/repositories/room_repo.dart';
import 'export_service.dart';

final _recapBookingsProvider = StreamProvider.family<List<Booking>,
    ({DateTime start, DateTime end})>((ref, range) {
  return ref.watch(bookingRepoProvider).watchAllBookings(
        start: range.start,
        end: range.end,
      );
});

/// Halaman Rekap & Ekspor Laporan Admin (Bagian G3.7 & FASE 8):
/// - Filter periode, ruangan, unit, dan status.
/// - Ringkasan statistik: jumlah kegiatan, total jam, per ruangan, per unit.
/// - Ekspor Excel (.xlsx), Ekspor PDF, dan cetak "Surat Bukti Pemakaian" per permohonan.
class RecapPage extends ConsumerStatefulWidget {
  const RecapPage({super.key});

  @override
  ConsumerState<RecapPage> createState() => _RecapPageState();
}

class _RecapPageState extends ConsumerState<RecapPage> {
  late DateTime _startDate;
  late DateTime _endDate;
  String? _roomIdFilter;
  String? _unitIdFilter;
  String _statusFilter = 'efektif'; // 'efektif' (disetujui+selesai) | 'semua'
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    final nowWib = DateTimeUtils.nowWib();
    _startDate = DateTimeUtils.fromWib(nowWib.year, nowWib.month, 1);
    _endDate = DateTimeUtils.endOfWibDay(
      DateTimeUtils.fromWib(nowWib.year, nowWib.month + 1, 0),
    );
  }

  String get _periodeLabel =>
      '${DateTimeUtils.formatDate(_startDate)} – ${DateTimeUtils.formatDate(_endDate)}';

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025, 1, 1),
      lastDate: DateTime(2032, 12, 31),
      initialDateRange: DateTimeRange(
        start: DateTimeUtils.toWib(_startDate),
        end: DateTimeUtils.toWib(_endDate),
      ),
      locale: const Locale('id', 'ID'),
    );
    if (picked != null) {
      setState(() {
        _startDate = DateTimeUtils.fromWib(
          picked.start.year,
          picked.start.month,
          picked.start.day,
        );
        _endDate = DateTimeUtils.endOfWibDay(
          DateTimeUtils.fromWib(
            picked.end.year,
            picked.end.month,
            picked.end.day,
          ),
        );
      });
    }
  }

  Future<void> _exportPdf(List<Booking> list) async {
    setState(() => _exporting = true);
    try {
      final bytes = await ReportExportService.buildRecapPdfBytes(
        bookings: list,
        periodeLabel: _periodeLabel,
      );
      await Printing.layoutPdf(
        name: 'Rekap_Pemakaian_Ruangan.pdf',
        onLayout: (_) async => bytes,
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportExcel(List<Booking> list) async {
    setState(() => _exporting = true);
    try {
      final bytes = ReportExportService.buildRecapExcelBytes(
        bookings: list,
        periodeLabel: _periodeLabel,
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'Rekap_Pemakaian_Ruangan.xlsx',
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _printProofLetter(Booking booking) async {
    final bytes = await ReportExportService.buildProofLetterPdfBytes(booking);
    await Printing.layoutPdf(
      name: 'Surat_Bukti_${booking.id}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bookingsAsync = ref.watch(
      _recapBookingsProvider((start: _startDate, end: _endDate)),
    );
    final rooms = ref.watch(allRoomsProvider).asData?.value ?? const <Room>[];
    final units = ref.watch(unitsProvider).asData?.value ?? const <Unit>[];
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rekap & Ekspor'),
        actions: bookingsAsync.asData?.value.isNotEmpty == true
            ? [
                IconButton(
                  tooltip: 'Ekspor Excel (.xlsx)',
                  onPressed: _exporting
                      ? null
                      : () => _exportExcel(
                            _applyFilters(bookingsAsync.asData!.value),
                          ),
                  icon: const Icon(Icons.table_view_outlined),
                ),
                IconButton(
                  tooltip: 'Ekspor PDF',
                  onPressed: _exporting
                      ? null
                      : () => _exportPdf(
                            _applyFilters(bookingsAsync.asData!.value),
                          ),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                ),
                const SizedBox(width: 4),
              ]
            : null,
      ),
      body: CenteredContent(
        child: bookingsAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: SkeletonBox(height: 160),
          ),
          error: (e, _) => EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Gagal memuat rekap',
            subtitle: '$e',
          ),
          data: (allBookings) {
            final filtered = _applyFilters(allBookings);
            final summary = ReportExportService.computeSummary(filtered);

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Baris Filter
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _pickDateRange,
                          icon: const Icon(Icons.date_range_outlined, size: 18),
                          label: Text(_periodeLabel),
                        ),
                        SizedBox(
                          width: 220,
                          child: DropdownButtonFormField<String?>(
                            initialValue: _roomIdFilter,
                            decoration: const InputDecoration(
                              labelText: 'Ruangan',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: null,
                                child: Text('Semua ruangan'),
                              ),
                              ...rooms.map(
                                (r) => DropdownMenuItem(
                                  value: r.id,
                                  child: Text(
                                    r.nama,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (v) => setState(() => _roomIdFilter = v),
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: DropdownButtonFormField<String?>(
                            initialValue: _unitIdFilter,
                            decoration: const InputDecoration(
                              labelText: 'Unit Kerja',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: null,
                                child: Text('Semua unit'),
                              ),
                              ...units.map(
                                (u) => DropdownMenuItem(
                                  value: u.id,
                                  child: Text(
                                    u.nama,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (v) => setState(() => _unitIdFilter = v),
                          ),
                        ),
                        ChoiceChip(
                          label: const Text('Disetujui & Selesai'),
                          selected: _statusFilter == 'efektif',
                          onSelected: (_) =>
                              setState(() => _statusFilter = 'efektif'),
                        ),
                        ChoiceChip(
                          label: const Text('Semua Status'),
                          selected: _statusFilter == 'semua',
                          onSelected: (_) =>
                              setState(() => _statusFilter = 'semua'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Kartu Ringkasan KPI
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _KpiCard(
                      label: 'Jumlah Kegiatan',
                      value: '${summary.totalBookings}',
                      icon: Icons.event_available_rounded,
                    ),
                    _KpiCard(
                      label: 'Total Jam Pemakaian',
                      value: '${summary.totalHours.toStringAsFixed(1)} jam',
                      icon: Icons.schedule_rounded,
                    ),
                    _KpiCard(
                      label: 'Ruangan Digunakan',
                      value: '${summary.byRoom.length}',
                      icon: Icons.meeting_room_outlined,
                    ),
                    _KpiCard(
                      label: 'Unit Terlibat',
                      value: '${summary.byUnit.length}',
                      icon: Icons.apartment_rounded,
                    ),
                  ],
                ),

                if (filtered.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed:
                            _exporting ? null : () => _exportExcel(filtered),
                        icon: const Icon(Icons.table_view_outlined),
                        label: const Text('Ekspor Excel (.xlsx)'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            _exporting ? null : () => _exportPdf(filtered),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Cetak / Ekspor PDF'),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 20),

                // Ringkasan per Ruangan & per Unit
                if (summary.byRoom.isNotEmpty) ...[
                  Text('Pemakaian per Ruangan', style: textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        for (var i = 0; i < summary.byRoom.length; i++) ...[
                          if (i > 0) const Divider(),
                          ListTile(
                            title: Text(summary.byRoom[i].name),
                            trailing: Text(
                              '${summary.byRoom[i].count} keg • ${summary.byRoom[i].hours.toStringAsFixed(1)} jam',
                              style: textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                if (summary.byUnit.isNotEmpty) ...[
                  Text('Pemakaian per Unit Kerja', style: textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        for (var i = 0; i < summary.byUnit.length; i++) ...[
                          if (i > 0) const Divider(),
                          ListTile(
                            title: Text(summary.byUnit[i].name),
                            trailing: Text(
                              '${summary.byUnit[i].count} keg • ${summary.byUnit[i].hours.toStringAsFixed(1)} jam',
                              style: textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // Daftar Rinci + Cetak Surat Bukti per Permohonan
                Text('Daftar Kegiatan (${filtered.length})',
                    style: textTheme.titleLarge),
                const SizedBox(height: 8),
                if (filtered.isEmpty)
                  const EmptyState(
                    icon: Icons.assessment_outlined,
                    title: 'Tidak ada data pada periode ini',
                    subtitle: 'Sesuaikan rentang tanggal atau filter ruangan/unit.',
                  )
                else
                  ...filtered.map(
                    (b) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          title: Text(b.judul),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${b.roomNama} • ${b.unitNama} (${b.userNama})',
                                ),
                                Text(
                                  DateTimeUtils.formatDateTimeRange(
                                    b.mulai,
                                    b.selesai,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                StatusChip(statusKey: b.status, compact: true),
                              ],
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: 'Cetak Surat Bukti Pemakaian (PDF)',
                            onPressed: () => _printProofLetter(b),
                            icon: const Icon(Icons.print_outlined),
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Booking> _applyFilters(List<Booking> source) {
    return source.where((b) {
      if (_roomIdFilter != null && b.roomId != _roomIdFilter) return false;
      if (_unitIdFilter != null && b.unitId != _unitIdFilter) return false;
      if (_statusFilter == 'efektif') {
        return b.statusEnum == BookingStatus.disetujui ||
            b.statusEnum == BookingStatus.selesai;
      }
      return true;
    }).toList();
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 160, maxWidth: 260),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: textTheme.bodySmall),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: textTheme.titleLarge?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
