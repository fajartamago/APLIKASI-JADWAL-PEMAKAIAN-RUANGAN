import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/utils/push_notifications.dart';
import 'data/models/app_user.dart';
import 'data/repositories/auth_repo.dart';

class JadwalRuanganApp extends ConsumerWidget {
  const JadwalRuanganApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themeControllerProvider);
    final useGoogleFonts = ref.watch(useGoogleFontsProvider);
    final router = ref.watch(appRouterProvider);

    // Sinkronkan preferensi tema pengguna & daftarkan token FCM setelah login.
    ref.listen<AsyncValue<AppUser?>>(currentUserProvider, (prev, next) {
      final user = next.asData?.value;
      if (user != null && !user.role.isDisplay) {
        ref.read(themeControllerProvider.notifier).applyFromUserProfile(
              themeKey: user.theme,
              modeKey: user.mode,
            );
        if (prev?.asData?.value?.uid != user.uid) {
          registerPushNotificationsIfSupported(
            uid: user.uid,
            authRepo: ref.read(authRepoProvider),
          );
        }
      }
    });

    final lightTheme = AppTheme.build(
      themeState.palette,
      Brightness.light,
      useGoogleFonts: useGoogleFonts,
    );
    final darkTheme = AppTheme.build(
      themeState.palette,
      Brightness.dark,
      useGoogleFonts: useGoogleFonts,
    );

    final isDark = themeState.themeMode == ThemeMode.dark;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      ),
    );

    return MaterialApp.router(
      title: 'Jadwal Ruangan — Kanreg II BKN Surabaya',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: themeState.themeMode,
      routerConfig: router,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [
        Locale('id', 'ID'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
