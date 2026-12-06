import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/conflict.dart';
import '../../core/utils/validators.dart';
import '../models/app_settings.dart';
import '../models/booking.dart';
import '../providers/firebase_providers.dart';
import 'auth_repo.dart';

/// Repository permohonan & notifikasi (kompatibel Firebase Spark gratis tanpa Cloud Functions/Storage).
/// Seluruh aturan bisnis R1–R8 (validasi R4, cek bentrok R1/R2, flag bentrok R3,
/// cermin aman `schedule` R8, pembatalan R6, selesai dini R5, audit log, dan notifikasi)
/// dieksekusi langsung menggunakan transaksi/batch Firestore yang dilindungi `firestore.rules`.
class BookingRepository {
  BookingRepository({
    required this.firestore,
    this.auth,
    this.functions,
    this.storage,
  });

  final FirebaseFirestore firestore;
  final FirebaseAuth? auth;
  final FirebaseFunctions? functions;
  final FirebaseStorage? storage;

  static const int _maxSparkAttachmentBytes = 400 * 1024; // 400 KB (batas aman dokumen Firestore 1 MB)

  Stream<List<Booking>> watchMyBookings(String uid) {
    return firestore
        .collection('bookings')
        .where('userId', isEqualTo: uid)
        .orderBy('mulai', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(Booking.fromDoc).toList());
  }

  /// Antrean persetujuan admin: berstatus `menunggu`, terlama di atas (`createdAt ASC`).
  Stream<List<Booking>> watchPendingBookings() {
    return firestore
        .collection('bookings')
        .where('status', isEqualTo: 'menunggu')
        .orderBy('createdAt')
        .snapshots()
        .map((snap) => snap.docs.map(Booking.fromDoc).toList());
  }

  /// Semua permohonan untuk Rekap (admin/superadmin), terurut mulai terbaru.
  Stream<List<Booking>> watchAllBookings({
    DateTime? start,
    DateTime? end,
  }) {
    Query<Map<String, dynamic>> query = firestore.collection('bookings');
    if (start != null) {
      query = query.where(
        'mulai',
        isGreaterThanOrEqualTo: Timestamp.fromDate(start.toUtc()),
      );
    }
    if (end != null) {
      query = query.where(
        'mulai',
        isLessThanOrEqualTo: Timestamp.fromDate(end.toUtc()),
      );
    }
    query = query.orderBy('mulai', descending: true);
    return query
        .snapshots()
        .map((snap) => snap.docs.map(Booking.fromDoc).toList());
  }

  Future<Booking?> getBooking(String bookingId) async {
    final snap = await firestore.collection('bookings').doc(bookingId).get();
    if (!snap.exists) return null;
    return Booking.fromDoc(snap);
  }

