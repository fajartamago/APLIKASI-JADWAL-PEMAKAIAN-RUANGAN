import 'package:flutter/material.dart';

import '../../data/models/facility.dart';

@immutable
class CatalogFilterState {
  const CatalogFilterState({
    this.searchQuery = '',
    this.availableNowOnly = false,
    this.minCapacity,
    this.lantai,
    this.facilityIds = const {},
  });

  final String searchQuery;
  final bool availableNowOnly;
  final int? minCapacity;
  final int? lantai;
  final Set<String> facilityIds;

  bool get hasActiveFilters =>
      availableNowOnly ||
      minCapacity != null ||
      lantai != null ||
      facilityIds.isNotEmpty;

  CatalogFilterState copyWith({
    String? searchQuery,
    bool? availableNowOnly,
    int? Function()? minCapacity,
    int? Function()? lantai,
    Set<String>? facilityIds,
  }) {
    return CatalogFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      availableNowOnly: availableNowOnly ?? this.availableNowOnly,
      minCapacity: minCapacity != null ? minCapacity() : this.minCapacity,
      lantai: lantai != null ? lantai() : this.lantai,
      facilityIds: facilityIds ?? this.facilityIds,
    );
  }
}

/// Bilah pencarian pil + baris chip filter horizontal sesuai G5.3:
/// [Tersedia sekarang] [Kapasitas] [Lantai] [Fasilitas]
class CatalogFilterBar extends StatelessWidget {
  const CatalogFilterBar({
    super.key,
    required this.searchController,
    required this.filter,
    required this.availableFloors,
    required this.facilities,
    required this.onSearchChanged,
    required this.onFilterChanged,
  });

  final TextEditingController searchController;
  final CatalogFilterState filter;
  final List<int> availableFloors;
  final List<Facility> facilities;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<CatalogFilterState> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Kolom cari berbentuk pil (radius 999)
        TextField(
          controller: searchController,
          onChanged: onSearchChanged,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Cari nama atau kode ruangan...',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: filter.searchQuery.isNotEmpty
                ? IconButton(
                    tooltip: 'Hapus pencarian',
                    onPressed: () {
                      searchController.clear();
                      onSearchChanged('');
                    },
                    icon: const Icon(Icons.close_rounded),
                  )
                : null,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: BorderSide(color: scheme.outlineVariant),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: BorderSide(color: scheme.outlineVariant),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: BorderSide(color: scheme.primary, width: 1.8),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Baris chip filter yang dapat digeser horizontal
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                avatar: Icon(
                  Icons.check_circle_outline_rounded,
                  size: 18,
                  color: filter.availableNowOnly
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
                label: const Text('Tersedia sekarang'),
                selected: filter.availableNowOnly,
                onSelected: (v) =>
                    onFilterChanged(filter.copyWith(availableNowOnly: v)),
              ),
              const SizedBox(width: 8),
              FilterChip(
                avatar: const Icon(Icons.groups_outlined, size: 18),
                label: Text(
                  filter.minCapacity != null
                      ? '≥ ${filter.minCapacity} org'
                      : 'Kapasitas',
                ),
                selected: filter.minCapacity != null,
                onSelected: (_) => _pickCapacity(context),
              ),
              const SizedBox(width: 8),
              FilterChip(
                avatar: const Icon(Icons.layers_outlined, size: 18),
                label: Text(
                  filter.lantai != null ? 'Lantai ${filter.lantai}' : 'Lantai',
                ),
                selected: filter.lantai != null,
                onSelected: (_) => _pickFloor(context),
              ),
              const SizedBox(width: 8),
              FilterChip(
                avatar: const Icon(Icons.tune_rounded, size: 18),
                label: Text(
                  filter.facilityIds.isNotEmpty
                      ? 'Fasilitas (${filter.facilityIds.length})'
                      : 'Fasilitas',
                ),
                selected: filter.facilityIds.isNotEmpty,
                onSelected: (_) => _pickFacilities(context),
              ),
              if (filter.hasActiveFilters) ...[
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Reset'),
                  onPressed: () => onFilterChanged(
                    CatalogFilterState(searchQuery: filter.searchQuery),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pickCapacity(BuildContext context) async {
    const options = [null, 10, 20, 30, 50, 80, 100];
    final chosen = await showModalBottomSheet<int?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Kapasitas Minimal',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: options.map((cap) {
                  final selected = filter.minCapacity == cap;
                  return ChoiceChip(
                    label: Text(cap == null ? 'Semua kapasitas' : '≥ $cap orang'),
                    selected: selected,
                    onSelected: (_) => Navigator.pop(ctx, cap ?? -1),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null) return;
    onFilterChanged(
      filter.copyWith(minCapacity: () => chosen == -1 ? null : chosen),
    );
  }

  Future<void> _pickFloor(BuildContext context) async {
    final floors = availableFloors.isNotEmpty ? availableFloors : [1, 2, 3];
    final chosen = await showModalBottomSheet<int?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pilih Lantai', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Semua lantai'),
                    selected: filter.lantai == null,
                    onSelected: (_) => Navigator.pop(ctx, -1),
                  ),
                  ...floors.map(
                    (f) => ChoiceChip(
                      label: Text('Lantai $f'),
                      selected: filter.lantai == f,
                      onSelected: (_) => Navigator.pop(ctx, f),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null) return;
    onFilterChanged(
      filter.copyWith(lantai: () => chosen == -1 ? null : chosen),
    );
  }

  Future<void> _pickFacilities(BuildContext context) async {
    final temp = Set<String>.from(filter.facilityIds);
    final applied = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Filter Fasilitas',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: facilities.map((f) {
                    final sel = temp.contains(f.id);
                    return FilterChip(
                      avatar: Icon(f.iconData, size: 18),
                      label: Text(f.nama),
                      selected: sel,
                      onSelected: (v) {
                        setModal(() {
                          if (v) {
                            temp.add(f.id);
                          } else {
                            temp.remove(f.id);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, <String>{}),
                        child: const Text('Reset'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(ctx, temp),
                        child: const Text('Terapkan'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (applied != null) {
      onFilterChanged(filter.copyWith(facilityIds: applied));
    }
  }
}
