import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/conflict.dart';
import '../../core/utils/datetime_utils.dart';
import '../../core/utils/responsive.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/facility.dart';
import '../../data/models/room.dart';
import '../../data/models/schedule_slot.dart';
import '../../data/repositories/admin_repo.dart';
import '../../data/repositories/auth_repo.dart';
import '../../data/repositories/room_repo.dart';
import '../../data/repositories/schedule_repo.dart';
import '../settings/theme_settings_sheet.dart';
import 'filters.dart';
import 'room_card.dart';

/// Halaman utama pemohon — Katalog Ruangan (Bagian G3.2 & G5.3):
/// - Header sapaan lembut + tanggal hari ini (WIB).
/// - Pencarian awalan nama/kode + filter kapasitas/lantai/fasilitas/tersedia sekarang.
/// - Grid responsif: 1 kolom ponsel, 2 tablet, 3–4 desktop.
/// - Paging 12 kartu per halaman ("‹ 1 2 3 ›" + "Halaman X dari Y") + pull-to-refresh.
class CatalogPage extends ConsumerStatefulWidget {
  const CatalogPage({super.key});

  @override
  ConsumerState<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends ConsumerState<CatalogPage> {
  static const int _pageSize = RoomRepository.defaultPageSize;

  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  CatalogFilterState _filter = const CatalogFilterState();
  int _currentPage = 1;
  DateTime _now = DateTime.now();
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    // Mutakhirkan indikator "Tersedia / Dipakai sampai" setiap 30 detik (R5).
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _updateFilter(CatalogFilterState next) {
    setState(() {
      _filter = next;
      _currentPage = 1;
    });
  }

  void _goToPage(int page) {
    setState(() => _currentPage = page);
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).asData?.value;
    final roomsAsync = ref.watch(activeRoomsProvider);
    final facilities =
        ref.watch(facilitiesProvider).asData?.value ?? const <Facility>[];
    final todaySlots =
        ref.watch(todayScheduleProvider).asData?.value ?? const <ScheduleSlot>[];

    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final sizeClass = WindowSizeClass.of(context);

    final greeting = DateTimeUtils.greetingFor(_now);
    final firstName = (user?.nama ?? 'Pegawai').split(' ').first;
    final todayLabel = DateTimeUtils.formatFullDate(_now);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Katalog Ruangan'),
        actions: [
          const NotificationBellButton(),
          if (!sizeClass.isCompact)
            IconButton(
              tooltip: 'Tampilan & tema',
              onPressed: () => showThemeSettingsSheet(context),
              icon: const Icon(Icons.palette_outlined),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(activeRoomsProvider);
          ref.invalidate(todayScheduleProvider);
          setState(() => _now = DateTime.now());
        },
        child: CenteredContent(
          child: roomsAsync.when(
            loading: () => _buildLoadingSkeleton(context),
            error: (err, _) => ListView(
              children: [
                const SizedBox(height: 60),
                EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Gagal memuat daftar ruangan',
                  subtitle: '$err',
                  actionLabel: 'Coba lagi',
                  onAction: () => ref.invalidate(activeRoomsProvider),
                ),
              ],
            ),
            data: (allRooms) {
              final floors = allRooms.map((r) => r.lantai).toSet().toList()
                ..sort();

              // Hitung status ketersediaan realtime per ruangan (Aturan R5).
              final statusByRoom = <String, RoomLiveStatus>{
                for (final r in allRooms)
                  r.id: ConflictUtils.computeRoomLiveStatus(
                    roomSlots: todaySlots,
                    roomId: r.id,
                    now: _now,
                  ),
              };

              // Pencarian awalan (konsisten dengan namaLower >= q && namaLower < q+'\uf8ff')
              // ditambah pencocokan awalan kode ruangan.
              final q = _filter.searchQuery.trim().toLowerCase();
              final filtered = allRooms.where((r) {
                if (q.isNotEmpty) {
                  final matchPrefixNama = r.namaLower.startsWith(q) ||
                      r.namaLower.contains(q);
                  final matchKode = r.kode.toLowerCase().startsWith(q);
                  if (!matchPrefixNama && !matchKode) return false;
                }
                if (_filter.availableNowOnly &&
                    !(statusByRoom[r.id]?.available ?? true)) {
                  return false;
                }
                if (_filter.minCapacity != null &&
                    r.kapasitas < _filter.minCapacity!) {
                  return false;
                }
                if (_filter.lantai != null && r.lantai != _filter.lantai) {
                  return false;
                }
                if (_filter.facilityIds.isNotEmpty) {
                  for (final fid in _filter.facilityIds) {
                    if (!r.fasilitasIds.contains(fid)) return false;
                  }
                }
                return true;
              }).toList();

              final totalItems = filtered.length;
              final totalPages =
                  totalItems == 0 ? 1 : ((totalItems - 1) ~/ _pageSize) + 1;
              final safePage = _currentPage.clamp(1, totalPages);
              final startIdx = (safePage - 1) * _pageSize;
              final endIdx = (startIdx + _pageSize).clamp(0, totalItems);
              final pageItems = totalItems == 0
                  ? const <Room>[]
                  : filtered.sublist(startIdx, endIdx);

              return LayoutBuilder(
                builder: (context, constraints) {
                  final cols = ResponsiveMetrics.catalogColumnsForWidth(
                    constraints.maxWidth,
                  );

                  return CustomScrollView(
                    controller: _scrollCtrl,
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      // Header sapaan lembut teal-mint (G5.1 & G5.3)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          child: Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  scheme.primaryContainer
                                      .withValues(alpha: 0.65),
                                  scheme.surfaceContainer,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$greeting, $firstName',
                                  style: textTheme.headlineSmall,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$todayLabel • Kantor Regional II BKN Surabaya',
                                  style: textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Pencarian & filter
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: CatalogFilterBar(
                            searchController: _searchCtrl,
                            filter: _filter,
                            availableFloors: floors,
                            facilities: facilities,
                            onSearchChanged: (q) => _updateFilter(
                              _filter.copyWith(searchQuery: q),
                            ),
                            onFilterChanged: _updateFilter,
                          ),
                        ),
                      ),

                      // Jumlah hasil
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                          child: Text(
                            totalItems == 0
                                ? '0 ruangan ditemukan'
                                : 'Menampilkan ${startIdx + 1}–$endIdx dari $totalItems ruangan',
                            style: textTheme.bodySmall,
                          ),
                        ),
                      ),

                      // Grid / Daftar kartu ruangan
                      if (pageItems.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: EmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'Ruangan tidak ditemukan',
                            subtitle:
                                'Coba ubah kata kunci pencarian atau longgarkan filter yang aktif.',
                            actionLabel: _filter.hasActiveFilters ||
                                    _filter.searchQuery.isNotEmpty
                                ? 'Reset filter'
                                : null,
                            onAction: () {
                              _searchCtrl.clear();
                              _updateFilter(const CatalogFilterState());
                            },
                          ),
                        )
                      else if (cols == 1)
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverList.separated(
                            itemCount: pageItems.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 16),
                            itemBuilder: (ctx, i) {
                              final room = pageItems[i];
                              return RoomCard(
                                room: room,
                                liveStatus: statusByRoom[room.id] ??
                                    const RoomLiveStatus(
                                      available: true,
                                      blocked: false,
                                      label: 'Tersedia',
                                    ),
                                facilities: facilities,
                                onTap: () => context.push('/ruangan/${room.id}'),
                              );
                            },
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverGrid(
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent:
                                  ResponsiveMetrics.roomCardMaxExtent,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                              mainAxisExtent: 348,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (ctx, i) {
                                final room = pageItems[i];
                                return RoomCard(
                                  room: room,
                                  liveStatus: statusByRoom[room.id] ??
                                      const RoomLiveStatus(
                                        available: true,
                                        blocked: false,
                                        label: 'Tersedia',
                                      ),
                                  facilities: facilities,
                                  onTap: () =>
                                      context.push('/ruangan/${room.id}'),
                                );
                              },
                              childCount: pageItems.length,
                            ),
                          ),
                        ),

