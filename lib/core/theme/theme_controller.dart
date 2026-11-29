import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';

const String _kThemePaletteKey = 'pref_theme_palette';
const String _kThemeModeKey = 'pref_theme_mode';

@immutable
class ThemeState {
  const ThemeState({
    this.palette = AppThemePalette.sejuk,
    this.modePref = AppThemeModePref.terang,
  });

  final AppThemePalette palette;
  final AppThemeModePref modePref;

  ThemeMode get themeMode => modePref.themeMode;

  ThemeState copyWith({
    AppThemePalette? palette,
    AppThemeModePref? modePref,
  }) {
    return ThemeState(
      palette: palette ?? this.palette,
      modePref: modePref ?? this.modePref,
    );
  }
}

typedef ThemeRemoteSync = Future<void> Function(String themeKey, String modeKey);

/// Provider sinkronisasi tema opsional ke Firestore `users/{uid}` (dioverride oleh auth layer).
final themeRemoteSyncProvider = Provider<ThemeRemoteSync?>((ref) => null);

/// Provider SharedPreferences (diisi saat startup di `main.dart` atau override di test).
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

/// Flag untuk menonaktifkan fetch GoogleFonts saat widget test.
final useGoogleFontsProvider = Provider<bool>((ref) => true);

class ThemeController extends Notifier<ThemeState> {
  @override
  ThemeState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    if (prefs == null) {
      return const ThemeState();
    }
    final palette = AppThemePalette.fromKey(prefs.getString(_kThemePaletteKey));
    final mode = AppThemeModePref.fromKey(prefs.getString(_kThemeModeKey));
    return ThemeState(palette: palette, modePref: mode);
  }

  Future<void> setPalette(AppThemePalette palette) async {
    state = state.copyWith(palette: palette);
    await _persist();
  }

  Future<void> setMode(AppThemeModePref modePref) async {
    state = state.copyWith(modePref: modePref);
    await _persist();
  }

  /// Terapkan preferensi dari profil Firestore pengguna setelah login.
  Future<void> applyFromUserProfile({
    required String themeKey,
    required String modeKey,
  }) async {
    final nextPalette = AppThemePalette.fromKey(themeKey);
    final nextMode = AppThemeModePref.fromKey(modeKey);
    if (nextPalette == state.palette && nextMode == state.modePref) return;
    state = ThemeState(palette: nextPalette, modePref: nextMode);
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setString(_kThemePaletteKey, nextPalette.key);
    await prefs?.setString(_kThemeModeKey, nextMode.key);
  }

  Future<void> _persist() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setString(_kThemePaletteKey, state.palette.key);
    await prefs?.setString(_kThemeModeKey, state.modePref.key);

    final sync = ref.read(themeRemoteSyncProvider);
    if (sync != null) {
      try {
        await sync(state.palette.key, state.modePref.key);
      } catch (_) {
        // Tetap simpan lokal meski sinkronisasi jaringan tertunda
      }
    }
  }
}

final themeControllerProvider =
    NotifierProvider<ThemeController, ThemeState>(ThemeController.new);
