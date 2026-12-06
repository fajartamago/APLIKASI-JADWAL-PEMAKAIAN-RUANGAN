import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// 5 pilihan palet tema sesuai Bagian G1 & G5 (Teal Sejuk sebagai bawaan).
enum AppThemePalette {
  sejuk('sejuk', 'Teal Sejuk', Color(0xFF0E7C86)),
  biru('biru', 'Biru Instansi', Color(0xFF1F4E8C)),
  hijau('hijau', 'Hijau Zamrud', Color(0xFF1B6B45)),
  ungu('ungu', 'Ungu Senja', Color(0xFF5B3FA0)),
  oranye('oranye', 'Oranye Hangat', Color(0xFFB4500F));

  const AppThemePalette(this.key, this.label, this.seedColor);

  final String key;
  final String label;
  final Color seedColor;

  static AppThemePalette fromKey(String? key) {
    return AppThemePalette.values.firstWhere(
      (p) => p.key == key,
      orElse: () => AppThemePalette.sejuk,
    );
  }
}

/// 3 opsi mode tampilan sesuai Bagian G1 (Terang, Gelap, Ikuti sistem).
enum AppThemeModePref {
  terang('terang', 'Terang', ThemeMode.light),
  gelap('gelap', 'Gelap', ThemeMode.dark),
  sistem('sistem', 'Sistem', ThemeMode.system);

  const AppThemeModePref(this.key, this.label, this.themeMode);

  final String key;
  final String label;
  final ThemeMode themeMode;

  static AppThemeModePref fromKey(String? key) {
    return AppThemeModePref.values.firstWhere(
      (m) => m.key == key,
      orElse: () => AppThemeModePref.terang,
    );
  }
}

/// Warna status semantik (latar lembut + teks kontras >= 4,5:1, selalu disertai ikon).
@immutable
class AppStatusColors extends ThemeExtension<AppStatusColors> {
  const AppStatusColors({
    required this.tersediaBg,
    required this.tersediaFg,
    required this.menungguBg,
    required this.menungguFg,
    required this.disetujuiBg,
    required this.disetujuiFg,
    required this.diblokirBg,
    required this.diblokirFg,
    required this.revisiBg,
    required this.revisiFg,
    required this.ditolakBg,
    required this.ditolakFg,
    required this.dibatalkanBg,
    required this.dibatalkanFg,
    required this.selesaiBg,
    required this.selesaiFg,
    required this.cardShadow,
  });

  final Color tersediaBg;
  final Color tersediaFg;
  final Color menungguBg;
  final Color menungguFg;
  final Color disetujuiBg;
  final Color disetujuiFg;
  final Color diblokirBg;
  final Color diblokirFg;
  final Color revisiBg;
  final Color revisiFg;
  final Color ditolakBg;
  final Color ditolakFg;
  final Color dibatalkanBg;
  final Color dibatalkanFg;
  final Color selesaiBg;
  final Color selesaiFg;
  final Color cardShadow;

  static const AppStatusColors light = AppStatusColors(
    tersediaBg: Color(0xFFDFF4E8),
    tersediaFg: Color(0xFF1E7A52),
    menungguBg: Color(0xFFFFF1D0),
    menungguFg: Color(0xFF8A5A00),
    disetujuiBg: Color(0xFFFCE4E6),
    disetujuiFg: Color(0xFFA8323E),
    diblokirBg: Color(0xFFE6ECEC),
    diblokirFg: Color(0xFF4A5A5A),
    revisiBg: Color(0xFFFDEBD0),
    revisiFg: Color(0xFF8E4600),
    ditolakBg: Color(0xFFFBE3E5),
    ditolakFg: Color(0xFF9E2A36),
    dibatalkanBg: Color(0xFFECEFF1),
    dibatalkanFg: Color(0xFF4F5D64),
    selesaiBg: Color(0xFFD8F1EE),
    selesaiFg: Color(0xFF0E6866),
    cardShadow: Color(0x140E7C86),
  );

  static const AppStatusColors dark = AppStatusColors(
    tersediaBg: Color(0xFF133A2A),
    tersediaFg: Color(0xFF83E5B4),
    menungguBg: Color(0xFF3E2E0B),
    menungguFg: Color(0xFFFFD87D),
    disetujuiBg: Color(0xFF45191F),
    disetujuiFg: Color(0xFFFFA5AD),
    diblokirBg: Color(0xFF232F30),
    diblokirFg: Color(0xFFB7C9CA),
    revisiBg: Color(0xFF42260D),
    revisiFg: Color(0xFFFFBD78),
    ditolakBg: Color(0xFF45191F),
    ditolakFg: Color(0xFFFFA5AD),
    dibatalkanBg: Color(0xFF232B2E),
    dibatalkanFg: Color(0xFFB4C3C9),
    selesaiBg: Color(0xFF11393B),
    selesaiFg: Color(0xFF7ED6D0),
    cardShadow: Color(0x33000000),
  );

