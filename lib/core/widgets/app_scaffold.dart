import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/app_user.dart';
import '../../data/providers/badge_providers.dart';
import '../../data/repositories/auth_repo.dart';
import '../../features/settings/theme_settings_sheet.dart';
import '../utils/responsive.dart';

class _NavItem {
  const _NavItem({
    required this.route,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.badgeCount = 0,
  });

  final String route;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final int badgeCount;
}

/// Kerangka navigasi responsif sesuai G3, G5.2, dan G5.4:
/// - Ponsel portrait (compact): Material 3 NavigationBar di bawah (3 item pemohon, 4 item admin).
/// - Tablet / desktop / lanskap ponsel: NavigationRail di sisi kiri (diperluas pada expanded >= 840 dp).
class AppScaffold extends ConsumerWidget {
  const AppScaffold({
    super.key,
    required this.currentPath,
    required this.child,
  });

  final String currentPath;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).asData?.value;
    final role = user?.role ?? UserRole.pemohon;
    final pendingCount =
        ref.watch(pendingApprovalCountProvider).asData?.value ?? 0;
    final useRail = ResponsiveMetrics.useNavigationRail(context);
    final sizeClass = WindowSizeClass.of(context);
    final scheme = Theme.of(context).colorScheme;

    final items = _buildNavItems(
      role: role,
      useRail: useRail,
      pendingCount: pendingCount,
    );

    final selectedIndex = _resolveSelectedIndex(items, currentPath);

    void onDestinationSelected(int index) {
      if (index < 0 || index >= items.length) return;
      context.go(items[index].route);
    }

    if (useRail) {
      final extended = sizeClass.isExpanded;
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              NavigationRail(
                extended: extended,
                minWidth: 76,
                minExtendedWidth: 224,
                selectedIndex: selectedIndex,
                onDestinationSelected: onDestinationSelected,
                leading: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset(
                          'assets/images/logo_bkn.png',
                          width: 36,
                          height: 36,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.meeting_room_rounded,
                            size: 32,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      if (extended) ...[
                        const SizedBox(width: 10),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Jadwal Ruangan',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontSize: 15),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                'Kanreg II BKN',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(fontSize: 11),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                trailing: Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: IconButton(
                        tooltip: 'Ubah tema & mode',
                        onPressed: () => showThemeSettingsSheet(context),
                        icon: const Icon(Icons.palette_outlined),
                      ),
                    ),
                  ),
                ),
                destinations: items.map((item) {
                  return NavigationRailDestination(
                    icon: _BadgedIcon(
                      icon: item.icon,
                      count: item.badgeCount,
                    ),
                    selectedIcon: _BadgedIcon(
                      icon: item.selectedIcon,
                      count: item.badgeCount,
                    ),
                    label: Text(item.label),
                  );
                }).toList(),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: child),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: child,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: scheme.outlineVariant, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: onDestinationSelected,
          destinations: items.map((item) {
            return NavigationDestination(
              icon: _BadgedIcon(icon: item.icon, count: item.badgeCount),
              selectedIcon: _BadgedIcon(
                icon: item.selectedIcon,
                count: item.badgeCount,
              ),
              label: item.label,
            );
          }).toList(),
        ),
      ),
    );
  }

  List<_NavItem> _buildNavItems({
    required UserRole role,
    required bool useRail,
    required int pendingCount,
  }) {
    final items = <_NavItem>[
      const _NavItem(
        route: '/ruangan',
        label: 'Ruangan',
        icon: Icons.meeting_room_outlined,
        selectedIcon: Icons.meeting_room_rounded,
      ),
      const _NavItem(
        route: '/permohonan',
        label: 'Permohonan',
        icon: Icons.event_note_outlined,
        selectedIcon: Icons.event_note_rounded,
      ),
    ];

    if (role.isAdmin) {
      items.add(
        _NavItem(
          route: '/persetujuan',
          label: 'Persetujuan',
          icon: Icons.fact_check_outlined,
          selectedIcon: Icons.fact_check_rounded,
          badgeCount: pendingCount,
        ),
      );
    }

    if (useRail && role.isAdmin) {
      items.add(
        const _NavItem(
          route: '/rekap',
          label: 'Rekap',
          icon: Icons.assessment_outlined,
          selectedIcon: Icons.assessment_rounded,
        ),
      );
    }

    if (useRail && role.isSuperadmin) {
      items.add(
        const _NavItem(
          route: '/admin',
          label: 'Admin',
          icon: Icons.admin_panel_settings_outlined,
          selectedIcon: Icons.admin_panel_settings_rounded,
        ),
      );
    }

    items.add(
      const _NavItem(
        route: '/profil',
        label: 'Profil',
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
      ),
    );

    return items;
  }

  int _resolveSelectedIndex(List<_NavItem> items, String path) {
    for (var i = 0; i < items.length; i++) {
      if (path.startsWith(items[i].route)) {
        return i;
      }
    }
    // Pada ponsel, rute /rekap dan /admin diakses dari tab Profil.
    if (path.startsWith('/rekap') || path.startsWith('/admin')) {
      final profileIdx = items.indexWhere((e) => e.route == '/profil');
      if (profileIdx != -1) return profileIdx;
    }
    return 0;
  }
}

class _BadgedIcon extends StatelessWidget {
  const _BadgedIcon({required this.icon, required this.count});

  final IconData icon;
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return Icon(icon);
    return Badge(
      label: Text(count > 99 ? '99+' : '$count'),
      child: Icon(icon),
    );
  }
}

/// Tombol lonceng notifikasi dengan badge belum dibaca untuk AppBar (G5.2).
class NotificationBellButton extends ConsumerWidget {
  const NotificationBellButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread =
        ref.watch(unreadNotificationCountProvider).asData?.value ?? 0;

    return IconButton(
      tooltip: unread > 0 ? 'Notifikasi ($unread belum dibaca)' : 'Notifikasi',
      onPressed: () => context.push('/notifikasi'),
      icon: unread > 0
          ? Badge(
              label: Text(unread > 99 ? '99+' : '$unread'),
              child: const Icon(Icons.notifications_outlined),
            )
          : const Icon(Icons.notifications_outlined),
    );
  }
}
