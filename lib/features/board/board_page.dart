import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/conflict.dart';
import '../../core/utils/datetime_utils.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/room.dart';
import '../../data/models/schedule_slot.dart';
import '../../data/repositories/admin_repo.dart';
import '../../data/repositories/room_repo.dart';
import '../../data/repositories/schedule_repo.dart';

/// Provider jam yang dapat dioverride pada pengujian otomatis Layar TV.
final boardClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Layar Informasi TV Front Office — rute `/papan` (Bagian G4 & Aturan R8):
/// - Layar penuh 16:9, mode kios, WakelockPlus aktif.
/// - Header: logo, instansi, jam digital besar + tanggal (update tiap detik).
/// - Kiri: "SEDANG BERLANGSUNG" dengan bilah progres, sisa waktu, & gulir otomatis.
/// - Kanan: "SELANJUTNYA HARI INI" dan "RUANGAN KOSONG SAAT INI" (chip hijau).
/// - Footer: pengumuman berjalan (`settings.pengumumanTV`).
/// - Di luar `settings.tvJamAktif`: layar gelap dengan jam saja.
/// - Mendukung 5 tema × 2 mode via `settings/app` atau `?tema=biru&mode=gelap`.
/// - Aturan R8: hanya judul, unit, ruangan, jam (TIDAK ada kontak/lampiran/kebutuhan).
class BoardPage extends ConsumerStatefulWidget {
  const BoardPage({
    super.key,
    this.temaParam,
    this.modeParam,
  });

  final String? temaParam;
  final String? modeParam;

  @override
  ConsumerState<BoardPage> createState() => _BoardPageState();
}

class _BoardPageState extends ConsumerState<BoardPage> {
  late DateTime _now;
  Timer? _clockTimer;
  Timer? _pageTimer;
  int _ongoingPage = 0;
  int _lastScrollInterval = 10;

