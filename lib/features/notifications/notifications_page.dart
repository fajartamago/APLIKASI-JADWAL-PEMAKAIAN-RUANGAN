import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/datetime_utils.dart';
import '../../core/utils/responsive.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/repositories/auth_repo.dart';
import '../../data/repositories/booking_repo.dart';

/// Halaman daftar notifikasi dengan indikator belum dibaca (G3.9 & G5.3).
class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).asData?.value;
    final notifsAsync = ref.watch(myNotificationsProvider);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifikasi'),
        actions: [
          if (user != null)
            TextButton(
              onPressed: () =>
                  ref.read(bookingRepoProvider).markAllNotificationsRead(user.uid),
              child: const Text('Tandai dibaca'),
            ),
        ],
      ),
      body: CenteredContent(
        maxWidth: 760,
        child: notifsAsync.when(
          loading: () => ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: 4,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, _) => const SkeletonBox(height: 74),
          ),
          error: (e, _) => EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Gagal memuat notifikasi',
            subtitle: '$e',
          ),
          data: (items) {
            if (items.isEmpty) {
              return const EmptyState(
                icon: Icons.notifications_none_rounded,
                title: 'Belum ada notifikasi',
                subtitle:
                    'Pemberitahuan status permohonan dan persetujuan akan muncul di sini.',
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                final n = items[i];
                return Card(
                  clipBehavior: Clip.antiAlias,
                  color: n.dibaca
                      ? scheme.surfaceContainer
                      : scheme.primaryContainer.withValues(alpha: 0.35),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: n.dibaca
                          ? scheme.surfaceContainerHighest
                          : scheme.primaryContainer,
                      child: Icon(
                        n.dibaca
                            ? Icons.notifications_none_rounded
                            : Icons.notifications_active_outlined,
                        color: n.dibaca
                            ? scheme.onSurfaceVariant
                            : scheme.onPrimaryContainer,
                      ),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            n.judul,
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight:
                                  n.dibaca ? FontWeight.w500 : FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!n.dibaca)
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(n.isi, style: textTheme.bodyMedium),
                        if (n.createdAt != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${DateTimeUtils.formatDate(n.createdAt!)} • ${DateTimeUtils.formatTime(n.createdAt!)} WIB',
                            style: textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                    onTap: n.dibaca
                        ? null
                        : () => ref
                            .read(bookingRepoProvider)
                            .markNotificationRead(n.id),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
