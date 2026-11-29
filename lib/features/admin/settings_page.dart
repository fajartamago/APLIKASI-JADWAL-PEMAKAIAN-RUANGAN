import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/responsive.dart';
import '../../data/models/app_settings.dart';
import '../../data/repositories/admin_repo.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _leadCtrl = TextEditingController();
  final _maxDurCtrl = TextEditingController();
  final _maxAktifCtrl = TextEditingController();
  final _pengumumanCtrl = TextEditingController();
  final _tvMulaiCtrl = TextEditingController();
  final _tvAkhirCtrl = TextEditingController();
  final _tvScrollCtrl = TextEditingController();

  String _tvTheme = 'sejuk';
  String _tvMode = 'terang';
  bool _initialized = false;
  bool _saving = false;

  @override
  void dispose() {
    _leadCtrl.dispose();
    _maxDurCtrl.dispose();
    _maxAktifCtrl.dispose();
    _pengumumanCtrl.dispose();
    _tvMulaiCtrl.dispose();
    _tvAkhirCtrl.dispose();
    _tvScrollCtrl.dispose();
    super.dispose();
  }

  void _syncFrom(AppSettings s) {
    if (_initialized) return;
    _leadCtrl.text = '${s.minLeadHours}';
    _maxDurCtrl.text = '${s.maxDurasiJam}';
    _maxAktifCtrl.text = '${s.maxAktifPerPemohon}';
    _pengumumanCtrl.text = s.pengumumanTV;
    _tvMulaiCtrl.text = s.tvJamAktifMulai;
    _tvAkhirCtrl.text = s.tvJamAktifAkhir;
    _tvScrollCtrl.text = '${s.tvBergulirDetik}';
    _tvTheme = s.tvTheme;
    _tvMode = s.tvMode;
    _initialized = true;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final next = AppSettings(
        minLeadHours: int.tryParse(_leadCtrl.text.trim()) ?? 0,
        maxDurasiJam: int.tryParse(_maxDurCtrl.text.trim()) ?? 0,
        maxAktifPerPemohon: int.tryParse(_maxAktifCtrl.text.trim()) ?? 0,
        pengumumanTV: _pengumumanCtrl.text.trim(),
        tvJamAktifMulai: _tvMulaiCtrl.text.trim().isEmpty
            ? '07:00'
            : _tvMulaiCtrl.text.trim(),
        tvJamAktifAkhir: _tvAkhirCtrl.text.trim().isEmpty
            ? '17:00'
            : _tvAkhirCtrl.text.trim(),
        tvBergulirDetik:
            (int.tryParse(_tvScrollCtrl.text.trim()) ?? 10).clamp(4, 60),
        tvTheme: _tvTheme,
        tvMode: _tvMode,
      );
      await ref.read(adminRepoProvider).saveSettings(next);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pengaturan sistem berhasil disimpan.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(appSettingsProvider);
    final textTheme = Theme.of(context).textTheme;

    settingsAsync.whenData(_syncFrom);

    return CenteredContent(
      maxWidth: 760,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Aturan Pengajuan (R4)', style: textTheme.titleLarge),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextField(
                    controller: _leadCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Batas minimal pengajuan sebelum acara (jam)',
                      helperText: 'Isi 0 untuk bebas (boleh kurang dari 1 menit)',
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _maxDurCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Durasi maksimal per permohonan (jam)',
                      helperText: 'Isi 0 untuk tanpa batas',
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _maxAktifCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Maksimal permohonan aktif per pemohon',
                      helperText: 'Isi 0 untuk tanpa batas',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Pengaturan Layar TV Front Office (/papan)',
              style: textTheme.titleLarge),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextField(
                    controller: _pengumumanCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Teks Pengumuman Berjalan (Footer TV)',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _tvMulaiCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Jam Aktif Mulai (HH:mm)',
                            hintText: '07:00',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _tvAkhirCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Jam Aktif Akhir (HH:mm)',
                            hintText: '17:00',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _tvScrollCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Interval gulir otomatis kartu TV (detik)',
                      helperText: 'Bawaan: 10 detik',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _tvTheme,
                          decoration:
                              const InputDecoration(labelText: 'Tema TV'),
                          items: AppThemePalette.values
                              .map(
                                (p) => DropdownMenuItem(
                                  value: p.key,
                                  child: Text(p.label),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _tvTheme = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _tvMode,
                          decoration:
                              const InputDecoration(labelText: 'Mode TV'),
                          items: const [
                            DropdownMenuItem(
                              value: 'terang',
                              child: Text('Terang'),
                            ),
                            DropdownMenuItem(
                              value: 'gelap',
                              child: Text('Gelap'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _tvMode = v);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: Text(_saving ? 'Menyimpan...' : 'Simpan Pengaturan'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
