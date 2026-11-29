import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadwal_ruangan/core/router/app_router.dart';
import 'package:jadwal_ruangan/core/theme/app_theme.dart';
import 'package:jadwal_ruangan/core/theme/theme_controller.dart';
import 'package:jadwal_ruangan/core/widgets/app_scaffold.dart';
import 'package:jadwal_ruangan/data/models/app_user.dart';
import 'package:jadwal_ruangan/data/providers/badge_providers.dart';
import 'package:jadwal_ruangan/data/repositories/auth_repo.dart';
import 'package:jadwal_ruangan/features/settings/theme_settings_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Tema & Mode (10 kombinasi + Teal Sejuk bawaan)', () {
    test('Teal Sejuk terang & gelap menggunakan token warna persis G5.1', () {
      final light = AppTheme.build(
        AppThemePalette.sejuk,
        Brightness.light,
        useGoogleFonts: false,
      );
      expect(light.colorScheme.primary, const Color(0xFF0E7C86));
      expect(light.colorScheme.surface, const Color(0xFFF6FBFB));
      expect(light.colorScheme.onSurface, const Color(0xFF12302F));
      expect(light.colorScheme.primaryContainer, const Color(0xFFD6F1F0));

      final dark = AppTheme.build(
        AppThemePalette.sejuk,
        Brightness.dark,
        useGoogleFonts: false,
      );
      expect(dark.colorScheme.surface, const Color(0xFF0C1B1C));
      expect(dark.colorScheme.surfaceContainer, const Color(0xFF132728));
      expect(dark.colorScheme.primary, const Color(0xFF7ED6D0));
    });

    test('semua 5 palet x 2 mode terbangun tanpa error', () {
      for (final palette in AppThemePalette.values) {
        for (final brightness in Brightness.values) {
          final theme = AppTheme.build(
            palette,
            brightness,
            useGoogleFonts: false,
          );
          expect(theme.brightness, brightness);
          expect(theme.extension<AppStatusColors>(), isNotNull);
        }
      }
    });

    testWidgets('pemilih tema mengganti warna & mode seketika dan tersimpan',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          useGoogleFontsProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) {
              final st = ref.watch(themeControllerProvider);
              return MaterialApp(
                theme: AppTheme.build(
                  st.palette,
                  Brightness.light,
                  useGoogleFonts: false,
                ),
                darkTheme: AppTheme.build(
                  st.palette,
                  Brightness.dark,
                  useGoogleFonts: false,
                ),
                themeMode: st.themeMode,
                home: const Scaffold(body: ThemeSettingsSheet()),
              );
            },
          ),
        ),
      );

      expect(container.read(themeControllerProvider).palette,
          AppThemePalette.sejuk);
      expect(container.read(themeControllerProvider).modePref,
          AppThemeModePref.terang);

      await tester.tap(find.text('Biru Instansi'));
      await tester.pumpAndSettle();
      expect(container.read(themeControllerProvider).palette,
          AppThemePalette.biru);

      await tester.tap(find.text('Gelap'));
      await tester.pumpAndSettle();
      expect(container.read(themeControllerProvider).modePref,
          AppThemeModePref.gelap);

      expect(prefs.getString('pref_theme_palette'), 'biru');
      expect(prefs.getString('pref_theme_mode'), 'gelap');
    });
  });

  group('Kerangka Responsif & Redirect Peran', () {
    test('redirect berbasis peran berjalan benar', () {
      const pemohon = AppUser(
        uid: 'u1',
        nip: '1990',
        nama: 'Budi',
        noHp: '',
        unitId: 'pokja1',
        role: UserRole.pemohon,
        aktif: true,
      );
      const admin = AppUser(
        uid: 'u2',
        nip: '1985',
        nama: 'Siti',
        noHp: '',
        unitId: 'umum',
        role: UserRole.admin,
        aktif: true,
      );
      const display = AppUser(
        uid: 'u3',
        nip: 'tv01',
        nama: 'TV Lobby',
        noHp: '',
        unitId: 'umum',
        role: UserRole.display,
        aktif: true,
      );

      expect(
        evaluateRouteRedirect(
          authLoading: false,
          isSignedIn: false,
          user: null,
          location: '/ruangan',
        ),
        '/login',
      );
      expect(
        evaluateRouteRedirect(
          authLoading: false,
          isSignedIn: true,
          user: display,
          location: '/ruangan',
        ),
        '/papan',
      );
      expect(
        evaluateRouteRedirect(
          authLoading: false,
          isSignedIn: true,
          user: pemohon,
          location: '/persetujuan',
        ),
        '/ruangan',
      );
      expect(
        evaluateRouteRedirect(
          authLoading: false,
          isSignedIn: true,
          user: admin,
          location: '/persetujuan',
        ),
        isNull,
      );
      expect(
        evaluateRouteRedirect(
          authLoading: false,
          isSignedIn: true,
          user: admin,
          location: '/admin',
        ),
        '/ruangan',
      );
    });

    testWidgets('ponsel menampilkan NavigationBar, layar lebar NavigationRail',
        (tester) async {
      const pemohon = AppUser(
        uid: 'u1',
        nip: '1990',
        nama: 'Budi',
        noHp: '',
        unitId: 'pokja1',
        role: UserRole.pemohon,
        aktif: true,
      );

      Widget buildForSize(Size size) {
        return ProviderScope(
          overrides: [
            currentUserProvider.overrideWith((ref) => Stream.value(pemohon)),
            pendingApprovalCountProvider.overrideWith((ref) => Stream.value(0)),
            unreadNotificationCountProvider
                .overrideWith((ref) => Stream.value(0)),
          ],
          child: MediaQuery(
            data: MediaQueryData(size: size),
            child: MaterialApp(
              theme: AppTheme.build(
                AppThemePalette.sejuk,
                Brightness.light,
                useGoogleFonts: false,
              ),
              home: const AppScaffold(
                currentPath: '/ruangan',
                child: SizedBox.expand(),
              ),
            ),
          ),
        );
      }

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildForSize(const Size(390, 844)));
      await tester.pump();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);

      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(buildForSize(const Size(1280, 800)));
      await tester.pump();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });
  });
}
