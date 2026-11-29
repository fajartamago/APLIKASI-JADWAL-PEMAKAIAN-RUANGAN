import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/datetime_utils.dart';
import '../../core/utils/responsive.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/status_chip.dart';
import '../../data/models/booking.dart';
import '../../data/models/room.dart';
import '../../data/repositories/booking_repo.dart';
import '../../data/repositories/room_repo.dart';
import 'approval_detail_panel.dart';

/// Halaman Antrean Persetujuan Admin (G3.6, G5.3, G5.4):
/// - Daftar menunggu terlama di atas (`createdAt ASC`) dengan lencana "Bentrok".
/// - Layar expanded (>= 840 dp): master-detail berdampingan.
/// - Ponsel / tablet sempit: ketuk kartu membuka halaman detail penuh.
/// - Termasuk aksi cepat "Blokir Jadwal" untuk pemeliharaan/kegiatan khusus admin.
class ApprovalQueuePage extends ConsumerStatefulWidget {
  const ApprovalQueuePage({super.key});

  @override
  ConsumerState<ApprovalQueuePage> createState() => _ApprovalQueuePageState();
}

class _ApprovalQueuePageState extends ConsumerState<ApprovalQueuePage> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final pendingAsync = ref.watch(pendingBookingsProvider);
    final rooms =
        ref.watch(activeRoomsProvider).asData?.value ?? const <Room>[];
    final sizeClass = WindowSizeClass.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Antrean Persetujuan'),
        actions: [
          IconButton(
            tooltip: 'Blokir jadwal ruangan',
            onPressed: rooms.isEmpty
                ? null
                : () => _showBlockSlotDialog(context, rooms),
            icon: const Icon(Icons.block_rounded),
          ),
          const NotificationBellButton(),
          const SizedBox(width: 4),
        ],
      ),
      body: pendingAsync.when(
        loading: () => ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: 4,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, _) => const SkeletonBox(height: 100),
        ),
        error: (e, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Gagal memuat antrean',
          subtitle: '$e',
        ),
        data: (queue) {
          if (queue.isEmpty) {
            return const EmptyState(
              icon: Icons.done_all_rounded,
              title: 'Tidak ada permohonan menunggu',
              subtitle:
                  'Semua permohonan peminjaman ruangan sudah diproses. Kerja bagus!',
            );
          }

          if (sizeClass.isExpanded) {
            final selected = queue.firstWhere(
              (b) => b.id == _selectedId,
              orElse: () => queue.first,
            );
            return Row(
              children: [
                SizedBox(
                  width: 380,
                  child: _buildQueueList(
                    queue,
                    selectedId: selected.id,
                    onTap: (b) => setState(() => _selectedId = b.id),
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: ApprovalDetailPanel(
                    key: ValueKey(selected.id),
                    booking: selected,
                    onDecisionDone: () => setState(() => _selectedId = null),
                  ),
                ),
              ],
            );
          }

          return CenteredContent(
            maxWidth: 760,
            child: _buildQueueList(
              queue,
              onTap: (booking) {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('Tinjau Permohonan')),
                      body: ApprovalDetailPanel(
                        booking: booking,
                        onDecisionDone: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildQueueList(
    List<Booking> queue, {
    String? selectedId,
    required ValueChanged<Booking> onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: queue.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (ctx, i) {
        final b = queue[i];
        final isSelected = selectedId == b.id;

        return Card(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: isSelected ? scheme.primary : scheme.outlineVariant,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: InkWell(
            onTap: () => onTap(b),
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
                          b.judul,
                          style: textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (b.flagBentrok) ...[
                        const SizedBox(width: 8),
                        const StatusChip(statusKey: 'bentrok', compact: true),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${b.roomNama} • ${b.userNama} (${b.unitNama})',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    DateTimeUtils.formatDateTimeRange(b.mulai, b.selesai),
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showBlockSlotDialog(
    BuildContext context,
    List<Room> rooms,
  ) async {
    var roomId = rooms.first.id;
    final tomorrowWib =
        DateTimeUtils.toWib(DateTime.now().add(const Duration(days: 1)));
    var mulai = DateTimeUtils.fromWib(
      tomorrowWib.year,
      tomorrowWib.month,
      tomorrowWib.day,
      8,
      0,
    );
    var selesai = DateTimeUtils.fromWib(
      tomorrowWib.year,
      tomorrowWib.month,
      tomorrowWib.day,
      12,
      0,
    );
    final alasanCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Blokir Jadwal Ruangan'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: roomId,
                  decoration: const InputDecoration(labelText: 'Ruangan'),
                  items: rooms
                      .map((r) =>
                          DropdownMenuItem(value: r.id, child: Text(r.nama)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => roomId = v);
                  },
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: DateTimeUtils.toWib(mulai),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      locale: const Locale('id', 'ID'),
                    );
                    if (d == null) return;
                    setDlg(() {
                      mulai = DateTimeUtils.fromWib(d.year, d.month, d.day, 8, 0);
                      selesai =
                          DateTimeUtils.fromWib(d.year, d.month, d.day, 16, 0);
                    });
                  },
                  child: Text(
                    'Tanggal: ${DateTimeUtils.formatDate(mulai)} '
                    '(${DateTimeUtils.formatTimeRange(mulai, selesai)})',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: alasanCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Alasan Blokir *',
                    hintText: 'Contoh: Pemeliharaan AC / Kegiatan Pimpinan',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                if (alasanCtrl.text.trim().isNotEmpty) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Blokir'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      try {
        await ref.read(bookingRepoProvider).blockSlot(
              roomId: roomId,
              mulai: mulai,
              selesai: selesai,
              alasan: alasanCtrl.text.trim(),
            );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Jadwal ruangan berhasil diblokir.')),
          );
        }
      } on FirebaseFunctionsException catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.message ?? 'Gagal memblokir slot.')),
          );
        }
      }
    }
    alasanCtrl.dispose();
  }
}
