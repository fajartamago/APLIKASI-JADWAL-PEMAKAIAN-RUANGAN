import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/app_user.dart';
import '../../data/repositories/auth_repo.dart';
import '../../features/admin/admin_hub_page.dart';
import '../../features/approval/approval_queue_page.dart';
import '../../features/auth/login_page.dart';
import '../../features/board/board_page.dart';
import '../../features/booking/booking_form_page.dart';
import '../../features/booking/my_bookings_page.dart';
import '../../features/catalog/catalog_page.dart';
import '../../features/notifications/notifications_page.dart';
import '../../features/profile/profile_page.dart';
import '../../features/reports/recap_page.dart';
import '../../features/room_detail/room_detail_page.dart';
import '../widgets/app_scaffold.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

class _RouterRefreshNotifier extends ChangeNotifier {
  void trigger() => notifyListeners();
}

/// Fungsi murni penentu redirect berbasis auth & peran (mudah diuji unit test).
String? evaluateRouteRedirect({
  required bool authLoading,
  required bool isSignedIn,
  required AppUser? user,
  required String location,
}) {
  if (authLoading) return null;

  final isLogin = location == '/login';

  if (!isSignedIn || user == null) {
    return isLogin ? null : '/login';
  }

  // Peran display hanya boleh mengakses /papan (Aturan R8).
  if (user.role.isDisplay) {
    return location.startsWith('/papan') ? null : '/papan';
  }

  if (isLogin) {
    return '/ruangan';
  }

  if (location.startsWith('/persetujuan') || location.startsWith('/rekap')) {
    if (!user.role.isAdmin) return '/ruangan';
  }

  if (location.startsWith('/admin')) {
    if (!user.role.isSuperadmin) return '/ruangan';
  }

  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefreshNotifier();
  ref.onDispose(refresh.dispose);

  ref.listen(authStateProvider, (_, _) => refresh.trigger());
  ref.listen(currentUserProvider, (_, _) => refresh.trigger());

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/ruangan',
    refreshListenable: refresh,
    redirect: (context, state) {
      final authAsync = ref.read(authStateProvider);
      final profileAsync = ref.read(currentUserProvider);

      final isLoading = authAsync.isLoading ||
          (authAsync.asData?.value != null && profileAsync.isLoading);

      return evaluateRouteRedirect(
        authLoading: isLoading,
        isSignedIn: authAsync.asData?.value != null,
        user: profileAsync.asData?.value,
        location: state.uri.path,
      );
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: '/papan',
        builder: (context, state) => BoardPage(
          temaParam: state.uri.queryParameters['tema'],
          modeParam: state.uri.queryParameters['mode'],
        ),
      ),
      GoRoute(
        path: '/notifikasi',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const NotificationsPage(),
      ),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => AppScaffold(
          currentPath: state.uri.path,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/ruangan',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: CatalogPage(),
            ),
            routes: [
              GoRoute(
                path: ':roomId',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => RoomDetailPage(
                  roomId: state.pathParameters['roomId']!,
                ),
                routes: [
                  GoRoute(
                    path: 'ajukan',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) {
                      final q = state.uri.queryParameters;
                      return BookingFormPage(
                        roomId: state.pathParameters['roomId']!,
                        initialStart: q['mulai'] != null
                            ? DateTime.tryParse(q['mulai']!)
                            : null,
                        initialEnd: q['selesai'] != null
                            ? DateTime.tryParse(q['selesai']!)
                            : null,
                        resubmitBookingId: q['revisiId'],
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/permohonan',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: MyBookingsPage(),
            ),
          ),
          GoRoute(
            path: '/persetujuan',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: ApprovalQueuePage(),
            ),
          ),
          GoRoute(
            path: '/rekap',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: RecapPage(),
            ),
          ),
          GoRoute(
            path: '/admin',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: AdminHubPage(),
            ),
          ),
          GoRoute(
            path: '/profil',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: ProfilePage(),
            ),
          ),
        ],
      ),
    ],
  );
});
