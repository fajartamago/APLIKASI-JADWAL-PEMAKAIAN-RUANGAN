import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/datetime_utils.dart';
import '../../core/utils/responsive.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/status_chip.dart';
import '../../data/models/booking.dart';
import '../../data/repositories/booking_repo.dart';

/// Halaman Permohonan Saya (G3.5 & G5.3):
/// - Segmented button [Aktif | Riwayat]
/// - Aksi: Batalkan (sebelum mulai, R6), Selesaikan sekarang (sedang berlangsung, R5),
///   Ajukan ulang (status revisi), serta tampilan alasan penolakan/revisi.
class MyBookingsPage extends ConsumerStatefulWidget {
  const MyBookingsPage({super.key});

  @override
  ConsumerState<MyBookingsPage> createState() => _MyBookingsPageState();
}

class _MyBookingsPageState extends ConsumerState<MyBookingsPage> {
  bool _showActiveTab = true;

  @override
  Widget build(BuildContext context) {
    final bookingsAsync = ref.watch(myBookingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Permohonan Saya'),
        actions: const [NotificationBellButton(), SizedBox(width: 4)],
      ),
      body: CenteredContent(
        maxWidth: 880,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Aktif')),
                    ButtonSegment(value: false, label: Text('Riwayat')),
                  ],
                  selected: {_showActiveTab},
                  onSelectionChanged: (sel) =>
                      setState(() => _showActiveTab = sel.first),
                ),
              ),
            ),
            Expanded(
              child: bookingsAsync.when(
                loading: () => ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: 4,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, _) => const SkeletonBox(height: 112),
                ),
                error: (e, _) => EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Gagal memuat permohonan',
                  subtitle: '$e',
                ),
                data: (bookings) {
                  final list = bookings
                      .where((b) => _showActiveTab
                          ? b.statusEnum.isActiveTab
                          : !b.statusEnum.isActiveTab)
                      .toList();

                  if (list.isEmpty) {
                    return EmptyState(
                      icon: Icons.event_note_outlined,
                      title: _showActiveTab
                          ? 'Belum ada permohonan aktif'
                          : 'Belum ada riwayat permohonan',
                      subtitle: _showActiveTab
                          ? 'Pilih ruangan di Katalog untuk mengajukan peminjaman.'
                          : 'Permohonan yang selesai, ditolak, atau dibatalkan akan tampil di sini.',
                      actionLabel: _showActiveTab ? 'Lihat Katalog' : null,
                      onAction:
                          _showActiveTab ? () => context.go('/ruangan') : null,
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (ctx, i) => _BookingCard(
                      booking: list[i],
                      onTap: () => _showDetailSheet(context, list[i]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDetailSheet(BuildContext context, Booking booking) async {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final canCancel = booking.canCancelByOwner();
    final isOngoing = booking.isOngoingAt();
    final needsRevision = booking.statusEnum == BookingStatus.revisi;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  StatusChip(statusKey: booking.status),
                  const Spacer(),
                  if (booking.flagBentrok &&
                      booking.statusEnum == BookingStatus.menunggu)
                    const StatusChip(statusKey: 'bentrok', compact: true),
                ],
              ),
              const SizedBox(height: 12),
              Text(booking.judul, style: textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                '${booking.roomNama} • ${DateTimeUtils.formatDateTimeRange(booking.mulai, booking.selesai)}',
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (booking.deskripsi.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(booking.deskripsi, style: textTheme.bodyMedium),
              ],
              const SizedBox(height: 12),
              Text(
                'Peserta: ${booking.jumlahPeserta} orang'
                '${booking.kebutuhan.isNotEmpty ? ' • Kebutuhan: ${booking.kebutuhan.join(', ')}' : ''}',
                style: textTheme.bodySmall,
              ),

              if (booking.catatanAdmin != null &&
                  booking.catatanAdmin!.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Catatan Pejabat / Admin',
                        style: textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(booking.catatanAdmin!, style: textTheme.bodyMedium),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 20),

              if (isOngoing) ...[
                FilledButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _runAction(
                      title: 'Selesaikan Kegiatan Sekarang?',
                      message:
                          'Ruangan akan langsung ditandai selesai dan sisa waktu dibuka kembali untuk pemohon lain.',
                      confirmLabel: 'Ya, Selesaikan',
                      action: () => ref
                          .read(bookingRepoProvider)
                          .finishBookingNow(booking.id),
                      successMsg:
                          'Kegiatan ditandai selesai. Ruangan kembali tersedia.',
                    );
                  },
                  icon: const Icon(Icons.task_alt_rounded),
                  label: const Text('Selesaikan sekarang'),
                ),
                const SizedBox(height: 10),
              ],

              if (needsRevision) ...[
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    context.push(
                      '/ruangan/${booking.roomId}/ajukan?revisiId=${booking.id}',
                    );
                  },
                  icon: const Icon(Icons.edit_note_rounded),
                  label: const Text('Ajukan ulang'),
                ),
                const SizedBox(height: 10),
              ],

              if (canCancel)
                OutlinedButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _runAction(
                      title: 'Batalkan Permohonan?',
                      message:
                          'Permohonan "${booking.judul}" akan dibatalkan dan slot dikembalikan.',
                      confirmLabel: 'Batalkan Permohonan',
                      action: () => ref
                          .read(bookingRepoProvider)
                          .cancelBooking(booking.id),
                      successMsg: 'Permohonan berhasil dibatalkan.',
                    );
                  },
                  icon: Icon(Icons.cancel_outlined, color: scheme.error),
                  label: Text(
                    'Batalkan Permohonan',
                    style: TextStyle(color: scheme.error),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runAction({
    required String title,
    required String message,
    required String confirmLabel,
    required Future<void> Function() action,
    required String successMsg,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tutup'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(successMsg)),
        );
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? 'Tindakan gagal diproses.')),
        );
      }
    }
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking, required this.onTap});

  final Booking booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      booking.judul,
                      style: textTheme.titleLarge?.copyWith(fontSize: 17),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(statusKey: booking.status, compact: true),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.meeting_room_outlined,
                      size: 16, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      booking.roomNama,
                      style: textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.schedule_rounded,
                      size: 16, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      DateTimeUtils.formatDateTimeRange(
                        booking.mulai,
                        booking.selesai,
                      ),
                      style: textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              if (booking.catatanAdmin != null &&
                  booking.catatanAdmin!.trim().isNotEmpty &&
                  (booking.statusEnum == BookingStatus.revisi ||
                      booking.statusEnum == BookingStatus.ditolak)) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Catatan: ${booking.catatanAdmin}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