  @override
  AppStatusColors copyWith({
    Color? tersediaBg,
    Color? tersediaFg,
    Color? menungguBg,
    Color? menungguFg,
    Color? disetujuiBg,
    Color? disetujuiFg,
    Color? diblokirBg,
    Color? diblokirFg,
    Color? revisiBg,
    Color? revisiFg,
    Color? ditolakBg,
    Color? ditolakFg,
    Color? dibatalkanBg,
    Color? dibatalkanFg,
    Color? selesaiBg,
    Color? selesaiFg,
    Color? cardShadow,
  }) {
    return AppStatusColors(
      tersediaBg: tersediaBg ?? this.tersediaBg,
      tersediaFg: tersediaFg ?? this.tersediaFg,
      menungguBg: menungguBg ?? this.menungguBg,
      menungguFg: menungguFg ?? this.menungguFg,
      disetujuiBg: disetujuiBg ?? this.disetujuiBg,
      disetujuiFg: disetujuiFg ?? this.disetujuiFg,
      diblokirBg: diblokirBg ?? this.diblokirBg,
      diblokirFg: diblokirFg ?? this.diblokirFg,
      revisiBg: revisiBg ?? this.revisiBg,
      revisiFg: revisiFg ?? this.revisiFg,
      ditolakBg: ditolakBg ?? this.ditolakBg,
      ditolakFg: ditolakFg ?? this.ditolakFg,
      dibatalkanBg: dibatalkanBg ?? this.dibatalkanBg,
      dibatalkanFg: dibatalkanFg ?? this.dibatalkanFg,
      selesaiBg: selesaiBg ?? this.selesaiBg,
      selesaiFg: selesaiFg ?? this.selesaiFg,
      cardShadow: cardShadow ?? this.cardShadow,
    );
  }

  @override
  AppStatusColors lerp(ThemeExtension<AppStatusColors>? other, double t) {
    if (other is! AppStatusColors) return this;
    return AppStatusColors(
      tersediaBg: Color.lerp(tersediaBg, other.tersediaBg, t)!,
      tersediaFg: Color.lerp(tersediaFg, other.tersediaFg, t)!,
      menungguBg: Color.lerp(menungguBg, other.menungguBg, t)!,
      menungguFg: Color.lerp(menungguFg, other.menungguFg, t)!,
      disetujuiBg: Color.lerp(disetujuiBg, other.disetujuiBg, t)!,
      disetujuiFg: Color.lerp(disetujuiFg, other.disetujuiFg, t)!,
      diblokirBg: Color.lerp(diblokirBg, other.diblokirBg, t)!,
      diblokirFg: Color.lerp(diblokirFg, other.diblokirFg, t)!,
      revisiBg: Color.lerp(revisiBg, other.revisiBg, t)!,
      revisiFg: Color.lerp(revisiFg, other.revisiFg, t)!,
      ditolakBg: Color.lerp(ditolakBg, other.ditolakBg, t)!,
      ditolakFg: Color.lerp(ditolakFg, other.ditolakFg, t)!,
      dibatalkanBg: Color.lerp(dibatalkanBg, other.dibatalkanBg, t)!,
      dibatalkanFg: Color.lerp(dibatalkanFg, other.dibatalkanFg, t)!,
      selesaiBg: Color.lerp(selesaiBg, other.selesaiBg, t)!,
      selesaiFg: Color.lerp(selesaiFg, other.selesaiFg, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
    );
  }
}

class AppTheme {
  AppTheme._();

