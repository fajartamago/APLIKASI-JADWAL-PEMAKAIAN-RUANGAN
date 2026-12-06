import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/conflict.dart';
import '../../core/utils/datetime_utils.dart';
import '../../core/utils/responsive.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/status_chip.dart';
import '../../data/models/facility.dart';
import '../../data/models/room.dart';
import '../../data/models/schedule_slot.dart';
import '../../data/repositories/admin_repo.dart';
import '../../data/repositories/room_repo.dart';
import '../../data/repositories/schedule_repo.dart';
import 'schedule_calendar.dart';

/// Provider stream jadwal ruangan untuk rentang -7 hari s/d +60 hari (kalender + agenda).
final roomScheduleProvider =
    StreamProvider.family<List<ScheduleSlot>, String>((ref, roomId) {
  final now = DateTime.now();
  return ref.watch(scheduleRepoProvider).watchRange(
        roomId: roomId,
        rangeStart: DateTimeUtils.startOfWibDay(now.subtract(const Duration(days: 7))),
        rangeEnd: DateTimeUtils.endOfWibDay(now.add(const Duration(days: 60))),
      );
});

/// Detail Ruangan (G3.3, G5.3, G5.4):
/// - Galeri foto (PageView + titik indikator + Hero).
/// - Deskripsi dapat dilipat ("Selengkapnya"), fasilitas, aturan pemakaian.
/// - Kalender & timeline jadwal (slot disetujui merah & terkunci).
/// - Tombol sticky bawah "Ajukan Peminjaman".
/// - Pada layar expanded (>= 840 dp): 2 kolom (foto+info kiri, jadwal kanan).
class RoomDetailPage extends ConsumerStatefulWidget {
  const RoomDetailPage({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<RoomDetailPage> createState() => _RoomDetailPageState();
}

class _RoomDetailPageState extends ConsumerState<RoomDetailPage> {
  final _pageCtrl = PageController();
  int _photoIndex = 0;
  bool _descExpanded = false;
  DateTime _selectedDay = DateTimeUtils.startOfWibDay(DateTime.now());

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _openBookingForm(Room room, {DateTime? start, DateTime? end}) {
    final params = <String, String>{};
    if (start != null) params['mulai'] = start.toUtc().toIso8601String();
    if (end != null) params['selesai'] = end.toUtc().toIso8601String();
    final uri = Uri(
      path: '/ruangan/${room.id}/ajukan',
      queryParameters: params.isEmpty ? null : params,
    );
    context.push(uri.toString());
  }

  @override
  Widget build(BuildContext context) {
    final roomAsync = ref.watch(roomDetailProvider(widget.roomId));
    final slotsAsync = ref.watch(roomScheduleProvider(widget.roomId));
    final facilities =
        ref.watch(facilitiesProvider).asData?.value ?? const <Facility>[];
    final sizeClass = WindowSizeClass.of(context);

    return roomAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Detail Ruangan')),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: RoomCardSkeleton(),
        ),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Detail Ruangan')),
        body: EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Gagal memuat detail ruangan',
          subtitle: '$e',
        ),
      ),
      data: (room) {
        if (room == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Ruangan')),
            body: const EmptyState(
              icon: Icons.meeting_room_outlined,
              title: 'Ruangan tidak ditemukan',
              subtitle: 'Ruangan mungkin sudah dihapus atau dinonaktifkan.',
            ),
          );
        }

        final slots = slotsAsync.asData?.value ?? const <ScheduleSlot>[];
        final liveStatus = ConflictUtils.computeRoomLiveStatus(
          roomSlots: slots,
          roomId: room.id,
        );
        final roomFacs = facilities
            .where((f) => room.fasilitasIds.contains(f.id))
            .toList();

