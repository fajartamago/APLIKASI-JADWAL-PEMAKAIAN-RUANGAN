import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_settings.dart';
import '../models/app_user.dart';
import '../models/facility.dart';
import '../models/unit.dart';
import '../providers/firebase_providers.dart';

class AdminRepository {
  AdminRepository({
    required this.firestore,
    required this.functions,
  });

  final FirebaseFirestore firestore;
  final FirebaseFunctions functions;

  // --- Pengguna (tulis melalui Cloud Functions sesuai Bagian E & F6) ---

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
    final callable = functions.httpsCallable('createUserByAdmin');
    final res = await callable.call<Map<String, dynamic>>({
      'nip': nip.trim(),
      'nama': nama.trim(),
      'unitId': unitId,
      'role': role.value,
      'noHp': noHp.trim(),
      'passwordAwal': passwordAwal,
    });
    return (res.data['uid'] as String?) ?? '';
  }

  Future<void> updateUser({
    required String uid,
    String? nama,
    String? unitId,
    UserRole? role,
    String? noHp,
    bool? aktif,
  }) async {
    final callable = functions.httpsCallable('updateUserByAdmin');
    await callable.call<Map<String, dynamic>>({
      'uid': uid,
      if (nama != null) 'nama': nama.trim(),
      'unitId': ?unitId,
      if (role != null) 'role': role.value,
      if (noHp != null) 'noHp': noHp.trim(),
      'aktif': ?aktif,
    });
  }

  Future<void> resetUserPassword({
    required String uid,
    required String passwordBaru,
  }) async {
    final callable = functions.httpsCallable('resetUserPassword');
    await callable.call<Map<String, dynamic>>({
      'uid': uid,
      'passwordBaru': passwordBaru,
    });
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
