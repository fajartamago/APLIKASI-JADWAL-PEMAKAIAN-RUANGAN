import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Lencana status konsisten (ikon + teks + warna kontras >= 4,5:1 + Semantics).
/// Memenuhi aturan G2 & G5.1: status tidak pernah hanya mengandalkan warna.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.statusKey,
    this.labelOverride,
    this.compact = false,
  });

  final String statusKey;
  final String? labelOverride;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.statusColors;
    final spec = _resolve(statusKey, colors);
    final label = labelOverride ?? spec.label;

    return Semantics(
      label: 'Status: $label',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 4 : 6,
        ),
        decoration: BoxDecoration(
          color: spec.bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(spec.icon, size: compact ? 14 : 16, color: spec.fg),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: spec.fg,
                      fontWeight: FontWeight.w600,
                      fontSize: compact ? 12 : 13,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static _StatusSpec _resolve(String key, AppStatusColors c) {
    switch (key.toLowerCase()) {
      case 'tersedia':
      case 'kosong':
        return _StatusSpec(
          label: 'Tersedia',
          bg: c.tersediaBg,
          fg: c.tersediaFg,
          icon: Icons.check_circle_outline_rounded,
        );
      case 'menunggu':
        return _StatusSpec(
          label: 'Menunggu',
          bg: c.menungguBg,
          fg: c.menungguFg,
          icon: Icons.schedule_rounded,
        );
      case 'disetujui':
      case 'dipakai':
        return _StatusSpec(
          label: 'Disetujui',
          bg: c.disetujuiBg,
          fg: c.disetujuiFg,
          icon: Icons.event_busy_rounded,
        );
      case 'diblokir':
        return _StatusSpec(
          label: 'Diblokir',
          bg: c.diblokirBg,
          fg: c.diblokirFg,
          icon: Icons.block_rounded,
        );
      case 'revisi':
        return _StatusSpec(
          label: 'Perlu Revisi',
          bg: c.revisiBg,
          fg: c.revisiFg,
          icon: Icons.edit_note_rounded,
        );
      case 'ditolak':
        return _StatusSpec(
          label: 'Ditolak',
          bg: c.ditolakBg,
          fg: c.ditolakFg,
          icon: Icons.cancel_outlined,
        );
      case 'dibatalkan':
        return _StatusSpec(
          label: 'Dibatalkan',
          bg: c.dibatalkanBg,
          fg: c.dibatalkanFg,
          icon: Icons.do_not_disturb_on_outlined,
        );
      case 'selesai':
        return _StatusSpec(
          label: 'Selesai',
          bg: c.selesaiBg,
          fg: c.selesaiFg,
          icon: Icons.task_alt_rounded,
        );
      case 'bentrok':
        return _StatusSpec(
          label: 'Bentrok',
          bg: c.disetujuiBg,
          fg: c.disetujuiFg,
          icon: Icons.warning_amber_rounded,
        );
      default:
        return _StatusSpec(
          label: key,
          bg: c.diblokirBg,
          fg: c.diblokirFg,
          icon: Icons.info_outline_rounded,
        );
    }
  }
}

class _StatusSpec {
  const _StatusSpec({
    required this.label,
    required this.bg,
    required this.fg,
    required this.icon,
  });

  final String label;
  final Color bg;
  final Color fg;
  final IconData icon;
}
