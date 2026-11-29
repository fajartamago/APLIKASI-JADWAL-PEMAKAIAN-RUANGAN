import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/datetime_utils.dart';
import '../../core/utils/responsive.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/repositories/admin_repo.dart';

class HolidaysPage extends ConsumerWidget {
  const HolidaysPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final holidaysAsync = ref.watch(holidaysProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddHolidayDialog(context, ref),
        icon: const Icon(Icons.event_busy_outlined),
        label: const Text('Tambah Hari Libur'),
      ),
      body: CenteredContent(
        maxWidth: 800,
        child: holidaysAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: SkeletonBox(height: 80),
          ),
          error: (e, _) => EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Gagal memuat hari libur',
            subtitle: '$e',
          ),
          data: (holidays) {
            if (holidays.isEmpty) {
              return const EmptyState(
                icon: Icons.calendar_today_outlined,
                title: 'Belum ada hari libur terdaftar',
                subtitle:
                    'Tanggal yang ditandai sebagai hari libur tidak dapat dipinjam (Aturan R4).',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: holidays.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                final h = holidays[i];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.event_busy_rounded),
                    title: Text(h.nama),
                    subtitle: Text(h.id),
                    trailing: IconButton(
                      tooltip: 'Hapus hari libur',
                      onPressed: () =>
                          ref.read(adminRepoProvider).deleteHoliday(h.id),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: Theme.of(context).colorScheme.error,
                      ),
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

  Future<void> _showAddHolidayDialog(BuildContext context, WidgetRef ref) async {
    var pickedDate = DateTime.now().add(const Duration(days: 1));
    final namaCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Tambah Hari Libur'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: pickedDate,
                    firstDate: DateTime(2025),
                    lastDate: DateTime(2035),
                    locale: const Locale('id', 'ID'),
                  );
                  if (d != null) setDlg(() => pickedDate = d);
                },
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(DateTimeUtils.holidayKey(pickedDate)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: namaCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Hari Libur / Cuti Bersama',
                  hintText: 'Contoh: Hari Kemerdekaan RI',
                ),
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
                if (namaCtrl.text.trim().isNotEmpty) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      final dateKey =
          '${pickedDate.year.toString().padLeft(4, '0')}-'
          '${pickedDate.month.toString().padLeft(2, '0')}-'
          '${pickedDate.day.toString().padLeft(2, '0')}';
      await ref.read(adminRepoProvider).saveHoliday(
            dateKey: dateKey,
            nama: namaCtrl.text,
          );
    }
    namaCtrl.dispose();
  }
}
