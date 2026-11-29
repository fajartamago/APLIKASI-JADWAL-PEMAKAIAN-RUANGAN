import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/responsive.dart';
import '../../data/models/facility.dart';
import '../../data/models/unit.dart';
import '../../data/repositories/admin_repo.dart';

/// Kelola Fasilitas ruangan dan Unit Kerja (Pokja, DWP, Korpri, Subbag Umum).
class MasterDataPage extends ConsumerWidget {
  const MasterDataPage({super.key});

  static const _iconOptions = [
    ('ac', 'AC'),
    ('wifi', 'Wi-Fi'),
    ('proyektor', 'Proyektor'),
    ('sound', 'Sound System'),
    ('tv', 'Smart TV'),
    ('papan', 'Papan Tulis'),
    ('podium', 'Podium'),
    ('kamera', 'Kamera'),
    ('komputer', 'Komputer'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final facilities =
        ref.watch(facilitiesProvider).asData?.value ?? const <Facility>[];
    final units = ref.watch(unitsProvider).asData?.value ?? const <Unit>[];
    final textTheme = Theme.of(context).textTheme;

    return CenteredContent(
      maxWidth: 960,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Fasilitas Ruangan', style: textTheme.titleLarge),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _showFacilityDialog(context, ref),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Tambah'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            clipBehavior: Clip.antiAlias,
            child: facilities.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('Belum ada fasilitas terdaftar.'),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < facilities.length; i++) ...[
                        if (i > 0) const Divider(),
                        ListTile(
                          leading: Icon(facilities[i].iconData),
                          title: Text(facilities[i].nama),
                          subtitle: Text('Ikon: ${facilities[i].ikon}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Ubah',
                                onPressed: () => _showFacilityDialog(
                                  context,
                                  ref,
                                  existing: facilities[i],
                                ),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Hapus',
                                onPressed: () => ref
                                    .read(adminRepoProvider)
                                    .deleteFacility(facilities[i].id),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: Text('Unit Kerja / Organisasi',
                    style: textTheme.titleLarge),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _showUnitDialog(context, ref),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Tambah'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            clipBehavior: Clip.antiAlias,
            child: units.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('Belum ada unit kerja terdaftar.'),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < units.length; i++) ...[
                        if (i > 0) const Divider(),
                        ListTile(
                          leading: const Icon(Icons.apartment_rounded),
                          title: Text(units[i].nama),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Ubah',
                                onPressed: () => _showUnitDialog(
                                  context,
                                  ref,
                                  existing: units[i],
                                ),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Hapus',
                                onPressed: () => ref
                                    .read(adminRepoProvider)
                                    .deleteUnit(units[i].id),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _showFacilityDialog(
    BuildContext context,
    WidgetRef ref, {
    Facility? existing,
  }) async {
    final namaCtrl = TextEditingController(text: existing?.nama ?? '');
    var ikon = existing?.ikon ?? 'proyektor';
    if (!_iconOptions.any((e) => e.$1 == ikon)) ikon = 'proyektor';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'Tambah Fasilitas' : 'Ubah Fasilitas'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: namaCtrl,
                decoration: const InputDecoration(labelText: 'Nama Fasilitas'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: ikon,
                decoration: const InputDecoration(labelText: 'Ikon'),
                items: _iconOptions
                    .map(
                      (e) => DropdownMenuItem(
                        value: e.$1,
                        child: Row(
                          children: [
                            Icon(Facility.facilityIconFromKey(e.$1), size: 18),
                            const SizedBox(width: 8),
                            Text(e.$2),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => ikon = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                if (namaCtrl.text.trim().isNotEmpty) Navigator.pop(ctx, true);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      await ref.read(adminRepoProvider).saveFacility(
            id: existing?.id,
            nama: namaCtrl.text,
            ikon: ikon,
          );
    }
    namaCtrl.dispose();
  }

  Future<void> _showUnitDialog(
    BuildContext context,
    WidgetRef ref, {
    Unit? existing,
  }) async {
    final namaCtrl = TextEditingController(text: existing?.nama ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Tambah Unit Kerja' : 'Ubah Unit Kerja'),
        content: TextField(
          controller: namaCtrl,
          decoration: const InputDecoration(
            labelText: 'Nama Unit Kerja',
            hintText: 'Contoh: Pokja Mutasi / DWP / Korpri',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (namaCtrl.text.trim().isNotEmpty) Navigator.pop(ctx, true);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(adminRepoProvider).saveUnit(
            id: existing?.id,
            nama: namaCtrl.text,
          );
    }
    namaCtrl.dispose();
  }
}