                      // Pager ringkas "‹ 1 2 3 ›" + "Halaman 1 dari 3" (G3.2 & G5.3)
                      if (totalItems > 0)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                            child: _CatalogPager(
                              currentPage: safePage,
                              totalPages: totalPages,
                              onPageChanged: _goToPage,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingSkeleton(BuildContext context) {
    final cols = ResponsiveMetrics.catalogColumnsForWidth(
      MediaQuery.sizeOf(context).width,
    );
    if (cols == 1) {
      return ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(height: 16),
        itemBuilder: (_, _) => const RoomCardSkeleton(),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.95,
      ),
      itemCount: 6,
      itemBuilder: (_, _) => const RoomCardSkeleton(),
    );
  }
}

class _CatalogPager extends StatelessWidget {
  const _CatalogPager({
    required this.currentPage,
    required this.totalPages,
    required this.onPageChanged,
  });

  final int currentPage;
  final int totalPages;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            IconButton.outlined(
              tooltip: 'Halaman sebelumnya',
              onPressed:
                  currentPage > 1 ? () => onPageChanged(currentPage - 1) : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            for (var p = 1; p <= totalPages; p++)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: p == currentPage ? null : () => onPageChanged(p),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p == currentPage
                        ? scheme.primary
                        : scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: p == currentPage
                          ? scheme.primary
                          : scheme.outlineVariant,
                    ),
                  ),
                  child: Text(
                    '$p',
                    style: textTheme.labelLarge?.copyWith(
                      color: p == currentPage
                          ? scheme.onPrimary
                          : scheme.onSurface,
                    ),
                  ),
                ),
              ),
            IconButton.outlined(
              tooltip: 'Halaman berikutnya',
              onPressed: currentPage < totalPages
                  ? () => onPageChanged(currentPage + 1)
                  : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Halaman $currentPage dari $totalPages',
          style: textTheme.bodySmall,
        ),
      ],
    );
  }
}