  @override
  void initState() {
    super.initState();
    _now = ref.read(boardClockProvider)();
    _enableKioskAndWakelock();

    // Update jam digital & evaluasi "sedang berlangsung" setiap 1 detik (G4).
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = ref.read(boardClockProvider)());
      }
    });

    _startAutoScrollTimer(10);
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _pageTimer?.cancel();
    _disableKioskAndWakelock();
    super.dispose();
  }

  Future<void> _enableKioskAndWakelock() async {
    try {
      await WakelockPlus.enable();
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (_) {
      // Abaikan pada environment pengujian / desktop tanpa wakelock
    }
  }

  Future<void> _disableKioskAndWakelock() async {
    try {
      await WakelockPlus.disable();
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {}
  }

  void _startAutoScrollTimer(int seconds) {
    final safeSeconds = seconds.clamp(4, 60);
    if (_pageTimer != null && _lastScrollInterval == safeSeconds) return;
    _lastScrollInterval = safeSeconds;
    _pageTimer?.cancel();
    _pageTimer = Timer.periodic(Duration(seconds: safeSeconds), (_) {
      if (mounted) {
        setState(() => _ongoingPage++);
      }
    });
  }

  bool _isWithinActiveHours(AppSettings settings, DateTime now) {
    try {
      final startMin = DateTimeUtils.parseMinutesOfDay(settings.tvJamAktifMulai);
      final endMin = DateTimeUtils.parseMinutesOfDay(settings.tvJamAktifAkhir);
      final curMin = DateTimeUtils.minutesOfWibDay(now);
      if (startMin <= endMin) {
        return curMin >= startMin && curMin < endMin;
      }
      return curMin >= startMin || curMin < endMin;
    } catch (_) {
      return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(appSettingsProvider).asData?.value ?? const AppSettings();
    final slots = ref.watch(todayApprovedScheduleProvider).asData?.value ??
        const <ScheduleSlot>[];
    final rooms =
        ref.watch(activeRoomsProvider).asData?.value ?? const <Room>[];
    final useGoogleFonts = ref.watch(useGoogleFontsProvider);

    _startAutoScrollTimer(settings.tvBergulirDetik);

    // Tentukan tema & mode (parameter URL menimpa pengaturan settings/app)
    final palette = AppThemePalette.fromKey(widget.temaParam ?? settings.tvTheme);
    final modeKey = (widget.modeParam ?? settings.tvMode).toLowerCase();
    final brightness =
        modeKey == 'gelap' ? Brightness.dark : Brightness.light;
    final boardTheme = AppTheme.build(
      palette,
      brightness,
      useGoogleFonts: useGoogleFonts,
    );

    // Di luar tvJamAktif -> layar gelap dengan jam saja (G4)
    if (!_isWithinActiveHours(settings, _now)) {
      return Theme(
        data: AppTheme.build(
          palette,
          Brightness.dark,
          useGoogleFonts: useGoogleFonts,
        ),
        child: _StandbyClockScreen(now: _now),
      );
    }

    final nowUtc = _now.toUtc();
    final ongoing = slots
        .where((s) => s.isOngoingAt(nowUtc))
        .toList()
      ..sort((a, b) => a.selesai.compareTo(b.selesai));

    final upcoming = slots
        .where(
          (s) =>
              s.statusEnum == ScheduleStatus.disetujui &&
              s.mulai.toUtc().isAfter(nowUtc),
        )
        .toList()
      ..sort((a, b) => a.mulai.compareTo(b.mulai));

    final freeRooms = rooms.where((r) {
      final live = ConflictUtils.computeRoomLiveStatus(
        roomSlots: slots,
        roomId: r.id,
        now: nowUtc,
      );
      return live.available;
    }).toList();

    return Theme(
      data: boardTheme,
      child: Builder(
        builder: (ctx) => _BoardContent(
          now: _now,
          ongoing: ongoing,
          upcoming: upcoming,
          freeRooms: freeRooms,
          announcement: settings.pengumumanTV,
          ongoingPageTick: _ongoingPage,
        ),
      ),
    );
  }
}

class _BoardContent extends StatelessWidget {
  const _BoardContent({
    required this.now,
    required this.ongoing,
    required this.upcoming,
    required this.freeRooms,
    required this.announcement,
    required this.ongoingPageTick,
  });

  final DateTime now;
  final List<ScheduleSlot> ongoing;
  final List<ScheduleSlot> upcoming;
  final List<Room> freeRooms;
  final String announcement;
  final int ongoingPageTick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final statusColors = context.statusColors;
    final width = MediaQuery.sizeOf(context).width;
    final isLargeTv = width >= 1200;

    // Paging otomatis kartu sedang berlangsung (2 kartu per halaman di layar 1080p)
    const perPage = 2;
    final totalPages =
        ongoing.isEmpty ? 1 : ((ongoing.length - 1) ~/ perPage) + 1;
    final pageIndex = ongoingPageTick % totalPages;
    final startIdx = pageIndex * perPage;
    final visibleOngoing = ongoing.isEmpty
        ? const <ScheduleSlot>[]
        : ongoing.sublist(
            startIdx,
            (startIdx + perPage).clamp(0, ongoing.length),
          );

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            // HEADER TV
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isLargeTv ? 36 : 16,
                vertical: isLargeTv ? 20 : 12,
              ),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant, width: 1.5),
                ),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset(
                      'assets/images/logo_bkn.png',
                      width: isLargeTv ? 64 : 44,
                      height: isLargeTv ? 64 : 44,
                      errorBuilder: (_, _, _) => Container(
                        width: isLargeTv ? 64 : 44,
                        height: isLargeTv ? 64 : 44,
                        color: scheme.primary,
                        child: Icon(
                          Icons.meeting_room_rounded,
                          color: scheme.onPrimary,
                          size: isLargeTv ? 34 : 24,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: isLargeTv ? 20 : 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'KANTOR REGIONAL II BKN SURABAYA',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleLarge?.copyWith(
                            fontSize: isLargeTv ? 26 : 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: scheme.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Jadwal Pemakaian Ruangan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyLarge?.copyWith(
                            fontSize: isLargeTv ? 20 : 14,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${DateTimeUtils.formatClockSeconds(now)} WIB',
                        style: textTheme.headlineMedium?.copyWith(
                          fontSize: isLargeTv ? 40 : 22,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        DateTimeUtils.formatFullDate(now),
                        style: textTheme.bodyMedium?.copyWith(
                          fontSize: isLargeTv ? 18 : 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // KONTEN UTAMA 2 KOLOM (kiri: Sedang Berlangsung, kanan: Selanjutnya + Kosong)
            Expanded(
              child: Padding(
                padding: EdgeInsets.all(isLargeTv ? 28 : 14),
                child: isLargeTv
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: 7,
                            child: _buildOngoingColumn(
                              context,
                              visibleOngoing: visibleOngoing,
                              totalOngoing: ongoing.length,
                              pageIndex: pageIndex,
                              totalPages: totalPages,
                              isLargeTv: true,
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 5,
                            child: _buildRightColumn(
                              context,
                              upcoming: upcoming,
                              freeRooms: freeRooms,
                              statusColors: statusColors,
                              isLargeTv: true,
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        children: [
                          _buildOngoingColumn(
                            context,
                            visibleOngoing: visibleOngoing,
                            totalOngoing: ongoing.length,
                            pageIndex: pageIndex,
                            totalPages: totalPages,
                            isLargeTv: false,
                          ),
                          const SizedBox(height: 16),
                          _buildRightColumn(
                            context,
                            upcoming: upcoming,
                            freeRooms: freeRooms,
                            statusColors: statusColors,
                            isLargeTv: false,
                          ),
                        ],
                      ),
              ),
            ),

            // FOOTER: PENGUMUMAN BERJALAN (G4)
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: isLargeTv ? 32 : 16,
                vertical: isLargeTv ? 14 : 10,
              ),
              color: scheme.primary,
              child: Row(
                children: [
                  Icon(
                    Icons.campaign_rounded,
                    color: scheme.onPrimary,
                    size: isLargeTv ? 26 : 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MarqueeText(
                      text: announcement.isNotEmpty
                          ? announcement
                          : 'Selamat datang di Kantor Regional II BKN Surabaya.',
                      style: textTheme.titleMedium?.copyWith(
                        color: scheme.onPrimary,
                        fontSize: isLargeTv ? 20 : 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOngoingColumn(
    BuildContext context, {
    required List<ScheduleSlot> visibleOngoing,
    required int totalOngoing,
    required int pageIndex,
    required int totalPages,
    required bool isLargeTv,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final statusColors = context.statusColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: statusColors.disetujuiFg,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'SEDANG BERLANGSUNG ($totalOngoing)',
                style: textTheme.titleLarge?.copyWith(
                  fontSize: isLargeTv ? 22 : 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            if (totalPages > 1)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(
                  totalPages,
                  (i) => Container(
                    margin: const EdgeInsets.only(left: 6),
                    width: i == pageIndex ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == pageIndex
                          ? scheme.primary
                          : scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (visibleOngoing.isEmpty)
          Expanded(
            flex: isLargeTv ? 1 : 0,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.event_available_rounded,
                      size: isLargeTv ? 72 : 48,
                      color: statusColors.tersediaFg,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Tidak ada kegiatan yang sedang berlangsung saat ini',
                      textAlign: TextAlign.center,
                      style: textTheme.headlineSmall?.copyWith(
                        fontSize: isLargeTv ? 28 : 18,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          for (final slot in visibleOngoing)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _OngoingBoardCard(
                slot: slot,
                now: now,
                isLargeTv: isLargeTv,
              ),
            ),
      ],
    );
  }

  Widget _buildRightColumn(
    BuildContext context, {
    required List<ScheduleSlot> upcoming,
    required List<Room> freeRooms,
    required AppStatusColors statusColors,
    required bool isLargeTv,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'SELANJUTNYA HARI INI',
          style: textTheme.titleLarge?.copyWith(
            fontSize: isLargeTv ? 20 : 15,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: upcoming.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'Tidak ada jadwal lanjutan untuk hari ini.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : Column(
                    children: upcoming.take(5).map((s) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                DateTimeUtils.formatTime(s.mulai),
                                style: textTheme.titleMedium?.copyWith(
                                  fontSize: isLargeTv ? 18 : 14,
                                  color: scheme.onPrimaryContainer,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.judul,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleMedium?.copyWith(
                                      fontSize: isLargeTv ? 20 : 15,
                                    ),
                                  ),
                                  Text(
                                    '${s.roomNama} • ${s.unitNama}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.bodySmall?.copyWith(
                                      fontSize: isLargeTv ? 15 : 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'RUANGAN KOSONG SAAT INI (${freeRooms.length})',
          style: textTheme.titleLarge?.copyWith(
            fontSize: isLargeTv ? 20 : 15,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: freeRooms.isEmpty
                ? Text(
                    'Seluruh ruangan sedang digunakan.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: freeRooms.take(12).map((r) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: statusColors.tersediaBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_outline_rounded,
                              size: isLargeTv ? 18 : 15,
                              color: statusColors.tersediaFg,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              r.nama,
                              style: textTheme.bodySmall?.copyWith(
                                color: statusColors.tersediaFg,
                                fontSize: isLargeTv ? 16 : 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ),
      ],
    );
  }
}

class _OngoingBoardCard extends StatelessWidget {
  const _OngoingBoardCard({
    required this.slot,
    required this.now,
    required this.isLargeTv,
  });

  final ScheduleSlot slot;
  final DateTime now;
  final bool isLargeTv;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final totalMs =
        slot.selesai.toUtc().difference(slot.mulai.toUtc()).inMilliseconds;
    final elapsedMs = now.toUtc().difference(slot.mulai.toUtc()).inMilliseconds;
    final progress = totalMs <= 0 ? 0.0 : (elapsedMs / totalMs).clamp(0.0, 1.0);
    final remaining = slot.selesai.toUtc().difference(now.toUtc());

    return Card(
      child: Padding(
        padding: EdgeInsets.all(isLargeTv ? 26 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isLargeTv ? 16 : 12,
                    vertical: isLargeTv ? 8 : 5,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    slot.roomNama,
                    style: textTheme.titleLarge?.copyWith(
                      fontSize: isLargeTv ? 24 : 15,
                      fontWeight: FontWeight.w800,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '${DateTimeUtils.formatTimeRange(slot.mulai, slot.selesai)} WIB',
                  style: textTheme.titleMedium?.copyWith(
                    fontSize: isLargeTv ? 22 : 14,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
            SizedBox(height: isLargeTv ? 16 : 10),
            // Judul kegiatan >= 32 sp di 1080p sesuai Bagian G4!
            Text(
              slot.judul,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.headlineMedium?.copyWith(
                fontSize: isLargeTv ? 34 : 20,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            SizedBox(height: isLargeTv ? 10 : 6),
            Row(
              children: [
                Icon(
                  Icons.apartment_rounded,
                  size: isLargeTv ? 22 : 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    slot.unitNama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      fontSize: isLargeTv ? 20 : 14,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Text(
                  DateTimeUtils.formatRemaining(remaining),
                  style: textTheme.titleMedium?.copyWith(
                    fontSize: isLargeTv ? 18 : 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
            SizedBox(height: isLargeTv ? 16 : 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: isLargeTv ? 10 : 6,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Layar standby gelap di luar `settings.tvJamAktif` (Bagian G4).
class _StandbyClockScreen extends StatelessWidget {
  const _StandbyClockScreen({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: const Color(0xFF071112),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'KANTOR REGIONAL II BKN SURABAYA',
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(
                  color: const Color(0xFF7ED6D0).withValues(alpha: 0.8),
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                DateTimeUtils.formatClockSeconds(now),
                style: textTheme.displayLarge?.copyWith(
                  fontSize: 92,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFE6F3F2),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${DateTimeUtils.formatFullDate(now)} • WIB',
                style: textTheme.headlineSmall?.copyWith(
                  color: const Color(0xFF9DB8B6),
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Teks pengumuman berjalan lembut pada footer layar TV.
class _MarqueeText extends StatefulWidget {
  const _MarqueeText({required this.text, this.style});

  final String text;
  final TextStyle? style;

  @override
  State<_MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<_MarqueeText> {
  final _scrollCtrl = ScrollController();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!_scrollCtrl.hasClients) return;
      final max = _scrollCtrl.position.maxScrollExtent;
      if (max <= 0) return;
      final next = _scrollCtrl.offset + 1.5;
      if (next >= max) {
        _scrollCtrl.jumpTo(0);
      } else {
        _scrollCtrl.jumpTo(next);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: _scrollCtrl,
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: Row(
        children: [
          Text(widget.text, style: widget.style),
          const SizedBox(width: 80),
          Text(widget.text, style: widget.style),
        ],
      ),
    );
  }
}
