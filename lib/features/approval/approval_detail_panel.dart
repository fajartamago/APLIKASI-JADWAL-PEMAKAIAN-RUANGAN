import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/conflict.dart';
import '../../core/utils/datetime_utils.dart';
import '../../core/widgets/status_chip.dart';
import '../../data/models/booking.dart';
import '../../data/models/schedule_slot.dart';
import '../../data/repositories/booking_repo.dart';
import '../../data/repositories/schedule_repo.dart';

/// Provider mini-jadwal harian ruangan pada tanggal permohonan untuk panel admin.
final _daySlotsForApprovalProvider = StreamProvider.family<
    List<ScheduleSlot>, ({String roomId, DateTime dayStart})>((ref, key) {
  return ref.watch(scheduleRepoProvider).watchRange(
        roomId: key.roomId,
        rangeStart: key.dayStart,
        rangeEnd: DateTimeUtils.endOfWibDay(key.dayStart),
      );
});

/// Panel detail persetujuan admin (Bagian G3.6 & G5.3):
/// - Info lengkap permohonan, kontak pemohon (Telepon / WhatsApp), lampiran.
/// - Peringatan bentrok (flagBentrok + pengecekan realtime).
/// - Mini timeline ruangan pada hari kegiatan.
/// - Bilah aksi melekat: [Tolak] [Revisi] [Setujui].
class ApprovalDetailPanel extends ConsumerStatefulWidget {
  const ApprovalDetailPanel({
    super.key,
    required this.booking,
    this.onDecisionDone,
  });

  final Booking booking;
  final VoidCallback? onDecisionDone;

  @override
  ConsumerState<ApprovalDetailPanel> createState() =>
      _ApprovalDetailPanelState();
}

class _ApprovalDetailPanelState extends ConsumerState<ApprovalDetailPanel> {
  bool _processing = false;

