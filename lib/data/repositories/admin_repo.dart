import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/validators.dart';
import '../../firebase_options.dart';
import '../models/app_settings.dart';
import '../models/app_user.dart';
import '../models/facility.dart';
import '../models/unit.dart';
import '../providers/firebase_providers.dart';

class AdminRepository {
  AdminRepository({
    required this.firestore,
    this.auth,
    this.functions,
  });

  final FirebaseFirestore firestore;
  final FirebaseAuth? auth;
  final FirebaseFunctions? functions;

  static const String _secondaryAppName = 'adminUserCreator';

  Future<FirebaseAuth> _getSecondaryAuth() async {
    FirebaseApp secondaryApp;
    try {
      secondaryApp = Firebase.app(_secondaryAppName);
    } catch (_) {
      secondaryApp = await Firebase.initializeApp(
        name: _secondaryAppName,
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    return FirebaseAuth.instanceFor(app: secondaryApp);
  }

  // --- Pengguna (kompatibel Firebase Spark gratis tanpa Cloud Functions) ---

  Stream<List<AppUser>> watchUsers() {
    return firestore
        .collection('users')
        .orderBy('nama')
        .snapshots()
        .map((s) => s.docs.map(AppUser.fromDoc).toList());
  }

  Future<String> createUser({
    required String nip,
    required String nama,
    required String unitId,
    required UserRole role,
    required String passwordAwal,
    String noHp = '',
  }) async {
    final cleanNip = nip.trim();
    final cleanNama = nama.trim();
    final cleanUnitId = unitId.trim();
    final cleanNoHp = noHp.trim();

    if (AppValidators.validateNip(cleanNip) != null) {
      throw FirebaseFunctionsException(
        code: 'invalid-argument',
        message: 'Format NIP tidak valid (4–30 karakter huruf/angka).',
      );
    }
    if (cleanNama.isEmpty) {
      throw FirebaseFunctionsException(
        code: 'invalid-argument',
        message: 'Nama lengkap wajib diisi.',
      );
    }
    if (passwordAwal.length < 6) {
      throw FirebaseFunctionsException(
        code: 'invalid-argument',
        message: 'Kata sandi awal minimal 6 karakter.',
      );
    }

    final email = AppValidators.nipToEmail(cleanNip);
    final secondaryAuth = await _getSecondaryAuth();

    try {
      final cred = await secondaryAuth.createUserWithEmailAndPassword(
        email: email,
        password: passwordAwal,
      );
      final newUid = cred.user?.uid;
      if (newUid == null) {
        throw FirebaseFunctionsException(
          code: 'internal',
          message: 'Gagal membuat akun pengguna.',
        );
      }
      await cred.user?.updateDisplayName(cleanNama);
      await secondaryAuth.signOut();

      await firestore.collection('users').doc(newUid).set({
        'nip': cleanNip,
        'nama': cleanNama,
        'noHp': cleanNoHp,
        'unitId': cleanUnitId,
        'role': role.value,
        'aktif': true,
        'theme': 'sejuk',
        'mode': 'terang',
        'fcmTokens': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (role.isAdmin) {
        await firestore.collection('settings').doc('app').set(
          {
            'adminUids': FieldValue.arrayUnion([newUid]),
          },
          SetOptions(merge: true),
        );
      }

      final callerUid = auth?.currentUser?.uid;
      if (callerUid != null && callerUid.isNotEmpty) {
        await firestore.collection('auditLogs').add({
          'userId': callerUid,
          'aksi': 'create_user',
          'objek': 'users',
          'objekId': newUid,
          'sebelum': null,
          'sesudah': {
            'nip': cleanNip,
            'nama': cleanNama,
            'unitId': cleanUnitId,
            'role': role.value,
            'aktif': true,
          },
          'waktu': FieldValue.serverTimestamp(),
        });
      }

      return newUid;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw FirebaseFunctionsException(
          code: 'already-exists',
          message: 'Pengguna dengan NIP $cleanNip sudah terdaftar.',
        );
      }
      throw FirebaseFunctionsException(
        code: e.code,
        message: e.message ?? 'Gagal membuat akun pengguna.',
      );
    }
  }

  Future<void> updateUser({
    required String uid,
    String? nama,
    String? unitId,
    UserRole? role,
    String? noHp,
    bool? aktif,
  }) async {
    final userRef = firestore.collection('users').doc(uid);
    final snap = await userRef.get();
    if (!snap.exists) {
      throw FirebaseFunctionsException(
        code: 'not-found',
        message: 'Pengguna tidak ditemukan.',
      );
    }

    final before = snap.data() ?? const <String, dynamic>{};
    final updates = <String, dynamic>{};
    if (nama != null) updates['nama'] = nama.trim();
    if (noHp != null) updates['noHp'] = noHp.trim();
    if (unitId != null) updates['unitId'] = unitId.trim();
    if (role != null) updates['role'] = role.value;
    if (aktif != null) updates['aktif'] = aktif;

    if (updates.isEmpty) return;
    await userRef.update(updates);

    // Sinkronkan daftar adminUids pada settings/app agar notifikasi pemohon tetap akurat
    final finalRole = role?.value ?? (before['role'] as String?) ?? '';
    final finalAktif = aktif ?? (before['aktif'] as bool?) ?? true;
    final shouldBeAdmin =
        finalAktif && (finalRole == 'admin' || finalRole == 'superadmin');
    try {
      await firestore.collection('settings').doc('app').set(
        {
          'adminUids': shouldBeAdmin
              ? FieldValue.arrayUnion([uid])
              : FieldValue.arrayRemove([uid]),
        },
        SetOptions(merge: true),
      );
    } catch (_) {}

    final callerUid = auth?.currentUser?.uid;
    if (callerUid != null && callerUid.isNotEmpty) {
      await firestore.collection('auditLogs').add({
        'userId': callerUid,
        'aksi': 'update_user',
        'objek': 'users',
        'objekId': uid,
        'sebelum': {
          'nama': before['nama'],
          'unitId': before['unitId'],
          'role': before['role'],
          'aktif': before['aktif'],
        },
        'sesudah': updates,
        'waktu': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> resetUserPassword({
    required String uid,
    required String passwordBaru,
  }) async {
    throw FirebaseFunctionsException(
      code: 'failed-precondition',
      message:
          'Reset sandi akun lain langsung dari aplikasi membutuhkan Cloud Functions (paket Blaze). Pada mode gratis Spark, reset sandi dapat dilakukan lewat Firebase Console → Authentication.',
    );
  }

  // --- Unit Kerja ---

  Stream<List<Unit>> watchUnits() {
    return firestore
        .collection('units')
        .orderBy('nama')
        .snapshots()
        .map((s) => s.docs.map(Unit.fromDoc).toList());
  }

  Future<void> saveUnit({String? id, required String nama}) async {
    final col = firestore.collection('units');
    if (id == null || id.isEmpty) {
      await col.add({'nama': nama.trim()});
    } else {
      await col.doc(id).set({'nama': nama.trim()}, SetOptions(merge: true));
    }
  }

  Future<void> deleteUnit(String id) =>
      firestore.collection('units').doc(id).delete();

  // --- Fasilitas ---

  Stream<List<Facility>> watchFacilities() {
    return firestore
        .collection('facilities')
        .orderBy('nama')
        .snapshots()
        .map((s) => s.docs.map(Facility.fromDoc).toList());
  }

  Future<void> saveFacility({
    String? id,
    required String nama,
    required String ikon,
  }) async {
    final col = firestore.collection('facilities');
    final data = {'nama': nama.trim(), 'ikon': ikon.trim()};
    if (id == null || id.isEmpty) {
      await col.add(data);
    } else {
      await col.doc(id).set(data, SetOptions(merge: true));
    }
  }

  Future<void> deleteFacility(String id) =>
      firestore.collection('facilities').doc(id).delete();

  // --- Hari Libur ---

  Stream<List<Holiday>> watchHolidays() {
    return firestore
        .collection('holidays')
        .orderBy(FieldPath.documentId)
        .snapshots()
        .map((s) => s.docs.map(Holiday.fromDoc).toList());
  }

  Future<void> saveHoliday({required String dateKey, required String nama}) {
    return firestore
        .collection('holidays')
        .doc(dateKey)
        .set({'nama': nama.trim()});
  }

  Future<void> deleteHoliday(String dateKey) =>
      firestore.collection('holidays').doc(dateKey).delete();

  // --- Pengaturan Aplikasi ---

  Stream<AppSettings> watchSettings() {
    return firestore
        .collection('settings')
        .doc('app')
        .snapshots()
        .map(AppSettings.fromDoc);
  }

  Future<void> saveSettings(AppSettings settings) {
    return firestore
        .collection('settings')
        .doc('app')
        .set(settings.toMap(), SetOptions(merge: true));
  }
}

final adminRepoProvider = Provider<AdminRepository>((ref) {
  return AdminRepository(
    firestore: ref.watch(firestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
    functions: ref.watch(firebaseFunctionsProvider),
  );
});

final unitsProvider = StreamProvider<List<Unit>>((ref) {
  return ref.watch(adminRepoProvider).watchUnits();
});

final facilitiesProvider = StreamProvider<List<Facility>>((ref) {
  return ref.watch(adminRepoProvider).watchFacilities();
});

final holidaysProvider = StreamProvider<List<Holiday>>((ref) {
  return ref.watch(adminRepoProvider).watchHolidays();
});

final appSettingsProvider = StreamProvider<AppSettings>((ref) {
  return ref.watch(adminRepoProvider).watchSettings();
});

final allUsersProvider = StreamProvider<List<AppUser>>((ref) {
  return ref.watch(adminRepoProvider).watchUsers();
});