        if (sizeClass.isExpanded) {
          return _buildExpandedLayout(room, slots, liveStatus, roomFacs);
        }
        return _buildMobileLayout(room, slots, liveStatus, roomFacs);
      },
    );
  }

  Widget _buildExpandedLayout(
    Room room,
    List<ScheduleSlot> slots,
    RoomLiveStatus liveStatus,
    List<Facility> roomFacs,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: Text(room.nama),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: FilledButton.icon(
              onPressed: () => _openBookingForm(room),
              icon: const Icon(Icons.add_circle_outline_rounded),
              label: const Text('Ajukan Peminjaman'),
            ),
          ),
        ],
      ),
      body: CenteredContent(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Kolom kiri: foto + info ruangan
            Expanded(
              flex: 5,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: _buildGallery(room),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildRoomInfoSection(room, liveStatus, roomFacs),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 24),
            // Kolom kanan: kalender & timeline jadwal
            Expanded(
              flex: 6,
              child: SingleChildScrollView(
                child: RoomScheduleCalendar(
                  room: room,
                  slots: slots,
                  selectedDay: _selectedDay,
                  onSelectedDayChanged: (d) => setState(() => _selectedDay = d),
                  onEmptySlotTapped: (start, end) =>
                      _openBookingForm(room, start: start, end: end),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileLayout(
    Room room,
    List<ScheduleSlot> slots,
    RoomLiveStatus liveStatus,
    List<Facility> roomFacs,
  ) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 230,
            pinned: true,
            title: Text(room.nama),
            flexibleSpace: FlexibleSpaceBar(
              background: _buildGallery(room),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            sliver: SliverList.list(
              children: [
                _buildRoomInfoSection(room, liveStatus, roomFacs),
                const SizedBox(height: 24),
                RoomScheduleCalendar(
                  room: room,
                  slots: slots,
                  selectedDay: _selectedDay,
                  onSelectedDayChanged: (d) => setState(() => _selectedDay = d),
                  onEmptySlotTapped: (start, end) =>
                      _openBookingForm(room, start: start, end: end),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: FilledButton.icon(
            onPressed: () => _openBookingForm(room),
            icon: const Icon(Icons.event_available_rounded),
            label: const Text('Ajukan Peminjaman'),
          ),
        ),
      ),
    );
  }

  Widget _buildGallery(Room room) {
    final scheme = Theme.of(context).colorScheme;
    final photos = room.fotoUrls;

    if (photos.isEmpty) {
      return Hero(
        tag: 'room-photo-${room.id}',
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.primaryContainer,
                scheme.surfaceContainerHighest,
              ],
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.meeting_room_outlined,
                  size: 56,
                  color: scheme.primary.withValues(alpha: 0.6),
                ),
                const SizedBox(height: 8),
                Text(
                  room.kode,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Hero(
          tag: 'room-photo-${room.id}',
          child: PageView.builder(
            controller: _pageCtrl,
            itemCount: photos.length,
            onPageChanged: (i) => setState(() => _photoIndex = i),
            itemBuilder: (_, i) {
              final src = photos[i];
              if (src.startsWith('data:')) {
                try {
                  final bytes =
                      base64Decode(src.substring(src.indexOf(',') + 1));
                  return Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => ColoredBox(
                      color: scheme.surfaceContainerHighest,
                      child: const Icon(Icons.broken_image_outlined, size: 40),
                    ),
                  );
                } catch (_) {
                  return ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: const Icon(Icons.broken_image_outlined, size: 40),
                  );
                }
              }
              return CachedNetworkImage(
                imageUrl: src,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => ColoredBox(
                  color: scheme.surfaceContainerHighest,
                  child: const Icon(Icons.broken_image_outlined, size: 40),
                ),
              );
            },
          ),
        ),
        if (photos.length > 1)
          Positioned(
            bottom: 12,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                photos.length,
                (i) => Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: _photoIndex == i ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _photoIndex == i
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRoomInfoSection(
    Room room,
    RoomLiveStatus liveStatus,
    List<Facility> roomFacs,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final statusKey = liveStatus.available
        ? 'tersedia'
        : (liveStatus.blocked ? 'diblokir' : 'dipakai');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(room.nama, style: textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  '${room.kode} • ${room.lokasi.isNotEmpty ? room.lokasi : 'Lantai ${room.lantai}'}',
                  style: textTheme.bodySmall,
                ),
              ],
            ),
            StatusChip(
              statusKey: statusKey,
              labelOverride: liveStatus.label,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              avatar: const Icon(Icons.groups_outlined, size: 18),
              label: Text('${room.kapasitas} org'),
            ),
            Chip(
              avatar: const Icon(Icons.layers_outlined, size: 18),
              label: Text('Lt. ${room.lantai}'),
            ),
            Chip(
              avatar: const Icon(Icons.access_time_rounded, size: 18),
              label: Text('${room.jamBuka}–${room.jamTutup}'),
            ),
          ],
        ),

        if (roomFacs.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('Fasilitas', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: roomFacs
                .map(
                  (f) => Chip(
                    avatar: Icon(f.iconData, size: 17, color: scheme.primary),
                    label: Text(f.nama),
                  ),
                )
                .toList(),
          ),
        ],

        if (room.deskripsi.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('Deskripsi', style: textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            room.deskripsi,
            maxLines: _descExpanded ? null : 3,
            overflow: _descExpanded ? null : TextOverflow.ellipsis,
            style: textTheme.bodyMedium,
          ),
          if (room.deskripsi.length > 110)
            TextButton(
              onPressed: () => setState(() => _descExpanded = !_descExpanded),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
              child: Text(_descExpanded ? 'Ringkas' : 'Selengkapnya'),
            ),
        ],

        if (room.aturan.isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.rule_rounded, size: 18, color: scheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Aturan Pemakaian',
                          style: textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(room.aturan, style: textTheme.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
