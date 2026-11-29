import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/conflict.dart';
import '../../core/utils/datetime_utils.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/status_chip.dart';
import '../../data/models/room.dart';
import '../../data/models/schedule_slot.dart';

enum ScheduleViewMode { hari, minggu, bulan, agenda }

/// Widget kalender dan jadwal ruangan lengkap (G3.3 & G5.3):
/// - Strip tanggal 14 hari + tombol "Lihat bulan" (bottom sheet TableCalendar).
/// - Tab Hari | Minggu | Bulan | Agenda.
/// - Timeline jam dari jamBuka hingga jamTutup dengan blok berwarna sesuai G5.1.
/// - Aturan R2 & G5.5: slot `disetujui` dan `diblokir` TIDAK dapat dipilih untuk peminjaman.
class RoomScheduleCalendar extends StatefulWidget {
  const RoomScheduleCalendar({
    super.key,
    required this.room,
    required this.slots,
    required this.selectedDay,
    required this.onSelectedDayChanged,
    required this.onEmptySlotTapped,
    this.initialMode = ScheduleViewMode.hari,
  });

  final Room room;
  final List<ScheduleSlot> slots;
  final DateTime selectedDay;
  final ValueChanged<DateTime> onSelectedDayChanged;
  final void Function(DateTime start, DateTime end) onEmptySlotTapped;
  final ScheduleViewMode initialMode;

  @override
  State<RoomScheduleCalendar> createState() => _RoomScheduleCalendarState();
}

class _RoomScheduleCalendarState extends State<RoomScheduleCalendar> {
  late ScheduleViewMode _mode;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  List<ScheduleSlot> _slotsForWibDay(DateTime dayUtc) {
    final dayStart = DateTimeUtils.startOfWibDay(dayUtc);
    final dayEnd = DateTimeUtils.endOfWibDay(dayUtc);
    return widget.slots.where((s) {
      return ConflictUtils.hasOverlap(
        mulaiA: dayStart,
        selesaiA: dayEnd,
        mulaiB: s.mulai,
        selesaiB: s.selesai,
      );
    }).toList()
      ..sort((a, b) => a.mulai.compareTo(b.mulai));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final statusColors = context.statusColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header bagian Jadwal + tombol Lihat bulan
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text('Jadwal Ruangan', style: textTheme.titleLarge),
            TextButton.icon(
              onPressed: () => _openMonthBottomSheet(context),
              icon: const Icon(Icons.calendar_month_outlined, size: 18),
              label: const Text('Lihat bulan'),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Legenda warna + ikon (G2: tidak hanya warna)
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _LegendItem(
              bg: statusColors.tersediaBg,
              fg: statusColors.tersediaFg,
              icon: Icons.check_circle_outline_rounded,
              label: 'Kosong',
            ),
            _LegendItem(
              bg: statusColors.menungguBg,
              fg: statusColors.menungguFg,
              icon: Icons.schedule_rounded,
              label: 'Menunggu',
            ),
            _LegendItem(
              bg: statusColors.disetujuiBg,
              fg: statusColors.disetujuiFg,
              icon: Icons.event_busy_rounded,
              label: 'Disetujui',
            ),
            _LegendItem(
              bg: statusColors.diblokirBg,
              fg: statusColors.diblokirFg,
              icon: Icons.block_rounded,
              label: 'Diblokir',
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Pemilih tampilan: Hari | Minggu | Bulan | Agenda (pas di 360 dp tanpa terpotong)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in const [
              (ScheduleViewMode.hari, 'Hari'),
              (ScheduleViewMode.minggu, 'Minggu'),
              (ScheduleViewMode.bulan, 'Bulan'),
              (ScheduleViewMode.agenda, 'Agenda'),
            ])
              ChoiceChip(
                label: Text(item.$2),
                selected: _mode == item.$1,
                onSelected: (_) => setState(() => _mode = item.$1),
              ),
          ],
        ),
        const SizedBox(height: 14),

        // Strip tanggal horizontal 14 hari (pada mode Hari & Minggu)
        if (_mode == ScheduleViewMode.hari ||
            _mode == ScheduleViewMode.minggu) ...[
          _FourteenDayStrip(
            selectedDay: widget.selectedDay,
            slots: widget.slots,
            onSelected: widget.onSelectedDayChanged,
          ),
          const SizedBox(height: 14),
        ],

