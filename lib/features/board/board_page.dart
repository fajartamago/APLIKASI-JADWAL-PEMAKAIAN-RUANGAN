import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/conflict.dart';
import '../../core/utils/datetime_utils.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/room.dart';
import '../../data/models/schedule_slot.dart';
import '../../data/repositories/admin_repo.dart';
import '../../data/repositories/auth_repo.dart';
import '../../data/repositories/room_repo.dart';
import '../../data/repositories/schedule_repo.dart';

/// Provider jam yang dapat dioverride pada pengujian otomatis Layar TV.
final boardClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Layar Informasi TV Front Office — rute `/papan` (Bagian G4 & Aturan R8):
/// - Layar penuh 16:9, mode kios, WakelockPlus aktif.
/// - Header bersih: logo, instansi, judul besar biru instansi, jam WIB besar & tanggal lengkap, garis pemisah biru.
/// - Kiri (~63%): "SEDANG BERLANGSUNG" + jumlah kegiatan, kartu 3 zona (panel ruangan lembut | judul & unit | jam & sisa waktu hijau) + bilah progres menyatu di tepi bawah.
/// - Kanan (~37%): "SELANJUTNYA HARI INI" (daftar ringkas rapi) & "RUANGAN KOSONG SAAT INI" (chip pil berbingkai biru).
/// - Footer: bar terang dengan lencana `INFO` biru + teks pengumuman (statis bila muat, gulir otomatis bila panjang).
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

    // Update jam & evaluasi "sedang berlangsung" setiap 1 detik (G4).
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

  Future<void> _confirmLogout(BuildContext ctx) async {
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Keluar dari Layar TV?'),
        content: const Text(
          'Sesi akun Layar TV akan diakhiri dan Anda akan kembali ke halaman login.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Batal'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogCtx, true),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _disableKioskAndWakelock();
    await ref.read(authRepoProvider).signOut();
    if (mounted) {
      try {
        context.go('/login');
      } catch (_) {}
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
        child: Builder(
          builder: (ctx) => _StandbyClockScreen(
            now: _now,
            onLogout: () => _confirmLogout(ctx),
          ),
        ),
      );
    }

    final nowUtc = _now.toUtc();
    final ongoing = slots
        .where((s) => s.isOngoingAt(nowUtc))
        .toList()
      ..sort((a, b) => a.mulai.compareTo(b.mulai));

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
          onLogout: () => _confirmLogout(ctx),
        ),
      ),
    );
  }
}

/// Token warna turunan yang menjaga tampilan Papan TV tetap tajam di semua 5 tema × 2 mode.
class _BoardPaletteTokens {
  const _BoardPaletteTokens({
    required this.canvasBg,
    required this.headerBg,
    required this.cardBg,
    required this.roomPanelBg,
    required this.pillBg,
    required this.cardBorder,
    required this.divider,
    required this.progressTrack,
    required this.footerBg,
    required this.greenAccent,
    required this.isDark,
  });

  final Color canvasBg;
  final Color headerBg;
  final Color cardBg;
  final Color roomPanelBg;
  final Color pillBg;
  final Color cardBorder;
  final Color divider;
  final Color progressTrack;
  final Color footerBg;
  final Color greenAccent;
  final bool isDark;