  Future<void> _decide(String keputusan, {String catatan = ''}) async {
    setState(() => _processing = true);
    try {
      final res = await ref.read(bookingRepoProvider).decideBooking(
            bookingId: widget.booking.id,
            keputusan: keputusan,
            catatan: catatan,
          );
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      final label = switch (keputusan) {
        'setujui' => res.conflictedPendingCount > 0
            ? 'Disetujui. ${res.conflictedPendingCount} permohonan menunggu lain ditandai bentrok.'
            : 'Permohonan berhasil disetujui.',
        'tolak' => 'Permohonan telah ditolak.',
        _ => 'Permintaan revisi telah dikirim ke pemohon.',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(label)),
      );
      widget.onDecisionDone?.call();
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? 'Gagal memproses keputusan.')),
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  Future<void> _askReasonAndDecide({
    required String keputusan,
    required String title,
    required String hint,
  }) async {
    final ctrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          24 + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(ctx).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                'Catatan ini akan dikirim ke pemohon sebagai notifikasi.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: ctrl,
                maxLines: 3,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Alasan / Catatan *',
                  hintText: hint,
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Alasan wajib diisi.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Batal'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        if (formKey.currentState?.validate() ?? false) {
                          Navigator.pop(ctx, true);
                        }
                      },
                      child: const Text('Kirim Keputusan'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed == true) {
      await _decide(keputusan, catatan: ctrl.text.trim());
    }
    ctrl.dispose();
  }

  Future<void> _launchPhone(String noHp) async {
    final cleaned = noHp.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    await launchUrl(Uri.parse('tel:$cleaned'));
  }

  Future<void> _launchWhatsApp(String noHp) async {
    var digits = noHp.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;
    if (digits.startsWith('0')) {
      digits = '62${digits.substring(1)}';
    }
    await launchUrl(
      Uri.parse('https://wa.me/$digits'),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final dayStart = DateTimeUtils.startOfWibDay(booking.mulai);
    final daySlots = ref
            .watch(
              _daySlotsForApprovalProvider(
                (roomId: booking.roomId, dayStart: dayStart),
              ),
            )
            .asData
            ?.value ??
        const <ScheduleSlot>[];

    final lockingConflicts = ConflictUtils.findLockingConflicts(
      existingSlots: daySlots,
      roomId: booking.roomId,
      mulai: booking.mulai,
      selesai: booking.selesai,
      excludeId: booking.id,
    );

    final hasConflict = booking.flagBentrok || lockingConflicts.isNotEmpty;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final statusColors = context.statusColors;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    StatusChip(statusKey: booking.status),
                    if (hasConflict) const StatusChip(statusKey: 'bentrok'),
                  ],
                ),
                const SizedBox(height: 12),
                Text(booking.judul, style: textTheme.headlineSmall),
                const SizedBox(height: 8),

                if (hasConflict) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: statusColors.disetujuiBg,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.warning_amber_rounded,
                            color: statusColors.disetujuiFg),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            lockingConflicts.isNotEmpty
                                ? 'Bentrok dengan jadwal disetujui/diblokir: '
                                    '"${lockingConflicts.first.judul}" '
                                    '(${DateTimeUtils.formatTimeRange(lockingConflicts.first.mulai, lockingConflicts.first.selesai)}). '
                                    'Persetujuan akan ditolak server; silakan tolak atau minta revisi jadwal.'
                                : 'Permohonan ini ditandai beririsan dengan jadwal yang baru disetujui.',
                            style: textTheme.bodySmall?.copyWith(
                              color: statusColors.disetujuiFg,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Info Utama
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DetailLine(
                          icon: Icons.meeting_room_outlined,
                          label: 'Ruangan',
                          value: booking.roomNama,
                        ),
                        _DetailLine(
                          icon: Icons.schedule_rounded,
                          label: 'Waktu',
                          value: DateTimeUtils.formatDateTimeRange(
                            booking.mulai,
                            booking.selesai,
                          ),
                        ),
                        _DetailLine(
                          icon: Icons.person_outline_rounded,
                          label: 'Pemohon',
                          value: '${booking.userNama} (${booking.unitNama})',
                        ),
                        _DetailLine(
                          icon: Icons.groups_outlined,
                          label: 'Peserta',
                          value: '${booking.jumlahPeserta} orang',
                        ),
                        if (booking.kebutuhan.isNotEmpty)
                          _DetailLine(
                            icon: Icons.checklist_rounded,
                            label: 'Kebutuhan',
                            value: booking.kebutuhan.join(', '),
                          ),
                        if (booking.deskripsi.isNotEmpty)
                          _DetailLine(
                            icon: Icons.notes_rounded,
                            label: 'Deskripsi',
                            value: booking.deskripsi,
                          ),
                      ],
                    ),
                  ),
                ),

                // Kontak & Lampiran
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (booking.noHp.isNotEmpty) ...[
                      OutlinedButton.icon(
                        onPressed: () => _launchPhone(booking.noHp),
                        icon: const Icon(Icons.phone_outlined, size: 18),
                        label: Text('Telepon (${booking.noHp})'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _launchWhatsApp(booking.noHp),
                        icon: const Icon(Icons.chat_outlined, size: 18),
                        label: const Text('WhatsApp'),
                      ),
                    ],
                    if (booking.lampiranUrl != null &&
                        booking.lampiranUrl!.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () {
                          final url = booking.lampiranUrl!;
                          if (url.startsWith('data:image/')) {
                            try {
                              final bytes = base64Decode(
                                url.substring(url.indexOf(',') + 1),
                              );
                              showDialog<void>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Lampiran Surat'),
                                  content: InteractiveViewer(
                                    child: Image.memory(bytes),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: const Text('Tutup'),
                                    ),
                                  ],
                                ),
                              );
                              return;
                            } catch (_) {}
                          }
                          launchUrl(
                            Uri.parse(url),
                            mode: LaunchMode.externalApplication,
                          );
                        },
                        icon: const Icon(Icons.attach_file_rounded, size: 18),
                        label: const Text('Buka Lampiran Surat'),
                      ),
                  ],
                ),

                // Mini timeline ruangan hari itu (G3.6 & G5.3)
                const SizedBox(height: 20),
                Text(
                  'Jadwal ${booking.roomNama} — ${DateTimeUtils.formatDate(booking.mulai)}',
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: daySlots.isEmpty
                        ? Text(
                            'Belum ada jadwal lain pada hari tersebut.',
                            style: textTheme.bodySmall,
                          )
                        : Column(
                            children: daySlots.map((s) {
                              final isCurrent = s.bookingId == booking.id;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 96,
                                      child: Text(
                                        DateTimeUtils.formatTimeRange(
                                          s.mulai,
                                          s.selesai,
                                        ),
                                        style: textTheme.bodySmall?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        isCurrent
                                            ? '${s.judul} (Permohonan ini)'
                                            : s.judul,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodyMedium?.copyWith(
                                          fontSize: 14,
                                          fontWeight: isCurrent
                                              ? FontWeight.w700
                                              : FontWeight.w400,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    StatusChip(
                                      statusKey: s.status,
                                      compact: true,
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Bilah bawah melekat: [Tolak] [Revisi] [Setujui] (G5.3)
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _processing
                        ? null
                        : () => _askReasonAndDecide(
                              keputusan: 'tolak',
                              title: 'Tolak Permohonan',
                              hint: 'Tuliskan alasan penolakan...',
                            ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.error,
                      side: BorderSide(
                        color: scheme.error.withValues(alpha: 0.5),
                      ),
                    ),
                    child: const Text('Tolak'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _processing
                        ? null
                        : () => _askReasonAndDecide(
                              keputusan: 'revisi',
                              title: 'Minta Revisi',
                              hint:
                                  'Contoh: Mohon geser jam atau ganti ruangan...',
                            ),
                    child: const Text('Revisi'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed:
                        _processing ? null : () => _decide('setujui'),
                    icon: _processing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Setujui'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 10),
          SizedBox(
            width: 84,
            child: Text(label, style: textTheme.bodySmall),
          ),
          Expanded(
            child: Text(value, style: textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
