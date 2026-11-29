import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/theme_controller.dart';
import '../../core/utils/responsive.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../data/repositories/auth_repo.dart';
import '../settings/theme_settings_sheet.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).asData?.value;
    final themeState = ref.watch(themeControllerProvider);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profil'),
        actions: const [
          NotificationBellButton(),
          SizedBox(width: 4),
        ],
      ),
      body: CenteredContent(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Kartu identitas pengguna
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer,
                      child: Text(
                        _initials(user?.nama ?? 'PG'),
                        style: textTheme.titleLarge?.copyWith(
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user?.nama ?? 'Pengguna',
                            style: textTheme.titleLarge,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'NIP: ${user?.nip ?? '-'}',
                            style: textTheme.bodySmall,
                          ),
                          if ((user?.noHp ?? '').isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              user!.noHp,
                              style: textTheme.bodySmall,
                            ),
                          ],
                          const SizedBox(height: 8),
                          Chip(
                            label: Text(user?.role.label ?? 'Pemohon'),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),
                    if (user != null)
                      IconButton(
                        tooltip: 'Ubah kontak',
                        onPressed: () => _showEditContactDialog(
                          context,
                          ref,
                          uid: user.uid,
                          nama: user.nama,
                          noHp: user.noHp,
                        ),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),
            Text('Preferensi', style: textTheme.titleMedium),
            const SizedBox(height: 8),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.palette_outlined),
                    title: const Text('Tampilan & Tema'),
                    subtitle: Text(
                      '${themeState.palette.label} • Mode ${themeState.modePref.label}',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showThemeSettingsSheet(context),
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.notifications_outlined),
                    title: const Text('Notifikasi'),
                    subtitle: const Text('Riwayat pemberitahuan permohonan'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/notifikasi'),
                  ),
                ],
              ),
            ),

            if (user?.role.isAdmin ?? false) ...[
              const SizedBox(height: 20),
              Text('Menu Petugas', style: textTheme.titleMedium),
              const SizedBox(height: 8),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.assessment_outlined),
                      title: const Text('Rekap & Ekspor Laporan'),
                      subtitle: const Text('Statistik, Excel, PDF & Surat Bukti'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.go('/rekap'),
                    ),
                    if (user?.role.isSuperadmin ?? false) ...[
                      const Divider(),
                      ListTile(
                        leading:
                            const Icon(Icons.admin_panel_settings_outlined),
                        title: const Text('Panel Administrasi'),
                        subtitle: const Text(
                          'Ruangan, pengguna, fasilitas, unit, libur & pengaturan',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.go('/admin'),
                      ),
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.tv_rounded),
                        title: const Text('Pratinjau Layar TV Front Office'),
                        subtitle: const Text('Buka papan jadwal layar penuh (/papan)'),
                        trailing: const Icon(Icons.open_in_new_rounded),
                        onTap: () => context.push('/papan'),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: () async {
                await ref.read(authRepoProvider).signOut();
                if (context.mounted) {
                  context.go('/login');
                }
              },
              icon: Icon(Icons.logout_rounded, color: scheme.error),
              label: Text(
                'Keluar dari Akun',
                style: TextStyle(color: scheme.error),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'PG';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  Future<void> _showEditContactDialog(
    BuildContext context,
    WidgetRef ref, {
    required String uid,
    required String nama,
    required String noHp,
  }) async {
    final namaCtrl = TextEditingController(text: nama);
    final hpCtrl = TextEditingController(text: noHp);
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ubah Profil'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: namaCtrl,
                decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                validator: (v) => AppValidators.validateRequired(v, 'Nama'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: hpCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'No. HP / WhatsApp',
                  hintText: '08xxxxxxxxxx',
                ),
                validator: AppValidators.validatePhone,
              ),
            ],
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
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (saved == true) {
      await ref.read(authRepoProvider).updateMyProfile(
            uid,
            nama: namaCtrl.text,
            noHp: hpCtrl.text,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profil berhasil diperbarui')),
        );
      }
    }
    namaCtrl.dispose();
    hpCtrl.dispose();
  }
}