  Future<({String uid, String nama, String unitId, String noHp, String role})>
      _requireCaller(List<String> allowedRoles) async {
    final uid = auth?.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw FirebaseFunctionsException(
        code: 'unauthenticated',
        message: 'Silakan masuk terlebih dahulu.',
      );
    }
    final userSnap = await firestore.collection('users').doc(uid).get();
    if (!userSnap.exists) {
      throw FirebaseFunctionsException(
        code: 'permission-denied',
        message: 'Profil akun tidak ditemukan.',
      );
    }
    final data = userSnap.data() ?? const <String, dynamic>{};
    if (data['aktif'] != true) {
      throw FirebaseFunctionsException(
        code: 'permission-denied',
        message: 'Akun Anda sedang dinonaktifkan.',
      );
    }
    final role = (data['role'] as String?) ?? '';
    if (!allowedRoles.contains(role)) {
      throw FirebaseFunctionsException(
        code: 'permission-denied',
        message: 'Anda tidak memiliki hak akses untuk tindakan ini.',
      );
    }
    return (
      uid: uid,
      nama: (data['nama'] as String?) ?? '',
      unitId: (data['unitId'] as String?) ?? '',
      noHp: (data['noHp'] as String?) ?? '',
      role: role,
    );
  }

  /// Membangun dokumen cermin aman R8 untuk koleksi `schedule/{id}` (tanpa noHp/lampiran/kebutuhan/deskripsi).
  Map<String, dynamic> _buildSafeScheduleDoc({
    required String bookingId,
    required String roomId,
    required String roomNama,
    required String judul,
    required String unitNama,
    required Timestamp mulai,
    required Timestamp selesai,
    required String status,
  }) {
    return {
      'bookingId': bookingId,
      'roomId': roomId,
      'roomNama': roomNama,
      'judul': judul,
      'unitNama': unitNama,
      'mulai': mulai,
      'selesai': selesai,
      'status': status,
    };
  }

  Future<void> _createNotification({
    required String userId,
    required String judul,
    required String isi,
    String? bookingId,
  }) async {
    if (userId.isEmpty) return;
    try {
      await firestore.collection('notifications').add({
        'userId': userId,
        'judul': judul,
        'isi': isi,
        'bookingId': bookingId,
        'dibaca': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Notifikasi bersifat pendukung, jangan menggagalkan transaksi utama.
    }
  }

  Future<void> _notifyAdminsBestEffort({
    required String judul,
    required String isi,
    String? bookingId,
    List<String> settingsAdminUids = const [],
    bool callerIsAdmin = false,
  }) async {
    try {
      final targetUids = <String>{...settingsAdminUids};
      if (callerIsAdmin) {
        final adminsSnap = await firestore
            .collection('users')
            .where('role', whereIn: ['admin', 'superadmin'])
            .where('aktif', isEqualTo: true)
            .get();
        for (final doc in adminsSnap.docs) {
          targetUids.add(doc.id);
        }
      }
      await Future.wait(
        targetUids.map(
          (uid) => _createNotification(
            userId: uid,
            judul: judul,
            isi: isi,
            bookingId: bookingId,
          ),
        ),
      );
    } catch (_) {
      // Abaikan bila daftar admin tidak tersedia pada klien non-admin.
    }
  }

  /// F1: Ajukan permohonan baru (tunggal/berulang) atau ajukan ulang revisi.
  Future<String> submitBooking({
    required String roomId,
    required String judul,
    required String deskripsi,
    required int jumlahPeserta,
    required List<String> kebutuhan,
    required DateTime mulai,
    required DateTime selesai,
    String? lampiranUrl,
    List<({DateTime mulai, DateTime selesai})>? ulangRentang,
    String? resubmitBookingId,
  }) async {
    final caller = await _requireCaller(['pemohon', 'admin', 'superadmin']);
    final cleanRoomId = roomId.trim();
    final cleanJudul = judul.trim();
    final cleanDeskripsi = deskripsi.trim();
    final cleanKebutuhan =
        kebutuhan.map((k) => k.trim()).where((k) => k.isNotEmpty).toList();
    final cleanLampiran =
        (lampiranUrl != null && lampiranUrl.trim().isNotEmpty)
            ? lampiranUrl.trim()
            : null;
    final cleanResubmitId =
        (resubmitBookingId != null && resubmitBookingId.trim().isNotEmpty)
            ? resubmitBookingId.trim()
            : null;

    if (cleanRoomId.isEmpty) {
      throw FirebaseFunctionsException(
        code: 'invalid-argument',
        message: 'Ruangan wajib dipilih.',
      );
    }
    if (cleanJudul.isEmpty) {
      throw FirebaseFunctionsException(
        code: 'invalid-argument',
        message: 'Judul kegiatan wajib diisi.',
      );
    }

    final ranges = (ulangRentang != null && ulangRentang.isNotEmpty)
        ? ulangRentang
        : [(mulai: mulai, selesai: selesai)];

    if (ranges.length > 24) {
      throw FirebaseFunctionsException(
        code: 'invalid-argument',
        message: 'Maksimal 24 jadwal berulang dalam satu pengajuan.',
      );
    }

    final now = DateTime.now().toUtc();
    final roomFuture = firestore.collection('rooms').doc(cleanRoomId).get();
    final settingsFuture = firestore.collection('settings').doc('app').get();
    final holidaysFuture = firestore.collection('holidays').get();
    final unitFuture = caller.unitId.isNotEmpty
        ? firestore.collection('units').doc(caller.unitId).get()
        : Future<DocumentSnapshot<Map<String, dynamic>>?>.value(null);
    final activeBookingsFuture = firestore
        .collection('bookings')
        .where('userId', isEqualTo: caller.uid)
        .where('status', whereIn: ['menunggu', 'disetujui', 'revisi'])
        .get();

    final roomSnap = await roomFuture;
    final settingsSnap = await settingsFuture;
    final holidaysSnap = await holidaysFuture;
    final unitSnap = await unitFuture;
    final activeBookingsSnap = await activeBookingsFuture;

    if (!roomSnap.exists) {
      throw FirebaseFunctionsException(
        code: 'not-found',
        message: 'Ruangan tidak ditemukan.',
      );
    }
    final room = roomSnap.data() ?? const <String, dynamic>{};
    if (room['aktif'] == false) {
      throw FirebaseFunctionsException(
        code: 'failed-precondition',
        message: 'Ruangan sedang nonaktif dan tidak dapat dipinjam.',
      );
    }

    final roomNama = (room['nama'] as String?) ?? '';
    final settings = settingsSnap.data() ?? const <String, dynamic>{};
    final minLeadHours = (settings['minLeadHours'] as num?)?.toInt() ?? 0;
    final maxDurasiJam = (settings['maxDurasiJam'] as num?)?.toInt() ?? 0;
    final maxAktifPerPemohon =
        (settings['maxAktifPerPemohon'] as num?)?.toInt() ?? 0;
    final settingsAdminUids = ((settings['adminUids'] as List?) ?? const [])
        .map((e) => '$e')
        .where((e) => e.isNotEmpty)
        .toList();

    final holidayNames = <String, String>{
      for (final h in holidaysSnap.docs)
        h.id: (h.data()['nama'] as String?) ?? '',
    };

    final unitNama = (unitSnap != null && unitSnap.exists)
        ? ((unitSnap.data()?['nama'] as String?) ?? caller.unitId)
        : caller.unitId;

    final activeCount = cleanResubmitId != null
        ? (activeBookingsSnap.size > 0 ? activeBookingsSnap.size - 1 : 0)
        : activeBookingsSnap.size;

    final isAdmin = caller.role == 'admin' || caller.role == 'superadmin';

    // 1. Validasi R4 untuk setiap rentang
    for (var i = 0; i < ranges.length; i++) {
      final r = ranges[i];
      final check = AppValidators.validateBookingR4(
        mulai: r.mulai,
        selesai: r.selesai,
        jamBuka: (room['jamBuka'] as String?) ?? '07:30',
        jamTutup: (room['jamTutup'] as String?) ?? '16:00',
        minLeadHours: minLeadHours,
        maxDurasiJam: maxDurasiJam,
        maxAktifPerPemohon: maxAktifPerPemohon,
        activeBookingsCount: activeCount + i,
        holidayNames: holidayNames,
        jumlahPeserta: jumlahPeserta,
        roomCapacity: (room['kapasitas'] as num?)?.toInt() ?? 0,
        now: now,
        bypassLeadTime: isAdmin,
      );
      if (!check.isValid) {
        throw FirebaseFunctionsException(
          code: 'failed-precondition',
          message: check.message ?? 'Pengajuan tidak memenuhi ketentuan.',
        );
      }
    }

    // 2. Cek bentrok R1/R2 terhadap schedule disetujui/diblokir
    for (final r in ranges) {
      final schedSnap = await firestore
          .collection('schedule')
          .where('roomId', isEqualTo: cleanRoomId)
          .where('status', whereIn: ['disetujui', 'diblokir'])
          .where('mulai', isLessThan: Timestamp.fromDate(r.selesai.toUtc()))
          .get();

      for (final doc in schedSnap.docs) {
        if (cleanResubmitId != null && doc.id == cleanResubmitId) continue;
        final s = doc.data();
        final sMulai = (s['mulai'] as Timestamp).toDate();
        final sSelesai = (s['selesai'] as Timestamp).toDate();
        if (ConflictUtils.hasOverlap(
          mulaiA: r.mulai,
          selesaiA: r.selesai,
          mulaiB: sMulai,
          selesaiB: sSelesai,
        )) {
          final title = (s['judul'] as String?) ?? 'kegiatan lain';
          throw FirebaseFunctionsException(
            code: 'already-exists',
            message: 'Waktu sudah terpakai oleh $title.',
          );
        }
      }
    }

    final nowTs = Timestamp.fromDate(now);

    // 3a. Pengajuan ulang revisi
    if (cleanResubmitId != null && ranges.length == 1) {
      final r = ranges.first;
      final resubmitRef = firestore.collection('bookings').doc(cleanResubmitId);
      final mulaiTs = Timestamp.fromDate(r.mulai.toUtc());
      final selesaiTs = Timestamp.fromDate(r.selesai.toUtc());

      await firestore.runTransaction((tx) async {
        final existing = await tx.get(resubmitRef);
        if (!existing.exists) {
          throw FirebaseFunctionsException(
            code: 'not-found',
            message: 'Permohonan yang akan direvisi tidak ditemukan.',
          );
        }
        final existingData = existing.data()!;
        if (existingData['userId'] != caller.uid && caller.role == 'pemohon') {
          throw FirebaseFunctionsException(
            code: 'permission-denied',
            message: 'Anda tidak berhak mengubah permohonan ini.',
          );
        }
        if (existingData['status'] != 'revisi') {
          throw FirebaseFunctionsException(
            code: 'failed-precondition',
            message:
                'Hanya permohonan berstatus revisi yang dapat diajukan ulang.',
          );
        }

        tx.update(resubmitRef, {
          'roomId': cleanRoomId,
          'roomNama': roomNama,
          'judul': cleanJudul,
          'deskripsi': cleanDeskripsi,
          'jumlahPeserta': jumlahPeserta,
          'kebutuhan': cleanKebutuhan,
          'lampiranUrl': cleanLampiran,
          'mulai': mulaiTs,
          'selesai': selesaiTs,
          'status': 'menunggu',
          'catatanAdmin': null,
          'flagBentrok': false,
          'updatedAt': nowTs,
        });

        tx.set(
          firestore.collection('schedule').doc(resubmitRef.id),
          _buildSafeScheduleDoc(
            bookingId: resubmitRef.id,
            roomId: cleanRoomId,
            roomNama: roomNama,
            judul: cleanJudul,
            unitNama: unitNama,
            mulai: mulaiTs,
            selesai: selesaiTs,
            status: 'menunggu',
          ),
        );
      });

      await _notifyAdminsBestEffort(
        judul: 'Permohonan Diajukan Ulang',
        isi: '${caller.nama} mengajukan ulang "$cleanJudul" di $roomNama.',
        bookingId: cleanResubmitId,
        settingsAdminUids: settingsAdminUids,
        callerIsAdmin: isAdmin,
      );
      return cleanResubmitId;
    }

    // 3b. Pengajuan baru (tunggal atau berulang)
    final grupUlang =
        ranges.length > 1 ? firestore.collection('bookings').doc().id : null;
    final bookingIds = <String>[];
    final batch = firestore.batch();

    for (final r in ranges) {
      final ref = firestore.collection('bookings').doc();
      final mulaiTs = Timestamp.fromDate(r.mulai.toUtc());
      final selesaiTs = Timestamp.fromDate(r.selesai.toUtc());

      batch.set(ref, {
        'roomId': cleanRoomId,
        'roomNama': roomNama,
        'userId': caller.uid,
        'userNama': caller.nama,
        'unitId': caller.unitId,
        'unitNama': unitNama,
        'noHp': caller.noHp,
        'judul': cleanJudul,
        'deskripsi': cleanDeskripsi,
        'jumlahPeserta': jumlahPeserta,
        'kebutuhan': cleanKebutuhan,
        'lampiranUrl': cleanLampiran,
        'mulai': mulaiTs,
        'selesai': selesaiTs,
        'status': 'menunggu',
        'catatanAdmin': null,
        'diputuskanOleh': null,
        'diputuskanPada': null,
        'flagBentrok': false,
        'grupUlang': grupUlang,
        'createdAt': nowTs,
        'updatedAt': nowTs,
      });

      batch.set(
        firestore.collection('schedule').doc(ref.id),
        _buildSafeScheduleDoc(
          bookingId: ref.id,
          roomId: cleanRoomId,
          roomNama: roomNama,
          judul: cleanJudul,
          unitNama: unitNama,
          mulai: mulaiTs,
          selesai: selesaiTs,
          status: 'menunggu',
        ),
      );
      bookingIds.add(ref.id);
    }

    await batch.commit();

    await _notifyAdminsBestEffort(
      judul: 'Permohonan Peminjaman Baru',
      isi: '${caller.nama} mengajukan "$cleanJudul" di $roomNama.',
      bookingId: bookingIds.first,
      settingsAdminUids: settingsAdminUids,
      callerIsAdmin: isAdmin,
    );

    return bookingIds.first;
  }

  /// F2: Setujui / Tolak / Minta Revisi dengan pengecekan bentrok & transaksi Firestore.
  Future<({String status, int conflictedPendingCount})> decideBooking({
    required String bookingId,
    required String keputusan,
    String catatan = '',
  }) async {
    final caller = await _requireCaller(['admin', 'superadmin']);
    final cleanId = bookingId.trim();
    final cleanCatatan = catatan.trim();

    if (cleanId.isEmpty) {
      throw FirebaseFunctionsException(
        code: 'invalid-argument',
        message: 'ID permohonan wajib diisi.',
      );
    }
    if (!const {'setujui', 'tolak', 'revisi'}.contains(keputusan)) {
      throw FirebaseFunctionsException(
        code: 'invalid-argument',
        message: 'Keputusan tidak valid.',
      );
    }
    if ((keputusan == 'tolak' || keputusan == 'revisi') &&
        cleanCatatan.isEmpty) {
      throw FirebaseFunctionsException(
        code: 'invalid-argument',
        message:
            'Catatan alasan wajib diisi untuk keputusan tolak atau revisi.',
      );
    }

    final nextStatus = switch (keputusan) {
      'setujui' => 'disetujui',
      'tolak' => 'ditolak',
      _ => 'revisi',
    };

    final bookingRef = firestore.collection('bookings').doc(cleanId);
    final preSnap = await bookingRef.get();
    if (!preSnap.exists) {
      throw FirebaseFunctionsException(
        code: 'not-found',
        message: 'Permohonan tidak ditemukan.',
      );
    }
    final preBooking = preSnap.data()!;
    final roomId = (preBooking['roomId'] as String?) ?? '';
    final bMulai = (preBooking['mulai'] as Timestamp).toDate();
    final bSelesai = (preBooking['selesai'] as Timestamp).toDate();

    // Cek bentrok terhadap slot terkunci sebelum transaksi bila disetujui
    if (keputusan == 'setujui') {
      final lockSnap = await firestore
          .collection('schedule')
          .where('roomId', isEqualTo: roomId)
          .where('status', whereIn: ['disetujui', 'diblokir'])
          .where('mulai', isLessThan: preBooking['selesai'])
          .get();

      for (final doc in lockSnap.docs) {
        if (doc.id == cleanId) continue;
        final s = doc.data();
        final sMulai = (s['mulai'] as Timestamp).toDate();
        final sSelesai = (s['selesai'] as Timestamp).toDate();
        if (ConflictUtils.hasOverlap(
          mulaiA: bMulai,
          selesaiA: bSelesai,
          mulaiB: sMulai,
          selesaiB: sSelesai,
        )) {
          throw FirebaseFunctionsException(
            code: 'already-exists',
            message:
                'Gagal menyetujui: waktu sudah terpakai oleh ${(s['judul'] as String?) ?? 'jadwal lain'}.',
          );
        }
      }
    }

    final now = DateTime.now().toUtc();
    final nowTs = Timestamp.fromDate(now);
    late Map<String, dynamic> processedBooking;

    await firestore.runTransaction((tx) async {
      final snap = await tx.get(bookingRef);
      if (!snap.exists) {
        throw FirebaseFunctionsException(
          code: 'not-found',
          message: 'Permohonan tidak ditemukan.',
        );
      }
      final booking = snap.data()!;
      final currentStatus = (booking['status'] as String?) ?? '';
      if (currentStatus != 'menunggu') {
        throw FirebaseFunctionsException(
          code: 'failed-precondition',
          message:
              'Permohonan berstatus "$currentStatus" tidak dapat diproses lagi.',
        );
      }
      processedBooking = booking;

      tx.update(bookingRef, {
        'status': nextStatus,
        'catatanAdmin': cleanCatatan.isNotEmpty ? cleanCatatan : null,
        'diputuskanOleh': caller.uid,
        'diputuskanPada': nowTs,
        'flagBentrok': false,
        'updatedAt': nowTs,
      });

      final schedRef = firestore.collection('schedule').doc(cleanId);
      if (keputusan == 'setujui') {
        tx.set(
          schedRef,
          _buildSafeScheduleDoc(
            bookingId: cleanId,
            roomId: (booking['roomId'] as String?) ?? '',
            roomNama: (booking['roomNama'] as String?) ?? '',
            judul: (booking['judul'] as String?) ?? '',
            unitNama: (booking['unitNama'] as String?) ?? '',
            mulai: booking['mulai'] as Timestamp,
            selesai: booking['selesai'] as Timestamp,
            status: 'disetujui',
          ),
        );
      } else {
        tx.delete(schedRef);
      }

      tx.set(firestore.collection('auditLogs').doc(), {
        'userId': caller.uid,
        'aksi': 'decide_$keputusan',
        'objek': 'bookings',
        'objekId': cleanId,
        'sebelum': {'status': currentStatus},
        'sesudah': {
          'status': nextStatus,
          'catatanAdmin': cleanCatatan.isNotEmpty ? cleanCatatan : null,
        },
        'waktu': nowTs,
      });
    });

    final bookingUserId = (processedBooking['userId'] as String?) ?? '';
    final bookingJudul = (processedBooking['judul'] as String?) ?? 'Kegiatan';
    final bookingRoomNama =
        (processedBooking['roomNama'] as String?) ?? 'Ruangan';

    // Kirim notifikasi ke pemohon
    if (nextStatus == 'disetujui') {
      await _createNotification(
        userId: bookingUserId,
        judul: 'Permohonan Disetujui',
        isi: 'Permohonan "$bookingJudul" di $bookingRoomNama telah disetujui.',
        bookingId: cleanId,
      );
    } else if (nextStatus == 'ditolak') {
      await _createNotification(
        userId: bookingUserId,
        judul: 'Permohonan Ditolak',
        isi:
            'Permohonan "$bookingJudul" ditolak.${cleanCatatan.isNotEmpty ? ' Alasan: $cleanCatatan' : ''}',
        bookingId: cleanId,
      );
    } else if (nextStatus == 'revisi') {
      await _createNotification(
        userId: bookingUserId,
        judul: 'Permohonan Perlu Revisi',
        isi:
            'Mohon perbaiki permohonan "$bookingJudul".${cleanCatatan.isNotEmpty ? ' Catatan: $cleanCatatan' : ''}',
        bookingId: cleanId,
      );
    }

    // R3: tandai flagBentrok=true pada booking menunggu lain yang beririsan
    var conflictedPendingCount = 0;
    if (keputusan == 'setujui') {
      final pendingSnap = await firestore
          .collection('bookings')
          .where('roomId', isEqualTo: roomId)
          .where('status', isEqualTo: 'menunggu')
          .where('mulai', isLessThan: Timestamp.fromDate(bSelesai.toUtc()))
          .get();

      final batch = firestore.batch();
      final conflictedTitles = <String>[];

      for (final doc in pendingSnap.docs) {
        if (doc.id == cleanId) continue;
        final p = doc.data();
        final pMulai = (p['mulai'] as Timestamp).toDate();
        final pSelesai = (p['selesai'] as Timestamp).toDate();
        if (ConflictUtils.hasOverlap(
          mulaiA: bMulai,
          selesaiA: bSelesai,
          mulaiB: pMulai,
          selesaiB: pSelesai,
        )) {
          batch.update(doc.reference, {
            'flagBentrok': true,
            'updatedAt': nowTs,
          });
          conflictedPendingCount++;
          conflictedTitles.add((p['judul'] as String?) ?? 'Permohonan lain');
        }
      }

      if (conflictedPendingCount > 0) {
        await batch.commit();
        await _notifyAdminsBestEffort(
          judul: '$conflictedPendingCount Permohonan Menunggu Bentrok',
          isi:
              'Persetujuan "$bookingJudul" di $bookingRoomNama menyebabkan bentrok pada: ${conflictedTitles.join(', ')}.',
          bookingId: cleanId,
          callerIsAdmin: true,
        );
      }
    }

    return (
      status: nextStatus,
      conflictedPendingCount: conflictedPendingCount,
    );
  }

  /// F3: Batalkan permohonan (R6: pemohon hanya sebelum waktu mulai; admin bebas).
  Future<void> cancelBooking(String bookingId) async {
    final caller = await _requireCaller(['pemohon', 'admin', 'superadmin']);
    final ref = firestore.collection('bookings').doc(bookingId);
    final snap = await ref.get();
    if (!snap.exists) {
      throw FirebaseFunctionsException(
        code: 'not-found',
        message: 'Permohonan tidak ditemukan.',
      );
    }

    final booking = snap.data()!;
    final isAdmin = caller.role == 'admin' || caller.role == 'superadmin';
    final isOwner = booking['userId'] == caller.uid;

    if (!isOwner && !isAdmin) {
      throw FirebaseFunctionsException(
        code: 'permission-denied',
        message: 'Anda tidak berhak membatalkan permohonan ini.',
      );
    }

    final status = (booking['status'] as String?) ?? '';
    if (!const {'menunggu', 'revisi', 'disetujui'}.contains(status)) {
      throw FirebaseFunctionsException(
        code: 'failed-precondition',
        message: 'Permohonan berstatus "$status" tidak dapat dibatalkan.',
      );
    }

    final now = DateTime.now().toUtc();
    final mulai = (booking['mulai'] as Timestamp).toDate().toUtc();
    if (!isAdmin && status == 'disetujui' && !mulai.isAfter(now)) {
      throw FirebaseFunctionsException(
        code: 'failed-precondition',
        message:
            'Pemohon hanya dapat membatalkan permohonan sebelum waktu mulai (Aturan R6).',
      );
    }

    final nowTs = Timestamp.fromDate(now);
    final batch = firestore.batch();
    batch.update(ref, {'status': 'dibatalkan', 'updatedAt': nowTs});
    batch.delete(firestore.collection('schedule').doc(bookingId));
    batch.set(firestore.collection('auditLogs').doc(), {
      'userId': caller.uid,
      'aksi': 'cancel_booking',
      'objek': 'bookings',
      'objekId': bookingId,
      'sebelum': {'status': status},
      'sesudah': {'status': 'dibatalkan'},
      'waktu': nowTs,
    });
    await batch.commit();

    final bookingUserId = (booking['userId'] as String?) ?? '';
    if (bookingUserId.isNotEmpty) {
      await _createNotification(
        userId: bookingUserId,
        judul: 'Permohonan Dibatalkan',
        isi:
            'Permohonan "${(booking['judul'] as String?) ?? 'Kegiatan'}" di ${(booking['roomNama'] as String?) ?? 'Ruangan'} telah dibatalkan.',
        bookingId: bookingId,
      );
    }
  }

  /// F4: Selesaikan kegiatan lebih awal (R5) — langsung membuka sisa waktu.
  Future<void> finishBookingNow(String bookingId) async {
    final caller = await _requireCaller(['pemohon', 'admin', 'superadmin']);
    final ref = firestore.collection('bookings').doc(bookingId);
    final snap = await ref.get();
    if (!snap.exists) {
      throw FirebaseFunctionsException(
        code: 'not-found',
        message: 'Permohonan tidak ditemukan.',
      );
    }

    final booking = snap.data()!;
    final isAdmin = caller.role == 'admin' || caller.role == 'superadmin';
    if (booking['userId'] != caller.uid && !isAdmin) {
      throw FirebaseFunctionsException(
        code: 'permission-denied',
        message: 'Anda tidak berhak menyelesaikan permohonan ini.',
      );
    }

    if (booking['status'] != 'disetujui') {
      throw FirebaseFunctionsException(
        code: 'failed-precondition',
        message:
            'Hanya permohonan yang disetujui yang dapat diselesaikan lebih awal.',
      );
    }

    final now = DateTime.now().toUtc();
    final mulai = (booking['mulai'] as Timestamp).toDate().toUtc();
    final selesai = (booking['selesai'] as Timestamp).toDate().toUtc();
    if (now.isBefore(mulai) || !now.isBefore(selesai)) {
      throw FirebaseFunctionsException(
        code: 'failed-precondition',
        message: 'Tindakan ini hanya tersedia saat kegiatan sedang berlangsung.',
      );
    }

    final nowTs = Timestamp.fromDate(now);
    final batch = firestore.batch();
    batch.update(ref, {
      'selesai': nowTs,
      'status': 'selesai',
      'updatedAt': nowTs,
    });
    batch.set(
      firestore.collection('schedule').doc(bookingId),
      _buildSafeScheduleDoc(
        bookingId: bookingId,
        roomId: (booking['roomId'] as String?) ?? '',
        roomNama: (booking['roomNama'] as String?) ?? '',
        judul: (booking['judul'] as String?) ?? '',
        unitNama: (booking['unitNama'] as String?) ?? '',
        mulai: booking['mulai'] as Timestamp,
        selesai: nowTs,
        status: 'disetujui',
      ),
    );
    batch.set(firestore.collection('auditLogs').doc(), {
      'userId': caller.uid,
      'aksi': 'finish_booking_now',
      'objek': 'bookings',
      'objekId': bookingId,
      'sebelum': {'status': 'disetujui', 'selesai': booking['selesai']},
      'sesudah': {'status': 'selesai', 'selesai': nowTs},
      'waktu': nowTs,
    });
    await batch.commit();
  }

  /// F5: Blokir slot ruangan oleh admin/superadmin.
  Future<String> blockSlot({
    required String roomId,
    required DateTime mulai,
    required DateTime selesai,
    required String alasan,
  }) async {
    final caller = await _requireCaller(['admin', 'superadmin']);
    final cleanRoomId = roomId.trim();
    final cleanAlasan = alasan.trim();

    if (cleanRoomId.isEmpty || cleanAlasan.isEmpty) {
      throw FirebaseFunctionsException(
        code: 'invalid-argument',
        message: 'Ruangan dan alasan blokir wajib diisi.',
      );
    }
    if (!mulai.isBefore(selesai)) {
      throw FirebaseFunctionsException(
        code: 'invalid-argument',
        message: 'Rentang waktu blokir tidak valid.',
      );
    }

    final roomSnap = await firestore.collection('rooms').doc(cleanRoomId).get();
    if (!roomSnap.exists) {
      throw FirebaseFunctionsException(
        code: 'not-found',
        message: 'Ruangan tidak ditemukan.',
      );
    }
    final roomNama = (roomSnap.data()?['nama'] as String?) ?? '';

    final endTs = Timestamp.fromDate(selesai.toUtc());
    final schedSnap = await firestore
        .collection('schedule')
        .where('roomId', isEqualTo: cleanRoomId)
        .where('status', whereIn: ['disetujui', 'diblokir'])
        .where('mulai', isLessThan: endTs)
        .get();

    for (final doc in schedSnap.docs) {
      final s = doc.data();
      final sMulai = (s['mulai'] as Timestamp).toDate();
      final sSelesai = (s['selesai'] as Timestamp).toDate();
      if (ConflictUtils.hasOverlap(
        mulaiA: mulai,
        selesaiA: selesai,
        mulaiB: sMulai,
        selesaiB: sSelesai,
      )) {
        throw FirebaseFunctionsException(
          code: 'already-exists',
          message:
              'Tidak dapat memblokir: beririsan dengan ${(s['judul'] as String?) ?? 'jadwal disetujui'}.',
        );
      }
    }

    final blockedRef = firestore.collection('blocked').doc();
    final startTs = Timestamp.fromDate(mulai.toUtc());
    final nowTs = Timestamp.fromDate(DateTime.now().toUtc());

    final batch = firestore.batch();
    batch.set(blockedRef, {
      'roomId': cleanRoomId,
      'roomNama': roomNama,
      'mulai': startTs,
      'selesai': endTs,
      'alasan': cleanAlasan,
      'dibuatOleh': caller.uid,
      'createdAt': nowTs,
    });
    batch.set(
      firestore.collection('schedule').doc('blocked_${blockedRef.id}'),
      _buildSafeScheduleDoc(
        bookingId: 'blocked_${blockedRef.id}',
        roomId: cleanRoomId,
        roomNama: roomNama,
        judul: 'Diblokir: $cleanAlasan',
        unitNama: 'Pengelola Ruangan',
        mulai: startTs,
        selesai: endTs,
        status: 'diblokir',
      ),
    );
    batch.set(firestore.collection('auditLogs').doc(), {
      'userId': caller.uid,
      'aksi': 'block_slot',
      'objek': 'blocked',
      'objekId': blockedRef.id,
      'sebelum': null,
      'sesudah': {
        'roomId': cleanRoomId,
        'mulai': startTs,
        'selesai': endTs,
        'alasan': cleanAlasan,
      },
      'waktu': nowTs,
    });
    await batch.commit();

    return blockedRef.id;
  }

  Future<void> unblockSlot(String blockedId) async {
    final caller = await _requireCaller(['admin', 'superadmin']);
    final ref = firestore.collection('blocked').doc(blockedId);
    final snap = await ref.get();
    if (!snap.exists) {
      throw FirebaseFunctionsException(
        code: 'not-found',
        message: 'Data blokir tidak ditemukan.',
      );
    }

    final nowTs = Timestamp.fromDate(DateTime.now().toUtc());
    final batch = firestore.batch();
    batch.delete(ref);
    batch.delete(firestore.collection('schedule').doc('blocked_$blockedId'));
    batch.set(firestore.collection('auditLogs').doc(), {
      'userId': caller.uid,
      'aksi': 'unblock_slot',
      'objek': 'blocked',
      'objekId': blockedId,
      'sebelum': snap.data(),
      'sesudah': null,
      'waktu': nowTs,
    });
    await batch.commit();
  }

  /// Simpan lampiran surat sebagai Data URI (tanpa Firebase Storage berbayar / Spark compatible).
  Future<String> uploadAttachment({
    required String uid,
    required Uint8List bytes,
    required String fileName,
    required String contentType,
  }) async {
    if (bytes.length > _maxSparkAttachmentBytes) {
      throw Exception(
        'Ukuran lampiran maksimal 400 KB pada mode Firebase gratis (Spark). Perkecil ukuran file lalu coba lagi.',
      );
    }
    return 'data:$contentType;base64,${base64Encode(bytes)}';
  }

  // --- Notifikasi ---

  Stream<List<AppNotification>> watchNotifications(String uid) {
    return firestore
        .collection('notifications')
        .where('userId', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs.map(AppNotification.fromDoc).toList());
  }

  Future<void> markNotificationRead(String notificationId) {
    return firestore
        .collection('notifications')
        .doc(notificationId)
        .update({'dibaca': true});
  }

  Future<void> markAllNotificationsRead(String uid) async {
    final unread = await firestore
        .collection('notifications')
        .where('userId', isEqualTo: uid)
        .where('dibaca', isEqualTo: false)
        .get();
    if (unread.docs.isEmpty) return;
    final batch = firestore.batch();
    for (final doc in unread.docs) {
      batch.update(doc.reference, {'dibaca': true});
    }
    await batch.commit();
  }
}

final bookingRepoProvider = Provider<BookingRepository>((ref) {
  return BookingRepository(
    firestore: ref.watch(firestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
    functions: ref.watch(firebaseFunctionsProvider),
    storage: ref.watch(firebaseStorageProvider),
  );
});

final myBookingsProvider = StreamProvider<List<Booking>>((ref) {
  final user = ref.watch(currentUserProvider).asData?.value;
  if (user == null) return Stream.value(const []);
  return ref.watch(bookingRepoProvider).watchMyBookings(user.uid);
});

final pendingBookingsProvider = StreamProvider<List<Booking>>((ref) {
  final user = ref.watch(currentUserProvider).asData?.value;
  if (user == null || !user.role.isAdmin) return Stream.value(const []);
  return ref.watch(bookingRepoProvider).watchPendingBookings();
});

final myNotificationsProvider = StreamProvider<List<AppNotification>>((ref) {
  final user = ref.watch(currentUserProvider).asData?.value;
  if (user == null || user.role.isDisplay) return Stream.value(const []);
  return ref.watch(bookingRepoProvider).watchNotifications(user.uid);
});
