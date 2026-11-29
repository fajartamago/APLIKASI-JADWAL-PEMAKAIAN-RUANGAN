import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_settings.dart';
import '../models/booking.dart';
import '../providers/firebase_providers.dart';
import 'auth_repo.dart';

/// Repository permohonan & notifikasi.
/// Memenuhi Aturan R7: klien TIDAK pernah menulis langsung ke koleksi `bookings`;
/// seluruh pembuatan & perubahan status melalui Cloud Functions callable.
class BookingRepository {
  BookingRepository({
    required this.firestore,
    required this.functions,
    required this.storage,
  });

  final FirebaseFirestore firestore;
  final FirebaseFunctions functions;
  final FirebaseStorage storage;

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

  /// F1: Ajukan permohonan baru atau ajukan ulang revisi lewat Cloud Function.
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
    final callable = functions.httpsCallable('submitBooking');
    final result = await callable.call<Map<String, dynamic>>({
      'roomId': roomId,
      'judul': judul.trim(),
      'deskripsi': deskripsi.trim(),
      'jumlahPeserta': jumlahPeserta,
      'kebutuhan': kebutuhan,
      'lampiranUrl': lampiranUrl,
      'mulai': mulai.toUtc().toIso8601String(),
      'selesai': selesai.toUtc().toIso8601String(),
      if (ulangRentang != null && ulangRentang.isNotEmpty)
        'ulangRentang': ulangRentang
            .map(
              (r) => {
                'mulai': r.mulai.toUtc().toIso8601String(),
                'selesai': r.selesai.toUtc().toIso8601String(),
              },
            )
            .toList(),
      'resubmitBookingId': ?resubmitBookingId,
    });
    return (result.data['bookingId'] as String?) ?? '';
  }

  /// F2: Setujui / Tolak / Minta Revisi lewat transaksi atomik server.
  Future<({String status, int conflictedPendingCount})> decideBooking({
    required String bookingId,
    required String keputusan,
    String catatan = '',
  }) async {
    final callable = functions.httpsCallable('decideBooking');
    final res = await callable.call<Map<String, dynamic>>({
      'bookingId': bookingId,
      'keputusan': keputusan,
      'catatan': catatan.trim(),
    });
    return (
      status: (res.data['status'] as String?) ?? '',
      conflictedPendingCount:
          (res.data['conflictedPendingCount'] as num?)?.toInt() ?? 0,
    );
  }

  /// F3: Batalkan permohonan (R6).
  Future<void> cancelBooking(String bookingId) async {
    final callable = functions.httpsCallable('cancelBooking');
    await callable.call<Map<String, dynamic>>({'bookingId': bookingId});
  }

  /// F4: Selesaikan kegiatan lebih awal (R5).
  Future<void> finishBookingNow(String bookingId) async {
    final callable = functions.httpsCallable('finishBookingNow');
    await callable.call<Map<String, dynamic>>({'bookingId': bookingId});
  }

  /// F5: Blokir slot ruangan oleh admin.
  Future<String> blockSlot({
    required String roomId,
    required DateTime mulai,
    required DateTime selesai,
    required String alasan,
  }) async {
    final callable = functions.httpsCallable('blockSlot');
    final res = await callable.call<Map<String, dynamic>>({
      'roomId': roomId,
      'mulai': mulai.toUtc().toIso8601String(),
      'selesai': selesai.toUtc().toIso8601String(),
      'alasan': alasan.trim(),
    });
    return (res.data['blockedId'] as String?) ?? '';
  }

  Future<void> unblockSlot(String blockedId) async {
    final callable = functions.httpsCallable('unblockSlot');
    await callable.call<Map<String, dynamic>>({'blockedId': blockedId});
  }

  /// Unggah lampiran surat (PDF / gambar, <= 5 MB) ke `lampiran/{uid}/{file}`.
  Future<String> uploadAttachment({
    required String uid,
    required Uint8List bytes,
    required String fileName,
    required String contentType,
  }) async {
    const maxBytes = 5 * 1024 * 1024;
    if (bytes.length > maxBytes) {
      throw Exception('Ukuran lampiran melebihi batas maksimal 5 MB.');
    }
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path =
        'lampiran/$uid/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    final ref = storage.ref(path);
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    return ref.getDownloadURL();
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
