import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/responsive.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/app_user.dart';
import '../../data/models/unit.dart';
import '../../data/repositories/admin_repo.dart';

class UsersAdminPage extends ConsumerStatefulWidget {
  const UsersAdminPage({super.key});

  @override
  ConsumerState<UsersAdminPage> createState() => _UsersAdminPageState();
}

class _UsersAdminPageState extends ConsumerState<UsersAdminPage> {
  String _query = '';
  UserRole? _roleFilter;

  @override
  Widget build(BuildContext context) {
    final usersAsync = ref.watch(allUsersProvider);
    final units = ref.watch(unitsProvider).asData?.value ?? const <Unit>[];
    final unitMap = {for (final u in units) u.id: u.nama};

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateUserSheet(context, units),
        icon: const Icon(Icons.person_add_outlined),
        label: const Text('Tambah Pengguna'),
      ),
      body: CenteredContent(
        maxWidth: 1000,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                children: [
                  TextField(
                    onChanged: (v) => setState(() => _query = v.toLowerCase()),
                    decoration: const InputDecoration(
                      hintText: 'Cari nama atau NIP pengguna...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        FilterChip(
                          label: const Text('Semua peran'),
                          selected: _roleFilter == null,
                          onSelected: (_) => setState(() => _roleFilter = null),
                        ),
                        const SizedBox(width: 8),
                        ...UserRole.values.map((r) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                label: Text(r.label),
                                selected: _roleFilter == r,
                                onSelected: (_) => setState(
                                  () => _roleFilter = _roleFilter == r ? null : r,
                                ),
                              ),
                            )),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: usersAsync.when(
                loading: () => ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: 5,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, _) => const SkeletonBox(height: 76),
                ),
                error: (e, _) => EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Gagal memuat pengguna',
                  subtitle: '$e',
                ),
                data: (users) {
                  final filtered = users.where((u) {
                    if (_roleFilter != null && u.role != _roleFilter) {
                      return false;
                    }
                    if (_query.isNotEmpty) {
                      final matchNama = u.nama.toLowerCase().contains(_query);
                      final matchNip = u.nip.toLowerCase().contains(_query);
                      return matchNama || matchNip;
                    }
                    return true;
                  }).toList();

                  if (filtered.isEmpty) {
                    return const EmptyState(
                      icon: Icons.group_outlined,
                      title: 'Tidak ada pengguna ditemukan',
                      subtitle:
                          'Ubah kata kunci pencarian atau tambah pengguna baru.',
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) {
                      final u = filtered[i];
                      final unitName = unitMap[u.unitId] ?? '-';
                      return Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: u.aktif
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                            child: Icon(
                              u.role.isDisplay
                                  ? Icons.tv_rounded
                                  : Icons.person_outline_rounded,
                            ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  u.nama,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              if (!u.aktif)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .errorContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Nonaktif',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onErrorContainer,
                                        ),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'NIP: ${u.nip} • ${u.role.label} • $unitName',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (action) {
                              if (action == 'edit') {
                                _showEditUserDialog(context, u, units);
                              } else if (action == 'toggle') {
                                _toggleActive(u);
                              } else if (action == 'reset') {
                                _showResetPasswordDialog(context, u);
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'edit',
                                child: ListTile(
                                  dense: true,
                                  leading: Icon(Icons.edit_outlined),
                                  title: Text('Ubah data & peran'),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'toggle',
                                child: ListTile(
                                  dense: true,
                                  leading: Icon(
                                    u.aktif
                                        ? Icons.block_rounded
                                        : Icons.check_circle_outline_rounded,
                                  ),
                                  title: Text(
                                    u.aktif ? 'Nonaktifkan akun' : 'Aktifkan akun',
                                  ),
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'reset',
                                child: ListTile(
                                  dense: true,
                                  leading: Icon(Icons.lock_reset_rounded),
                                  title: Text('Reset kata sandi'),
                                ),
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
          ],
        ),
      ),
    );
  }

  Future<void> _toggleActive(AppUser user) async {
    try {
      await ref
          .read(adminRepoProvider)
          .updateUser(uid: user.uid, aktif: !user.aktif);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              user.aktif
                  ? 'Akun ${user.nama} dinonaktifkan.'
                  : 'Akun ${user.nama} diaktifkan kembali.',
            ),
          ),
        );
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? 'Gagal memperbarui status akun.')),
        );
      }
    }
  }

  Future<void> _showCreateUserSheet(
    BuildContext context,
    List<Unit> units,
  ) async {
    final formKey = GlobalKey<FormState>();
    final nipCtrl = TextEditingController();
    final namaCtrl = TextEditingController();
    final hpCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    var selectedRole = UserRole.pemohon;
    var selectedUnitId = units.isNotEmpty ? units.first.id : '';
    var saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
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
                    'Buat Akun Pengguna',
                    style: Theme.of(ctx).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: nipCtrl,
                    decoration: const InputDecoration(
                      labelText: 'NIP / ID Akun',
                      hintText: 'Contoh: 199501012020121005',
                    ),
                    validator: AppValidators.validateNip,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: namaCtrl,
                    decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                    validator: (v) =>
                        AppValidators.validateRequired(v, 'Nama lengkap'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: hpCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'No. HP / WhatsApp (opsional)',
                    ),
                    validator: AppValidators.validatePhone,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<UserRole>(
                    initialValue: selectedRole,
                    decoration: const InputDecoration(labelText: 'Peran'),
                    items: UserRole.values
                        .map(
                          (r) => DropdownMenuItem(
                            value: r,
                            child: Text(r.label),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => selectedRole = v);
                    },
                  ),
                  if (units.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedUnitId,
                      decoration: const InputDecoration(labelText: 'Unit Kerja'),
                      items: units
                          .map(
                            (u) => DropdownMenuItem(
                              value: u.id,
                              child: Text(u.nama),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setModalState(() => selectedUnitId = v);
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Kata Sandi Awal (min. 6 karakter)',
                    ),
                    validator: AppValidators.validatePassword,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (!(formKey.currentState?.validate() ?? false)) {
                              return;
                            }
                            setModalState(() => saving = true);
                            try {
                              await ref.read(adminRepoProvider).createUser(
                                    nip: nipCtrl.text,
                                    nama: namaCtrl.text,
                                    unitId: selectedUnitId,
                                    role: selectedRole,
                                    noHp: hpCtrl.text,
                                    passwordAwal: passCtrl.text,
                                  );
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Akun pengguna berhasil dibuat.'),
                                  ),
                                );
                              }
                            } on FirebaseFunctionsException catch (e) {
                              setModalState(() => saving = false);
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      e.message ?? 'Gagal membuat pengguna.',
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                    child: saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Simpan Pengguna'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    nipCtrl.dispose();
    namaCtrl.dispose();
    hpCtrl.dispose();
    passCtrl.dispose();
  }

  Future<void> _showEditUserDialog(
    BuildContext context,
    AppUser user,
    List<Unit> units,
  ) async {
    final namaCtrl = TextEditingController(text: user.nama);
    final hpCtrl = TextEditingController(text: user.noHp);
    var role = user.role;
    var unitId = units.any((u) => u.id == user.unitId)
        ? user.unitId
        : (units.isNotEmpty ? units.first.id : '');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Ubah Akun (${user.nip})'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: namaCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: hpCtrl,
                  decoration: const InputDecoration(labelText: 'No. HP'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<UserRole>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'Peran'),
                  items: UserRole.values
                      .map((r) =>
                          DropdownMenuItem(value: r, child: Text(r.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => role = v);
                  },
                ),
                if (units.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: unitId,
                    decoration: const InputDecoration(labelText: 'Unit Kerja'),
                    items: units
                        .map((u) =>
                            DropdownMenuItem(value: u.id, child: Text(u.nama)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDlg(() => unitId = v);
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      try {
        await ref.read(adminRepoProvider).updateUser(
              uid: user.uid,
              nama: namaCtrl.text,
              noHp: hpCtrl.text,
              role: role,
              unitId: unitId,
            );
        if (mounted) {
          ScaffoldMessenger.of(this.context).showSnackBar(
            const SnackBar(content: Text('Data pengguna diperbarui.')),
          );
        }
      } on FirebaseFunctionsException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(this.context).showSnackBar(
            SnackBar(content: Text(e.message ?? 'Gagal memperbarui pengguna.')),
          );
        }
      }
    }
    namaCtrl.dispose();
    hpCtrl.dispose();
  }

  Future<void> _showResetPasswordDialog(
    BuildContext context,
    AppUser user,
  ) async {
    final passCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset Sandi — ${user.nama}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: passCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Kata Sandi Baru (min. 6 karakter)',
            ),
            validator: AppValidators.validatePassword,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(ctx, true);
              }
            },
            child: const Text('Reset Sandi'),
          ),
        ],
      ),
    );

    if (ok == true) {
      try {
        await ref.read(adminRepoProvider).resetUserPassword(
              uid: user.uid,
              passwordBaru: passCtrl.text,
            );
        if (mounted) {
          ScaffoldMessenger.of(this.context).showSnackBar(
            SnackBar(content: Text('Kata sandi ${user.nama} berhasil direset.')),
          );
        }
      } on FirebaseFunctionsException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(this.context).showSnackBar(
            SnackBar(
              content: Text(e.message ?? 'Gagal mereset kata sandi.'),
            ),
          );
        }
      }
    }
    passCtrl.dispose();
  }
}
