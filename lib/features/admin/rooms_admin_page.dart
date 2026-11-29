import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/utils/responsive.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/facility.dart';
import '../../data/models/room.dart';
import '../../data/repositories/admin_repo.dart';
import '../../data/repositories/room_repo.dart';

/// Halaman administrasi ruangan (superadmin): CRUD, unggah foto ke Storage, dan urutan.
class RoomsAdminPage extends ConsumerWidget {
  const RoomsAdminPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomsAsync = ref.watch(allRoomsProvider);
    final facilities =
        ref.watch(facilitiesProvider).asData?.value ?? const <Facility>[];

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showRoomEditor(
          context,
          ref,
          facilities: facilities,
          nextOrder: (roomsAsync.asData?.value.length ?? 0) + 1,
        ),
        icon: const Icon(Icons.add_business_outlined),
        label: const Text('Tambah Ruangan'),
      ),
      body: CenteredContent(
        maxWidth: 1000,
        child: roomsAsync.when(
          loading: () => ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: 4,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, _) => const SkeletonBox(height: 80),
          ),
          error: (e, _) => EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Gagal memuat ruangan',
            subtitle: '$e',
          ),
          data: (rooms) {
            if (rooms.isEmpty) {
              return const EmptyState(
                icon: Icons.meeting_room_outlined,
                title: 'Belum ada ruangan',
                subtitle: 'Tambahkan ruangan pertama untuk mulai menerima permohonan.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: rooms.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                final r = rooms[i];
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: r.aktif
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                      child: Text(
                        '${r.urutan}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    title: Text('${r.nama} (${r.kode})'),
                    subtitle: Text(
                      '${r.lokasi} • Kapasitas ${r.kapasitas} • '
                      '${r.jamBuka}–${r.jamTutup} WIB'
                      '${r.aktif ? '' : ' • Nonaktif'}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Naikkan urutan',
                          onPressed: i == 0
                              ? null
                              : () {
                                  final copy = List<Room>.from(rooms);
                                  final item = copy.removeAt(i);
                                  copy.insert(i - 1, item);
                                  ref.read(roomRepoProvider).updateOrder(copy);
                                },
                          icon: const Icon(Icons.arrow_upward_rounded),
                        ),
                        IconButton(
                          tooltip: 'Turunkan urutan',
                          onPressed: i == rooms.length - 1
                              ? null
                              : () {
                                  final copy = List<Room>.from(rooms);
                                  final item = copy.removeAt(i);
                                  copy.insert(i + 1, item);
                                  ref.read(roomRepoProvider).updateOrder(copy);
                                },
                          icon: const Icon(Icons.arrow_downward_rounded),
                        ),
                        IconButton(
                          tooltip: 'Ubah ruangan',
                          onPressed: () => _showRoomEditor(
                            context,
                            ref,
                            existing: r,
                            facilities: facilities,
                            nextOrder: r.urutan,
                          ),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _showRoomEditor(
    BuildContext context,
    WidgetRef ref, {
    Room? existing,
    required List<Facility> facilities,
    required int nextOrder,
  }) async {
    final formKey = GlobalKey<FormState>();
    final namaCtrl = TextEditingController(text: existing?.nama ?? '');
    final kodeCtrl = TextEditingController(text: existing?.kode ?? '');
    final lokasiCtrl = TextEditingController(text: existing?.lokasi ?? '');
    final lantaiCtrl = TextEditingController(text: '${existing?.lantai ?? 1}');
    final kapCtrl = TextEditingController(text: '${existing?.kapasitas ?? 20}');
    final bukaCtrl = TextEditingController(text: existing?.jamBuka ?? '07:30');
    final tutupCtrl =
        TextEditingController(text: existing?.jamTutup ?? '16:00');
    final deskCtrl = TextEditingController(text: existing?.deskripsi ?? '');
    final aturanCtrl = TextEditingController(text: existing?.aturan ?? '');
    final selectedFacs = Set<String>.from(existing?.fasilitasIds ?? const []);
    final fotoUrls = List<String>.from(existing?.fotoUrls ?? const []);
    var aktif = existing?.aktif ?? true;
    var saving = false;
    var uploading = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            24 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    existing == null ? 'Tambah Ruangan' : 'Ubah Ruangan',
                    style: Theme.of(ctx).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: namaCtrl,
                    decoration: const InputDecoration(labelText: 'Nama Ruangan'),
                    validator: (v) =>
                        AppValidators.validateRequired(v, 'Nama ruangan'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: kodeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Kode',
                            hintText: 'RR-01',
                          ),
                          validator: (v) =>
                              AppValidators.validateRequired(v, 'Kode'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: lantaiCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Lantai'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: kapCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Kapasitas'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: lokasiCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Lokasi / Gedung',
                      hintText: 'Gedung Utama, Lantai 2',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: bukaCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Jam Buka'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: tutupCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Jam Tutup'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: deskCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Deskripsi'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: aturanCtrl,
                    maxLines: 2,
                    decoration:
                        const InputDecoration(labelText: 'Aturan Pemakaian'),
                  ),
                  const SizedBox(height: 12),
                  if (facilities.isNotEmpty) ...[
                    Text('Fasilitas',
                        style: Theme.of(ctx).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: facilities.map((f) {
                        final sel = selectedFacs.contains(f.id);
                        return FilterChip(
                          avatar: Icon(f.iconData, size: 16),
                          label: Text(f.nama),
                          selected: sel,
                          onSelected: (v) {
                            setModal(() {
                              if (v) {
                                selectedFacs.add(f.id);
                              } else {
                                selectedFacs.remove(f.id);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                  ],
                  // Unggah foto ke Cloud Storage
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Foto Ruangan (${fotoUrls.length})',
                          style: Theme.of(ctx).textTheme.titleMedium,
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: uploading
                            ? null
                            : () async {
                                final picker = ImagePicker();
                                final file = await picker.pickImage(
                                  source: ImageSource.gallery,
                                  maxWidth: 1600,
                                  imageQuality: 82,
                                );
                                if (file == null) return;
                                setModal(() => uploading = true);
                                try {
                                  final bytes = await file.readAsBytes();
                                  final targetId = existing?.id.isNotEmpty == true
                                      ? existing!.id
                                      : 'draft_${DateTime.now().millisecondsSinceEpoch}';
                                  final url = await ref
                                      .read(roomRepoProvider)
                                      .uploadRoomPhoto(
                                        roomId: targetId,
                                        bytes: bytes,
                                        fileName: file.name,
                                      );
                                  setModal(() {
                                    fotoUrls.add(url);
                                    uploading = false;
                                  });
                                } catch (e) {
                                  setModal(() => uploading = false);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Gagal unggah foto: $e'),
                                      ),
                                    );
                                  }
                                }
                              },
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: Text(uploading ? 'Mengunggah...' : 'Unggah Foto'),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ruangan aktif & dapat dipinjam'),
                    value: aktif,
                    onChanged: (v) => setModal(() => aktif = v),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (!(formKey.currentState?.validate() ?? false)) {
                              return;
                            }
                            setModal(() => saving = true);
                            final room = Room(
                              id: existing?.id ?? '',
                              nama: namaCtrl.text.trim(),
                              kode: kodeCtrl.text.trim().toUpperCase(),
                              lokasi: lokasiCtrl.text.trim(),
                              lantai: int.tryParse(lantaiCtrl.text.trim()) ?? 1,
                              kapasitas:
                                  int.tryParse(kapCtrl.text.trim()) ?? 20,
                              deskripsi: deskCtrl.text.trim(),
                              aturan: aturanCtrl.text.trim(),
                              fasilitasIds: selectedFacs.toList(),
                              fotoUrls: fotoUrls,
                              jamBuka: bukaCtrl.text.trim(),
                              jamTutup: tutupCtrl.text.trim(),
                              aktif: aktif,
                              urutan: nextOrder,
                            );
                            await ref.read(roomRepoProvider).saveRoom(room);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                    child: Text(saving ? 'Menyimpan...' : 'Simpan Ruangan'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    namaCtrl.dispose();
    kodeCtrl.dispose();
    lokasiCtrl.dispose();
    lantaiCtrl.dispose();
    kapCtrl.dispose();
    bukaCtrl.dispose();
    tutupCtrl.dispose();
    deskCtrl.dispose();
    aturanCtrl.dispose();
  }
}