        // Konten sesuai mode aktif
        Material(
          color: scheme.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: switch (_mode) {
              ScheduleViewMode.hari => _DayTimelineView(
                  room: widget.room,
                  selectedDay: widget.selectedDay,
                  daySlots: _slotsForWibDay(widget.selectedDay),
                  onEmptySlotTapped: widget.onEmptySlotTapped,
                  onSlotTapped: (slot) => _showSlotDetailSheet(context, slot),
                ),
              ScheduleViewMode.minggu => _WeekTimelineView(
                  room: widget.room,
                  selectedDay: widget.selectedDay,
                  allSlots: widget.slots,
                  onDaySelected: (day) {
                    widget.onSelectedDayChanged(day);
                    setState(() => _mode = ScheduleViewMode.hari);
                  },
                  onSlotTapped: (slot) => _showSlotDetailSheet(context, slot),
                ),
              ScheduleViewMode.bulan => _MonthCalendarView(
                  selectedDay: widget.selectedDay,
                  allSlots: widget.slots,
                  onDaySelected: (day) {
                    widget.onSelectedDayChanged(day);
                  },
                  onSlotTapped: (slot) => _showSlotDetailSheet(context, slot),
                ),
              ScheduleViewMode.agenda => _AgendaListView(
                  allSlots: widget.slots,
                  onSlotTapped: (slot) => _showSlotDetailSheet(context, slot),
                ),
            },
          ),
        ),
      ],
    );
  }

  Future<void> _openMonthBottomSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Kalender Bulanan',
                style: Theme.of(ctx).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              _MonthCalendarView(
                selectedDay: widget.selectedDay,
                allSlots: widget.slots,
                onDaySelected: (day) {
                  widget.onSelectedDayChanged(day);
                  Navigator.pop(ctx);
                },
                onSlotTapped: (slot) {
                  Navigator.pop(ctx);
                  _showSlotDetailSheet(context, slot);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showSlotDetailSheet(
    BuildContext context,
    ScheduleSlot slot,
  ) async {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusChip(statusKey: slot.status),
                const Spacer(),
                Text(
                  slot.roomNama,
                  style: textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(slot.judul, style: textTheme.headlineSmall),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.apartment_rounded,
                    size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    slot.unitNama.isNotEmpty
                        ? slot.unitNama
                        : 'Administrasi Ruangan',
                    style: textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.schedule_rounded,
                    size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    DateTimeUtils.formatDateTimeRange(slot.mulai, slot.selesai),
                    style: textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            if (slot.statusEnum.isLocked) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(Icons.lock_outline_rounded,
                        size: 18, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        slot.statusEnum == ScheduleStatus.diblokir
                            ? 'Waktu ini diblokir oleh admin dan tidak dapat dipilih.'
                            : 'Slot ini sudah disetujui dan terkunci. Pilih waktu lain yang masih kosong.',
                        style: textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.bg,
    required this.fg,
    required this.icon,
    required this.label,
  });

  final Color bg;
  final Color fg;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: fg,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Strip tanggal horizontal 14 hari ke depan sesuai G5.3.
class _FourteenDayStrip extends StatelessWidget {
  const _FourteenDayStrip({
    required this.selectedDay,
    required this.slots,
    required this.onSelected,
  });

  final DateTime selectedDay;
  final List<ScheduleSlot> slots;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusColors = context.statusColors;
    final todayStart = DateTimeUtils.startOfWibDay(DateTime.now());
    final days = List.generate(
      14,
      (i) => todayStart.add(Duration(days: i)),
    );

    return SizedBox(
      height: 88,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (ctx, i) {
          final day = days[i];
          final wib = DateTimeUtils.toWib(day);
          final isSelected = DateTimeUtils.isSameWibDay(day, selectedDay);

          final dayStart = DateTimeUtils.startOfWibDay(day);
          final dayEnd = DateTimeUtils.endOfWibDay(day);
          final daySlots = slots.where(
            (s) => ConflictUtils.hasOverlap(
              mulaiA: dayStart,
              selesaiA: dayEnd,
              mulaiB: s.mulai,
              selesaiB: s.selesai,
            ),
          );
          final hasLocked = daySlots.any((s) => s.statusEnum.isLocked);
          final hasPending =
              daySlots.any((s) => s.statusEnum == ScheduleStatus.menunggu);

          return Semantics(
            button: true,
            selected: isSelected,
            label: DateTimeUtils.formatFullDate(day),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                HapticFeedback.selectionClick();
                onSelected(day);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 66,
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                decoration: BoxDecoration(
                  color:
                      isSelected ? scheme.primary : scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color:
                        isSelected ? scheme.primary : scheme.outlineVariant,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      DateFormat('E', 'id_ID').format(wib),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            color: isSelected
                                ? scheme.onPrimary.withValues(alpha: 0.9)
                                : scheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${wib.day}',
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                            color: isSelected
                                ? scheme.onPrimary
                                : scheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (hasLocked)
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? scheme.onPrimary
                                  : statusColors.disetujuiFg,
                              shape: BoxShape.circle,
                            ),
                          ),
                        if (hasLocked && hasPending) const SizedBox(width: 3),
                        if (hasPending)
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? scheme.onPrimary.withValues(alpha: 0.75)
                                  : statusColors.menungguFg,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Timeline harian dari `room.jamBuka` sampai `room.jamTutup` dalam slot per jam.
/// Slot yang beririsan dengan `disetujui`/`diblokir` tampil merah/abu dan TIDAK dapat
/// diketuk untuk meminjam (Aturan R2 & G5.5).
class _DayTimelineView extends StatelessWidget {
  const _DayTimelineView({
    required this.room,
    required this.selectedDay,
    required this.daySlots,
    required this.onEmptySlotTapped,
    required this.onSlotTapped,
  });

  final Room room;
  final DateTime selectedDay;
  final List<ScheduleSlot> daySlots;
  final void Function(DateTime start, DateTime end) onEmptySlotTapped;
  final ValueChanged<ScheduleSlot> onSlotTapped;

  @override
  Widget build(BuildContext context) {
    final openMin = DateTimeUtils.parseMinutesOfDay(room.jamBuka);
    final closeMin = DateTimeUtils.parseMinutesOfDay(room.jamTutup);
    final startHour = openMin ~/ 60;
    final endHour = (closeMin + 59) ~/ 60;
    final wibDay = DateTimeUtils.toWib(selectedDay);
    final scheme = Theme.of(context).colorScheme;
    final statusColors = context.statusColors;
    final textTheme = Theme.of(context).textTheme;

    final hours = [for (var h = startHour; h < endHour; h++) h];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            DateTimeUtils.formatFullDate(selectedDay),
            style: textTheme.titleMedium,
          ),
        ),
        for (final h in hours)
          Builder(
            builder: (ctx) {
              final slotStartMin = (h * 60).clamp(openMin, closeMin);
              final slotEndMin = ((h + 1) * 60).clamp(openMin, closeMin);
              final slotStart = DateTimeUtils.fromWib(
                wibDay.year,
                wibDay.month,
                wibDay.day,
                slotStartMin ~/ 60,
                slotStartMin % 60,
              );
              final slotEnd = DateTimeUtils.fromWib(
                wibDay.year,
                wibDay.month,
                wibDay.day,
                slotEndMin ~/ 60,
                slotEndMin % 60,
              );

              final locking = ConflictUtils.findLockingConflicts(
                existingSlots: daySlots,
                roomId: room.id,
                mulai: slotStart,
                selesai: slotEnd,
              );
              final pending = ConflictUtils.findPendingOverlaps(
                existingSlots: daySlots,
                roomId: room.id,
                mulai: slotStart,
                selesai: slotEnd,
              );

              final isLocked = locking.isNotEmpty;
              final primaryLock = isLocked ? locking.first : null;
              final primaryPending = pending.isNotEmpty ? pending.first : null;

              Color bgColor;
              Color fgColor;
              IconData icon;
              String title;
              String subtitle;

              if (primaryLock != null) {
                final isBlocked =
                    primaryLock.statusEnum == ScheduleStatus.diblokir;
                bgColor =
                    isBlocked ? statusColors.diblokirBg : statusColors.disetujuiBg;
                fgColor =
                    isBlocked ? statusColors.diblokirFg : statusColors.disetujuiFg;
                icon = isBlocked
                    ? Icons.block_rounded
                    : Icons.event_busy_rounded;
                title = primaryLock.judul;
                subtitle =
                    '${DateTimeUtils.formatTimeRange(primaryLock.mulai, primaryLock.selesai)} • ${primaryLock.unitNama}';
              } else if (primaryPending != null) {
                bgColor = statusColors.menungguBg;
                fgColor = statusColors.menungguFg;
                icon = Icons.schedule_rounded;
                title = '${primaryPending.judul} (Menunggu)';
                subtitle =
                    '${DateTimeUtils.formatTimeRange(primaryPending.mulai, primaryPending.selesai)} • Belum mengunci slot';
              } else {
                bgColor = statusColors.tersediaBg.withValues(alpha: 0.55);
                fgColor = statusColors.tersediaFg;
                icon = Icons.add_circle_outline_rounded;
                title = 'Tersedia';
                subtitle = 'Ketuk untuk ajukan pada jam ini';
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 62,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          DateTimeUtils.formatTime(slotStart),
                          style: textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Semantics(
                        enabled: !isLocked,
                        button: !isLocked,
                        label:
                            'Jam ${DateTimeUtils.formatTime(slotStart)} sampai ${DateTimeUtils.formatTime(slotEnd)}, $title',
                        child: Material(
                          color: bgColor,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            // Aturan R2 & G5.5: slot disetujui/diblokir tidak bisa diketuk untuk meminjam!
                            onTap: isLocked
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    onEmptySlotTapped(slotStart, slotEnd);
                                  },
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 54),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(icon, size: 18, color: fgColor),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: textTheme.bodyMedium?.copyWith(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: fgColor,
                                            ),
                                          ),
                                          Text(
                                            subtitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: textTheme.bodySmall?.copyWith(
                                              fontSize: 12,
                                              color: fgColor.withValues(
                                                alpha: 0.85,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (primaryLock != null)
                                      IconButton(
                                        tooltip: 'Lihat info jadwal',
                                        onPressed: () =>
                                            onSlotTapped(primaryLock),
                                        icon: Icon(
                                          Icons.info_outline_rounded,
                                          size: 18,
                                          color: fgColor,
                                        ),
                                      )
                                    else if (primaryPending != null)
                                      IconButton(
                                        tooltip: 'Lihat info pengajuan menunggu',
                                        onPressed: () =>
                                            onSlotTapped(primaryPending),
                                        icon: Icon(
                                          Icons.info_outline_rounded,
                                          size: 18,
                                          color: fgColor,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Tampilan mingguan 7 hari mulai dari Senin pada minggu [selectedDay].
class _WeekTimelineView extends StatelessWidget {
  const _WeekTimelineView({
    required this.room,
    required this.selectedDay,
    required this.allSlots,
    required this.onDaySelected,
    required this.onSlotTapped,
  });

  final Room room;
  final DateTime selectedDay;
  final List<ScheduleSlot> allSlots;
  final ValueChanged<DateTime> onDaySelected;
  final ValueChanged<ScheduleSlot> onSlotTapped;

  @override
  Widget build(BuildContext context) {
    final wib = DateTimeUtils.toWib(selectedDay);
    final mondayWib = wib.subtract(Duration(days: wib.weekday - 1));
    final weekDays = List.generate(
      7,
      (i) => DateTimeUtils.fromWib(
        mondayWib.year,
        mondayWib.month,
        mondayWib.day + i,
      ),
    );
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in weekDays) ...[
          Builder(
            builder: (ctx) {
              final dayStart = DateTimeUtils.startOfWibDay(day);
              final dayEnd = DateTimeUtils.endOfWibDay(day);
              final slots = allSlots
                  .where(
                    (s) => ConflictUtils.hasOverlap(
                      mulaiA: dayStart,
                      selesaiA: dayEnd,
                      mulaiB: s.mulai,
                      selesaiB: s.selesai,
                    ),
                  )
                  .toList()
                ..sort((a, b) => a.mulai.compareTo(b.mulai));

              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onDaySelected(day),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 84,
                        child: Text(
                          DateFormat('E, dd MMM', 'id_ID')
                              .format(DateTimeUtils.toWib(day)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            fontWeight: DateTimeUtils.isSameWibDay(
                                    day, selectedDay)
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: DateTimeUtils.isSameWibDay(day, selectedDay)
                                ? scheme.primary
                                : scheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: slots.isEmpty
                            ? Text(
                                'Tersedia sepanjang jam operasional',
                                style: textTheme.bodySmall?.copyWith(
                                  color: context.statusColors.tersediaFg,
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: slots.map((s) {
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: GestureDetector(
                                      onTap: () => onSlotTapped(s),
                                      child: StatusChip(
                                        statusKey: s.status,
                                        labelOverride:
                                            '${DateTimeUtils.formatTimeRange(s.mulai, s.selesai)} • ${s.judul}',
                                        compact: true,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const Divider(),
        ],
      ],
    );
  }
}

/// Kalender bulanan memakai `table_calendar` + daftar kegiatan hari terpilih.
class _MonthCalendarView extends StatelessWidget {
  const _MonthCalendarView({
    required this.selectedDay,
    required this.allSlots,
    required this.onDaySelected,
    required this.onSlotTapped,
  });

  final DateTime selectedDay;
  final List<ScheduleSlot> allSlots;
  final ValueChanged<DateTime> onDaySelected;
  final ValueChanged<ScheduleSlot> onSlotTapped;

  List<ScheduleSlot> _eventsForDay(DateTime day) {
    final dayUtc = DateTimeUtils.fromWib(day.year, day.month, day.day);
    final start = DateTimeUtils.startOfWibDay(dayUtc);
    final end = DateTimeUtils.endOfWibDay(dayUtc);
    return allSlots
        .where(
          (s) => ConflictUtils.hasOverlap(
            mulaiA: start,
            selesaiA: end,
            mulaiB: s.mulai,
            selesaiB: s.selesai,
          ),
        )
        .toList()
      ..sort((a, b) => a.mulai.compareTo(b.mulai));
  }

  @override
  Widget build(BuildContext context) {
    final focusedWib = DateTimeUtils.toWib(selectedDay);
    final focusedDate =
        DateTime(focusedWib.year, focusedWib.month, focusedWib.day);
    final scheme = Theme.of(context).colorScheme;
    final dayEvents = _eventsForDay(focusedDate);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TableCalendar<ScheduleSlot>(
          locale: 'id_ID',
          firstDay: DateTime(2025, 1, 1),
          lastDay: DateTime(2030, 12, 31),
          focusedDay: focusedDate,
          selectedDayPredicate: (d) => isSameDay(d, focusedDate),
          eventLoader: _eventsForDay,
          headerStyle: const HeaderStyle(
            formatButtonVisible: false,
            titleCentered: true,
          ),
          calendarStyle: CalendarStyle(
            selectedDecoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
            ),
            todayDecoration: BoxDecoration(
              color: scheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            todayTextStyle: TextStyle(
              color: scheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
            markerDecoration: BoxDecoration(
              color: context.statusColors.disetujuiFg,
              shape: BoxShape.circle,
            ),
          ),
          onDaySelected: (sel, _) {
            onDaySelected(DateTimeUtils.fromWib(sel.year, sel.month, sel.day));
          },
        ),
        const Divider(),
        const SizedBox(height: 10),
        if (dayEvents.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Tidak ada jadwal pada ${DateTimeUtils.formatDate(selectedDay)}.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          ...dayEvents.map(
            (s) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.judul),
              subtitle: Text(
                '${DateTimeUtils.formatTimeRange(s.mulai, s.selesai)} WIB • ${s.unitNama}',
              ),
              trailing: StatusChip(statusKey: s.status, compact: true),
              onTap: () => onSlotTapped(s),
            ),
          ),
      ],
    );
  }
}

/// Tab Agenda: daftar agenda mendatang ruangan (G3.3).
class _AgendaListView extends StatelessWidget {
  const _AgendaListView({
    required this.allSlots,
    required this.onSlotTapped,
  });

  final List<ScheduleSlot> allSlots;
  final ValueChanged<ScheduleSlot> onSlotTapped;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc();
    final upcoming = allSlots
        .where((s) => s.selesai.toUtc().isAfter(now))
        .toList()
      ..sort((a, b) => a.mulai.compareTo(b.mulai));

    if (upcoming.isEmpty) {
      return const EmptyState(
        icon: Icons.event_available_rounded,
        title: 'Belum ada agenda mendatang',
        subtitle: 'Ruangan ini masih kosong untuk jadwal mendatang.',
      );
    }

    return Column(
      children: [
        for (var i = 0; i < upcoming.length; i++) ...[
          if (i > 0) const Divider(),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(vertical: 4),
            title: Text(
              upcoming[i].judul,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text(
              '${DateTimeUtils.formatDateTimeRange(upcoming[i].mulai, upcoming[i].selesai)}\n${upcoming[i].unitNama}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            isThreeLine: true,
            trailing: StatusChip(statusKey: upcoming[i].status, compact: true),
            onTap: () => onSlotTapped(upcoming[i]),
          ),
        ],
      ],
    );
  }
}