  factory _BoardPaletteTokens.of(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusColors = context.statusColors;
    final isDark = theme.brightness == Brightness.dark;

    if (isDark) {
      return _BoardPaletteTokens(
        canvasBg: scheme.surface,
        headerBg: scheme.surfaceContainerLow,
        cardBg: scheme.surfaceContainer,
        roomPanelBg: scheme.primaryContainer.withValues(alpha: 0.35),
        pillBg: scheme.primaryContainer.withValues(alpha: 0.32),
        cardBorder: scheme.outlineVariant,
        divider: scheme.outlineVariant.withValues(alpha: 0.65),
        progressTrack: scheme.surfaceContainerHighest,
        footerBg: scheme.surfaceContainerLow,
        greenAccent: statusColors.tersediaFg,
        isDark: true,
      );
    }

    return _BoardPaletteTokens(
      canvasBg: Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.045),
        const Color(0xFFFFFFFF),
      ),
      headerBg: const Color(0xFFFFFFFF),
      cardBg: const Color(0xFFFFFFFF),
      roomPanelBg: Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.085),
        const Color(0xFFFFFFFF),
      ),
      pillBg: Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.085),
        const Color(0xFFFFFFFF),
      ),
      cardBorder: Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.14),
        const Color(0xFFFFFFFF),
      ),
      divider: Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.09),
        const Color(0xFFFFFFFF),
      ),
      progressTrack: Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.14),
        const Color(0xFFFFFFFF),
      ),
      footerBg: Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.06),
        const Color(0xFFFFFFFF),
      ),
      greenAccent: const Color(0xFF1F8A4C),
      isDark: false,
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
    required this.onLogout,
  });

  final DateTime now;
  final List<ScheduleSlot> ongoing;
  final List<ScheduleSlot> upcoming;
  final List<Room> freeRooms;
  final String announcement;
  final int ongoingPageTick;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final colors = _BoardPaletteTokens.of(context);
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= 900;
    final scale = isWide
        ? math.min(size.width / 1366, size.height / 768).clamp(0.78, 1.28)
        : 1.0;

    // Paging otomatis kartu sedang berlangsung (3 kartu per halaman sesuai tata letak TV 16:9)
    const perPage = 3;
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
      backgroundColor: colors.canvasBg,
      body: SafeArea(
        child: Column(
          children: [
            // HEADER TV
            _BoardHeader(
              now: now,
              colors: colors,
              isWide: isWide,
              scale: scale,
              onLogout: onLogout,
            ),

            // KONTEN UTAMA 2 KOLOM (kiri ~63%: Sedang Berlangsung, kanan ~37%: Selanjutnya + Kosong)
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isWide ? 36 * scale : 16,
                  vertical: isWide ? 22 * scale : 14,
                ),
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: 63,
                            child: _buildOngoingColumn(
                              context,
                              colors: colors,
                              visibleOngoing: visibleOngoing,
                              totalOngoing: ongoing.length,
                              pageIndex: pageIndex,
                              totalPages: totalPages,
                              isWide: true,
                              scale: scale,
                            ),
                          ),
                          SizedBox(width: 28 * scale),
                          Expanded(
                            flex: 37,
                            child: SingleChildScrollView(
                              physics: const ClampingScrollPhysics(),
                              child: _buildRightColumn(
                                context,
                                colors: colors,
                                upcoming: upcoming,
                                freeRooms: freeRooms,
                                isWide: true,
                                scale: scale,
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        children: [
                          _buildOngoingColumn(
                            context,
                            colors: colors,
                            visibleOngoing: visibleOngoing,
                            totalOngoing: ongoing.length,
                            pageIndex: pageIndex,
                            totalPages: totalPages,
                            isWide: false,
                            scale: 1.0,
                          ),
                          const SizedBox(height: 20),
                          _buildRightColumn(
                            context,
                            colors: colors,
                            upcoming: upcoming,
                            freeRooms: freeRooms,
                            isWide: false,
                            scale: 1.0,
                          ),
                        ],
                      ),
              ),
            ),

            // FOOTER: LENCANA INFO + PENGUMUMAN
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: isWide ? 36 * scale : 16,
                vertical: isWide ? 13 * scale : 10,
              ),
              decoration: BoxDecoration(
                color: colors.footerBg,
                border: Border(
                  top: BorderSide(color: colors.cardBorder, width: 1.2),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isWide ? 12 * scale : 10,
                      vertical: isWide ? 5 * scale : 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(6 * scale),
                    ),
                    child: Text(
                      'INFO',
                      style: textTheme.labelMedium?.copyWith(
                        color: scheme.onPrimary,
                        fontSize: isWide ? 12.5 * scale : 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                  SizedBox(width: isWide ? 14 * scale : 10),
                  Expanded(
                    child: _SmartAnnouncementText(
                      text: announcement.trim().isNotEmpty
                          ? announcement.trim()
                          : 'Ruangan yang sudah selesai dipakai otomatis tersedia kembali. Ajukan peminjaman melalui aplikasi Jadwal Ruangan.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurface,
                        fontSize: isWide ? 15 * scale : 13,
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
    required _BoardPaletteTokens colors,
    required List<ScheduleSlot> visibleOngoing,
    required int totalOngoing,
    required int pageIndex,
    required int totalPages,
    required bool isWide,
    required double scale,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final cards = visibleOngoing.isEmpty
        ? _EmptyOngoingCard(colors: colors, isWide: isWide, scale: scale)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < visibleOngoing.length; i++) ...[
                _OngoingBoardCard(
                  slot: visibleOngoing[i],
                  now: now,
                  colors: colors,
                  isWide: isWide,
                  scale: scale,
                ),
                if (i < visibleOngoing.length - 1)
                  SizedBox(height: isWide ? 16 * scale : 12),
              ],
            ],
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Judul bagian: titik hijau + SEDANG BERLANGSUNG + "N kegiatan"
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: isWide ? 11 * scale : 10,
              height: isWide ? 11 * scale : 10,
              decoration: BoxDecoration(
                color: colors.greenAccent,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(width: isWide ? 10 * scale : 8),
            Text(
              'SEDANG BERLANGSUNG',
              style: textTheme.titleMedium?.copyWith(
                fontSize: isWide ? 15.5 * scale : 14,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
                color: scheme.onSurface,
              ),
            ),
            SizedBox(width: isWide ? 12 * scale : 8),
            Expanded(
              child: Text(
                '$totalOngoing kegiatan',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium?.copyWith(
                  fontSize: isWide ? 14.5 * scale : 13,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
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
                    width: i == pageIndex ? 22 * scale : 8 * scale,
                    height: 8 * scale,
                    decoration: BoxDecoration(
                      color: i == pageIndex
                          ? scheme.primary
                          : colors.cardBorder,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: isWide ? 14 * scale : 10),
        if (isWide)
          Expanded(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: cards,
            ),
          )
        else
          cards,
      ],
    );
  }

  Widget _buildRightColumn(
    BuildContext context, {
    required _BoardPaletteTokens colors,
    required List<ScheduleSlot> upcoming,
    required List<Room> freeRooms,
    required bool isWide,
    required double scale,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final visibleUpcoming = upcoming.take(4).toList();
    const maxFreePills = 9;
    final visibleFreeRooms = freeRooms.take(maxFreePills).toList();
    final remainingFreeCount = freeRooms.length - visibleFreeRooms.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // BAGIAN 1: SELANJUTNYA HARI INI
        Text(
          'SELANJUTNYA HARI INI',
          style: textTheme.titleMedium?.copyWith(
            fontSize: isWide ? 15.5 * scale : 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.9,
            color: scheme.onSurface,
          ),
        ),
        SizedBox(height: isWide ? 14 * scale : 10),
        Container(
          decoration: BoxDecoration(
            color: colors.cardBg,
            borderRadius: BorderRadius.circular(16 * scale),
            border: Border.all(color: colors.cardBorder, width: 1.2),
            boxShadow: colors.isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
          ),
          child: visibleUpcoming.isEmpty
              ? Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 20 * scale,
                    vertical: 22 * scale,
                  ),
                  child: Text(
                    'Tidak ada jadwal lanjutan untuk hari ini.',
                    style: textTheme.bodyMedium?.copyWith(
                      fontSize: isWide ? 14.5 * scale : 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < visibleUpcoming.length; i++) ...[
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: isWide ? 20 * scale : 14,
                          vertical: isWide ? 15 * scale : 12,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: isWide ? 76 * scale : 62,
                              child: Text(
                                DateTimeUtils.formatTimePrecise(
                                  visibleUpcoming[i].mulai,
                                ),
                                style: textTheme.titleLarge?.copyWith(
                                  fontSize: isWide ? 20.5 * scale : 16,
                                  fontWeight: FontWeight.w800,
                                  color: scheme.primary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(width: isWide ? 12 * scale : 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    visibleUpcoming[i].judul,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleMedium?.copyWith(
                                      fontSize: isWide ? 16.5 * scale : 14,
                                      fontWeight: FontWeight.w700,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                  SizedBox(height: 2 * scale),
                                  Text(
                                    visibleUpcoming[i].roomNama,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.bodySmall?.copyWith(
                                      fontSize: isWide ? 13.5 * scale : 12,
                                      fontWeight: FontWeight.w500,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (i < visibleUpcoming.length - 1)
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: colors.divider,
                        ),
                    ],
                  ],
                ),
        ),

        SizedBox(height: isWide ? 26 * scale : 20),

        // BAGIAN 2: RUANGAN KOSONG SAAT INI (chip pil langsung di kanvas tanpa kartu pembungkus)
        Text(
          'RUANGAN KOSONG SAAT INI',
          style: textTheme.titleMedium?.copyWith(
            fontSize: isWide ? 15.5 * scale : 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.9,
            color: scheme.onSurface,
          ),
        ),
        SizedBox(height: isWide ? 14 * scale : 10),
        if (freeRooms.isEmpty)
          Text(
            'Seluruh ruangan sedang digunakan.',
            style: textTheme.bodyMedium?.copyWith(
              fontSize: isWide ? 14.5 * scale : 13,
              color: scheme.onSurfaceVariant,
            ),
          )
        else
          Wrap(
            spacing: isWide ? 10 * scale : 8,
            runSpacing: isWide ? 10 * scale : 8,
            children: [
              for (final r in visibleFreeRooms)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isWide ? 18 * scale : 14,
                    vertical: isWide ? 9 * scale : 7,
                  ),
                  decoration: BoxDecoration(
                    color: colors.pillBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: scheme.primary,
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    r.nama,
                    style: textTheme.titleSmall?.copyWith(
                      color: scheme.primary,
                      fontSize: isWide ? 15 * scale : 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (remainingFreeCount > 0)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isWide ? 16 * scale : 12,
                    vertical: isWide ? 9 * scale : 7,
                  ),
                  decoration: BoxDecoration(
                    color: colors.cardBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: colors.cardBorder,
                      width: 1.3,
                    ),
                  ),
                  child: Text(
                    '+$remainingFreeCount lainnya',
                    style: textTheme.titleSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: isWide ? 14.5 * scale : 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _BoardHeader extends StatelessWidget {
  const _BoardHeader({
    required this.now,
    required this.colors,
    required this.isWide,
    required this.scale,
    required this.onLogout,
  });

  final DateTime now;
  final _BoardPaletteTokens colors;
  final bool isWide;
  final double scale;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final logoSize = isWide ? 54 * scale : 42.0;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 36 * scale : 16,
        vertical: isWide ? 16 * scale : 12,
      ),
      decoration: BoxDecoration(
        color: colors.headerBg,
        border: Border(
          bottom: BorderSide(color: scheme.primary, width: 2.5),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: logoSize,
            height: logoSize,
            padding: EdgeInsets.all(4 * scale),
            decoration: BoxDecoration(
              color: colors.cardBg,
              borderRadius: BorderRadius.circular(12 * scale),
              border: Border.all(color: colors.cardBorder, width: 1.2),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8 * scale),
              child: Image.asset(
                'assets/images/logo_bkn.png',
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Center(
                  child: Icon(
                    Icons.account_balance_rounded,
                    color: scheme.primary,
                    size: logoSize * 0.55,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: isWide ? 18 * scale : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'KANTOR REGIONAL II BKN SURABAYA',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    fontSize: isWide ? 13 * scale : 10.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.4,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: 2 * scale),
                Text(
                  'Jadwal Pemakaian Ruangan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.headlineMedium?.copyWith(
                    fontSize: isWide ? 28 * scale : 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    height: 1.12,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: isWide ? 18 * scale : 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    DateTimeUtils.formatTime(now),
                    style: textTheme.displaySmall?.copyWith(
                      fontSize: isWide ? 42 * scale : 24,
                      fontWeight: FontWeight.w800,
                      height: 1.0,
                      letterSpacing: -1.0,
                      color: scheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  SizedBox(width: isWide ? 7 * scale : 4),
                  Text(
                    'WIB',
                    style: textTheme.titleMedium?.copyWith(
                      fontSize: isWide ? 16.5 * scale : 11.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 4 * scale),
              Text(
                DateTimeUtils.formatFullDateLong(now),
                style: textTheme.bodyMedium?.copyWith(
                  fontSize: isWide ? 14.5 * scale : 11.5,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          SizedBox(width: isWide ? 14 * scale : 6),
          IconButton(
            tooltip: 'Keluar dari Layar TV',
            onPressed: onLogout,
            icon: Icon(
              Icons.logout_rounded,
              size: isWide ? 22 * scale : 20,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyOngoingCard extends StatelessWidget {
  const _EmptyOngoingCard({
    required this.colors,
    required this.isWide,
    required this.scale,
  });

  final _BoardPaletteTokens colors;
  final bool isWide;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 36 * scale : 20,
        vertical: isWide ? 56 * scale : 32,
      ),
      decoration: BoxDecoration(
        color: colors.cardBg,
        borderRadius: BorderRadius.circular(16 * scale),
        border: Border.all(color: colors.cardBorder, width: 1.2),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.event_available_rounded,
            size: isWide ? 56 * scale : 42,
            color: colors.greenAccent,
          ),
          SizedBox(height: 14 * scale),
          Text(
            'Tidak ada kegiatan yang sedang berlangsung saat ini',
            textAlign: TextAlign.center,
            style: textTheme.titleLarge?.copyWith(
              fontSize: isWide ? 22 * scale : 16,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _OngoingBoardCard extends StatelessWidget {
  const _OngoingBoardCard({
    required this.slot,
    required this.now,
    required this.colors,
    required this.isWide,
    required this.scale,
  });

  final ScheduleSlot slot;
  final DateTime now;
  final _BoardPaletteTokens colors;
  final bool isWide;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final totalMs =
        slot.selesai.toUtc().difference(slot.mulai.toUtc()).inMilliseconds;
    final elapsedMs = now.toUtc().difference(slot.mulai.toUtc()).inMilliseconds;
    final progress = totalMs <= 0 ? 0.0 : (elapsedMs / totalMs).clamp(0.0, 1.0);
    final remaining = slot.selesai.toUtc().difference(now.toUtc());
    final timeRangeText =
        '${DateTimeUtils.formatTimePrecise(slot.mulai)} – ${DateTimeUtils.formatTimePrecise(slot.selesai)}';
    final radius = 16 * scale;

    return Container(
      decoration: BoxDecoration(
        color: colors.cardBg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: colors.cardBorder, width: 1.2),
        boxShadow: colors.isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.035),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(math.max(0, radius - 1.2)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isWide)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Kiri: panel RUANGAN lembut
                    Expanded(
                      flex: 27,
                      child: Container(
                        color: colors.roomPanelBg,
                        padding: EdgeInsets.symmetric(
                          horizontal: 20 * scale,
                          vertical: 20 * scale,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'RUANGAN',
                              style: textTheme.labelSmall?.copyWith(
                                fontSize: 11 * scale,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.1,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            SizedBox(height: 4 * scale),
                            Text(
                              slot.roomNama,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleLarge?.copyWith(
                                fontSize: 21.5 * scale,
                                fontWeight: FontWeight.w800,
                                height: 1.18,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Tengah: Judul kegiatan & Unit
                    Expanded(
                      flex: 45,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 22 * scale,
                          vertical: 20 * scale,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              slot.judul,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.headlineSmall?.copyWith(
                                fontSize: 24 * scale,
                                fontWeight: FontWeight.w800,
                                height: 1.18,
                                color: scheme.onSurface,
                              ),
                            ),
                            if (slot.unitNama.trim().isNotEmpty) ...[
                              SizedBox(height: 6 * scale),
                              Text(
                                slot.unitNama,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodyMedium?.copyWith(
                                  fontSize: 15 * scale,
                                  fontWeight: FontWeight.w500,
                                  height: 1.28,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    // Kanan: Rentang jam & sisa waktu hijau
                    Expanded(
                      flex: 28,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          8 * scale,
                          20 * scale,
                          22 * scale,
                          20 * scale,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                timeRangeText,
                                style: textTheme.titleLarge?.copyWith(
                                  fontSize: 21.5 * scale,
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onSurface,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(height: 5 * scale),
                            Text(
                              DateTimeUtils.formatBoardRemaining(remaining),
                              textAlign: TextAlign.right,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyMedium?.copyWith(
                                fontSize: 14.5 * scale,
                                fontWeight: FontWeight.w600,
                                color: colors.greenAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              // Tata letak ringkas untuk layar sempit (< 900 px)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: colors.roomPanelBg,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'RUANGAN',
                                style: textTheme.labelSmall?.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.0,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                slot.roomNama,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: scheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              timeRangeText,
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Text(
                              DateTimeUtils.formatBoardRemaining(remaining),
                              style: textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.greenAccent,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          slot.judul,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (slot.unitNama.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            slot.unitNama,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),

            // Bilah progres penuh menempel rata di tepi bawah kartu
            SizedBox(
              height: isWide ? 8.5 * scale : 6,
              width: double.infinity,
              child: LinearProgressIndicator(
                value: progress,
                backgroundColor: colors.progressTrack,
                valueColor: AlwaysStoppedAnimation<Color>(scheme.primary),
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
  const _StandbyClockScreen({
    required this.now,
    required this.onLogout,
  });

  final DateTime now;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: const Color(0xFF091220),
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'KANTOR REGIONAL II BKN SURABAYA',
                      textAlign: TextAlign.center,
                      style: textTheme.titleLarge?.copyWith(
                        color: const Color(0xFF9EC5FA).withValues(alpha: 0.85),
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      DateTimeUtils.formatClockSeconds(now),
                      style: textTheme.displayLarge?.copyWith(
                        fontSize: 92,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFF0F5FC),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${DateTimeUtils.formatFullDateLong(now)} • WIB',
                      style: textTheme.headlineSmall?.copyWith(
                        color: const Color(0xFFA0B3C9),
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: IconButton(
                tooltip: 'Keluar dari Layar TV',
                onPressed: onLogout,
                icon: Icon(
                  Icons.logout_rounded,
                  color: const Color(0xFFA0B3C9).withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Teks pengumuman pintar: tampil statis rapi bila muat di layar, bergulir halus bila melebihi lebar.
class _SmartAnnouncementText extends StatelessWidget {
  const _SmartAnnouncementText({required this.text, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveStyle =
            style ?? DefaultTextStyle.of(context).style;
        final painter = TextPainter(
          text: TextSpan(text: text, style: effectiveStyle),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();

        if (painter.width <= constraints.maxWidth) {
          return Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: effectiveStyle,
          );
        }
        return _MarqueeText(text: text, style: effectiveStyle);
      },
    );
  }
}

/// Teks pengumuman berjalan lembut saat teks lebih panjang dari lebar footer TV.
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
