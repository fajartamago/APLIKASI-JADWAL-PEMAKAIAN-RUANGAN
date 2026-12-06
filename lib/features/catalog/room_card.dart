import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/conflict.dart';
import '../../core/widgets/status_chip.dart';
import '../../data/models/facility.dart';
import '../../data/models/room.dart';

/// Kartu ruangan sesuai desain G3(2) & G5.3:
/// - Radius 20, outline 1 px, bayangan sangat halus (cardShadow).
/// - Foto 16:9 dengan Hero ke detail + placeholder lembut bila belum ada foto.
/// - Lencana status melayang di pojok foto ("Tersedia" / "Dipakai sampai 11.30").
/// - Nama ruangan 18/600, kapasitas, lantai/lokasi, dan 3 ikon fasilitas ringkas.
class RoomCard extends StatelessWidget {
  const RoomCard({
    super.key,
    required this.room,
    required this.liveStatus,
    required this.facilities,
    required this.onTap,
  });

  final Room room;
  final RoomLiveStatus liveStatus;
  final List<Facility> facilities;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final statusColors = context.statusColors;

    final roomFacilities = facilities
        .where((f) => room.fasilitasIds.contains(f.id))
        .take(3)
        .toList();

    final statusKey = liveStatus.available
        ? 'tersedia'
        : (liveStatus.blocked ? 'diblokir' : 'dipakai');

    return Semantics(
      button: true,
      label:
          '${room.nama}, kapasitas ${room.kapasitas} orang, lantai ${room.lantai}, status ${liveStatus.label}',
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outlineVariant, width: 1),
          boxShadow: [
            BoxShadow(
              color: statusColors.cardShadow,
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Foto 16:9 + lencana status melayang
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Hero(
                        tag: 'room-photo-${room.id}',
                        child: _RoomCoverImage(
                          url: room.coverUrl,
                          kode: room.kode,
                        ),
                      ),
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surface.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            room.kode,
                            style: textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 12,
                        right: 12,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 210),
                          child: StatusChip(
                            statusKey: statusKey,
                            labelOverride: liveStatus.label,
                            compact: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Informasi ruangan
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        room.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 15,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              room.lokasi.isNotEmpty
                                  ? room.lokasi
                                  : 'Lantai ${room.lantai}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _MetaPill(
                            icon: Icons.groups_outlined,
                            label: '${room.kapasitas} org',
                          ),
                          _MetaPill(
                            icon: Icons.layers_outlined,
                            label: 'Lt. ${room.lantai}',
                          ),
                          ...roomFacilities.map(
                            (f) => Tooltip(
                              message: f.nama,
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  f.iconData,
                                  size: 15,
                                  color: scheme.primary,
                                ),
                              ),
                            ),
                          ),
                          if (room.fasilitasIds.length > 3)
                            Text(
                              '+${room.fasilitasIds.length - 3}',
                              style: textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: scheme.onSurface,
                ),
          ),
        ],
      ),
    );
  }
}

class _RoomCoverImage extends StatelessWidget {
  const _RoomCoverImage({required this.url, required this.kode});

  final String? url;
  final String kode;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (url != null && url!.isNotEmpty) {
      if (url!.startsWith('data:')) {
        try {
          final bytes = base64Decode(url!.substring(url!.indexOf(',') + 1));
          return Image.memory(
            bytes,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _placeholder(scheme),
          );
        } catch (_) {
          return _placeholder(scheme);
        }
      }
      return CachedNetworkImage(
        imageUrl: url!,
        fit: BoxFit.cover,
        memCacheWidth: 600,
        placeholder: (_, _) => _placeholder(scheme),
        errorWidget: (_, _, _) => _placeholder(scheme),
      );
    }
    return _placeholder(scheme);
  }

  Widget _placeholder(ColorScheme scheme) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer.withValues(alpha: 0.75),
            scheme.surfaceContainerHighest,
          ],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.meeting_room_outlined,
          size: 46,
          color: scheme.primary.withValues(alpha: 0.45),
        ),
      ),
    );
  }
}