  static ColorScheme buildColorScheme(
    AppThemePalette palette,
    Brightness brightness,
  ) {
    final base = ColorScheme.fromSeed(
      seedColor: palette.seedColor,
      brightness: brightness,
    );

    if (palette == AppThemePalette.sejuk) {
      if (brightness == Brightness.light) {
        // Token persis G5.1 Teal Sejuk (mode terang)
        return base.copyWith(
          primary: const Color(0xFF0E7C86),
          onPrimary: const Color(0xFFFFFFFF),
          primaryContainer: const Color(0xFFD6F1F0),
          onPrimaryContainer: const Color(0xFF08494F),
          secondary: const Color(0xFF5BB8A9),
          onSecondary: const Color(0xFF083B35),
          secondaryContainer: const Color(0xFFDDF3EE),
          onSecondaryContainer: const Color(0xFF0B4740),
          surface: const Color(0xFFF6FBFB),
          surfaceContainerLowest: const Color(0xFFFFFFFF),
          surfaceContainerLow: const Color(0xFFFFFFFF),
          surfaceContainer: const Color(0xFFFFFFFF),
          surfaceContainerHigh: const Color(0xFFE8F4F3),
          surfaceContainerHighest: const Color(0xFFE8F4F3),
          outline: const Color(0xFFC7DDDC),
          outlineVariant: const Color(0xFFC7DDDC),
          onSurface: const Color(0xFF12302F),
          onSurfaceVariant: const Color(0xFF55706F),
        );
      } else {
        // Token persis G5.1 Teal Sejuk (mode gelap)
        return base.copyWith(
          primary: const Color(0xFF7ED6D0),
          onPrimary: const Color(0xFF053336),
          primaryContainer: const Color(0xFF124B4F),
          onPrimaryContainer: const Color(0xFFD6F1F0),
          secondary: const Color(0xFF5BB8A9),
          onSecondary: const Color(0xFF06322D),
          surface: const Color(0xFF0C1B1C),
          surfaceContainerLowest: const Color(0xFF0A1617),
          surfaceContainerLow: const Color(0xFF102223),
          surfaceContainer: const Color(0xFF132728),
          surfaceContainerHigh: const Color(0xFF1A3335),
          surfaceContainerHighest: const Color(0xFF213D3F),
          outline: const Color(0xFF274344),
          outlineVariant: const Color(0xFF274344),
          onSurface: const Color(0xFFE6F3F2),
          onSurfaceVariant: const Color(0xFF9DB8B6),
        );
      }
    }

    // 4 tema lain tetap mempertahankan ruang lapang, kartu bersih & garis halus
    if (palette == AppThemePalette.biru && brightness == Brightness.light) {
      return base.copyWith(
        primary: const Color(0xFF1E4E8C),
        onPrimary: const Color(0xFFFFFFFF),
        primaryContainer: const Color(0xFFEAF1F9),
        onPrimaryContainer: const Color(0xFF143663),
        surface: const Color(0xFFF4F7FA),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: const Color(0xFFFFFFFF),
        surfaceContainer: const Color(0xFFFFFFFF),
        surfaceContainerHigh: const Color(0xFFEDF2F8),
        surfaceContainerHighest: const Color(0xFFE4ECF5),
        outline: const Color(0xFFCDD9E7),
        outlineVariant: const Color(0xFFDCE5F0),
        onSurface: const Color(0xFF111827),
        onSurfaceVariant: const Color(0xFF5B6B7E),
      );
    }
    if (brightness == Brightness.light) {
      return base.copyWith(
        surface: Color.alphaBlend(
          palette.seedColor.withValues(alpha: 0.03),
          const Color(0xFFFFFFFF),
        ),
        surfaceContainer: const Color(0xFFFFFFFF),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
      );
    }
    return base;
  }

  static ThemeData build(
    AppThemePalette palette,
    Brightness brightness, {
    bool useGoogleFonts = true,
  }) {
    final scheme = buildColorScheme(palette, brightness);
    final statusColors =
        brightness == Brightness.light ? AppStatusColors.light : AppStatusColors.dark;

    final baseTextTheme = ThemeData(
      brightness: brightness,
      useMaterial3: true,
    ).textTheme;

    TextTheme interTheme = baseTextTheme;
    if (useGoogleFonts) {
      try {
        final interStyle = GoogleFonts.inter();
        interTheme = baseTextTheme.apply(
          fontFamily: interStyle.fontFamily,
          fontFamilyFallback: interStyle.fontFamilyFallback,
        );
      } catch (_) {
        interTheme = baseTextTheme;
      }
    }

    final textTheme = interTheme.copyWith(
      headlineMedium: interTheme.headlineMedium?.copyWith(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
        letterSpacing: -0.3,
      ),
      headlineSmall: interTheme.headlineSmall?.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
        letterSpacing: -0.2,
      ),
      titleLarge: interTheme.titleLarge?.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      titleMedium: interTheme.titleMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      bodyLarge: interTheme.bodyLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: scheme.onSurface,
        height: 1.45,
      ),
      bodyMedium: interTheme.bodyMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: scheme.onSurface,
        height: 1.45,
      ),
      bodySmall: interTheme.bodySmall?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: scheme.onSurfaceVariant,
      ),
      labelLarge: interTheme.labelLarge?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
      labelMedium: interTheme.labelMedium?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      textTheme: textTheme,
      extensions: [statusColors],
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: textTheme.headlineSmall?.copyWith(fontSize: 20),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.outlineVariant, width: 1),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerHighest,
        selectedColor: scheme.primaryContainer,
        labelStyle: textTheme.bodySmall?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: textTheme.bodySmall?.copyWith(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w600,
        ),
        side: BorderSide(color: scheme.outlineVariant),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.error),
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          side: BorderSide(color: scheme.outline),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
        height: 72,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: scheme.onPrimaryContainer, size: 24);
          }
          return IconThemeData(color: scheme.onSurfaceVariant, size: 24);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return textTheme.labelMedium?.copyWith(
              color: scheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            );
          }
          return textTheme.labelMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
            fontSize: 12,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

extension AppStatusColorsContext on BuildContext {
  AppStatusColors get statusColors =>
      Theme.of(this).extension<AppStatusColors>() ?? AppStatusColors.light;
}
