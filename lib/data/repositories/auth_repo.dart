import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/theme_controller.dart';
import '../../core/utils/validators.dart';
import '../models/app_user.dart';
import '../providers/firebase_providers.dart';

class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AuthRepository {
  AuthRepository({
    required this.auth,
    required this.firestore,
  });

  final FirebaseAuth auth;
  final FirebaseFirestore firestore;

  Stream<User?> authStateChanges() => auth.authStateChanges();

  User? get currentFirebaseUser => auth.currentUser;

  Stream<AppUser?> watchUserProfile(String uid) {
    return firestore.collection('users').doc(uid).snapshots().map((snap) {
      if (!snap.exists) return null;
      return AppUser.fromDoc(snap);
    });
  }

  Future<AppUser?> getUserProfile(String uid) async {
    final snap = await firestore.collection('users').doc(uid).get();
    if (!snap.exists) return null;
    return AppUser.fromDoc(snap);
  }

  /// Login memakai NIP -> dikonversi otomatis menjadi `<nip>@kanreg2.bkn.local`.
  Future<AppUser> signInWithNip({
    required String nip,
    required String password,
  }) async {
    final email = AppValidators.nipToEmail(nip);
    try {
      final cred = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user?.uid;
      if (uid == null) {
        throw const AuthException('Gagal membaca sesi masuk. Coba lagi.');
      }
      final profile = await getUserProfile(uid);
      if (profile == null) {
        await auth.signOut();
        throw const AuthException(
          'Profil akun belum terdaftar di sistem. Hubungi Pranata Komputer.',
        );
      }
      if (!profile.aktif) {
        await auth.signOut();
        throw const AuthException(
          'Akun Anda sedang dinonaktifkan. Hubungi Pranata Komputer.',
        );
      }
      return profile;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapAuthError(e));
    }
  }

  Future<void> signOut() => auth.signOut();

  Future<void> updateThemePreference(
    String uid, {
    required String theme,
    required String mode,
  }) {
    return firestore.collection('users').doc(uid).update({
      'theme': theme,
      'mode': mode,
    });
  }

  Future<void> updateMyProfile(
    String uid, {
    required String nama,
    required String noHp,
  }) {
    return firestore.collection('users').doc(uid).update({
      'nama': nama.trim(),
      'noHp': noHp.trim(),
    });
  }

  Future<void> registerFcmToken(String uid, String token) {
    return firestore.collection('users').doc(uid).update({
      'fcmTokens': FieldValue.arrayUnion([token]),
    });
  }

  static String _mapAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
      case 'invalid-email':
        return 'NIP atau kata sandi tidak sesuai. Periksa kembali lalu coba lagi.';
      case 'user-disabled':
        return 'Akun Anda dinonaktifkan. Hubungi Pranata Komputer.';
      case 'too-many-requests':
        return 'Terlalu banyak percobaan masuk. Tunggu beberapa menit lalu coba lagi.';
      case 'network-request-failed':
        return 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.';
      default:
        return e.message ?? 'Terjadi kendala saat masuk (${e.code}).';
    }
  }
}

final authRepoProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    auth: ref.watch(firebaseAuthProvider),
    firestore: ref.watch(firestoreProvider),
  );
});

/// Stream status autentikasi Firebase Auth.
final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authRepoProvider).authStateChanges();
});

/// Stream profil [AppUser] pengguna yang sedang login.
final currentUserProvider = StreamProvider<AppUser?>((ref) {
  final authAsync = ref.watch(authStateProvider);
  final user = authAsync.asData?.value;
  if (user == null) {
    return Stream.value(null);
  }
  return ref.watch(authRepoProvider).watchUserProfile(user.uid);
});

/// Menghubungkan [ThemeController] agar perubahan tema tersimpan ke `users/{uid}`.
final authThemeSyncOverrideProvider = Provider<ThemeRemoteSync?>((ref) {
  final user = ref.watch(currentUserProvider).asData?.value;
  if (user == null || user.role.isDisplay) return null;
  final repo = ref.watch(authRepoProvider);
  return (theme, mode) => repo.updateThemePreference(
        user.uid,
        theme: theme,
        mode: mode,
      );
});
