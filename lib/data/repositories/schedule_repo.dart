import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/datetime_utils.dart';
import '../models/schedule_slot.dart';
import '../providers/firebase_providers.dart';

class ScheduleRepository {
  ScheduleRepository({required this.firestore});

  final FirebaseFirestore firestore;

  /// Stream semua slot pada koleksi `schedule` dalam rentang `[rangeStart, rangeEnd]`
  /// (mencakup jadwal yang mulai sebelum rangeEnd dan selesai setelah rangeStart).
  Stream<List<ScheduleSlot>> watchRange({
    required DateTime rangeStart,
    required DateTime rangeEnd,
    String? roomId,
    bool approvedOnly = false,
  }) {
    Query<Map<String, dynamic>> query = firestore.collection('schedule');
    if (roomId != null) {
      query = query.where('roomId', isEqualTo: roomId);
    }
    if (approvedOnly) {
      query = query.where('status', isEqualTo: 'disetujui');
    }
    query = query
        .where('mulai', isLessThan: Timestamp.fromDate(rangeEnd.toUtc()))
        .orderBy('mulai');

    final startUtc = rangeStart.toUtc();
    return query.snapshots().map((snap) {
      return snap.docs
          .map(ScheduleSlot.fromDoc)
          .where((slot) => slot.selesai.toUtc().isAfter(startUtc))
          .toList();
    });
  }

  /// Ambil slot secara one-shot untuk pengecekan bentrok cepat pada form.
  Future<List<ScheduleSlot>> fetchRoomSlots({
    required String roomId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) async {
    final snap = await firestore
        .collection('schedule')
        .where('roomId', isEqualTo: roomId)
        .where('mulai', isLessThan: Timestamp.fromDate(rangeEnd.toUtc()))
        .orderBy('mulai')
        .get();

    final startUtc = rangeStart.toUtc();
    return snap.docs
        .map(ScheduleSlot.fromDoc)
        .where((slot) => slot.selesai.toUtc().isAfter(startUtc))
        .toList();
  }

  /// Stream jadwal hari ini (WIB) untuk status ketersediaan katalog dan layar TV /papan.
  Stream<List<ScheduleSlot>> watchToday({bool approvedOnly = false}) {
    final now = DateTime.now();
    return watchRange(
      rangeStart: DateTimeUtils.startOfWibDay(now),
      rangeEnd: DateTimeUtils.endOfWibDay(now),
      approvedOnly: approvedOnly,
    );
  }
}

final scheduleRepoProvider = Provider<ScheduleRepository>((ref) {
  return ScheduleRepository(firestore: ref.watch(firestoreProvider));
});

/// Stream jadwal hari ini (semua status di `schedule`) untuk indikator realtime katalog.
final todayScheduleProvider = StreamProvider<List<ScheduleSlot>>((ref) {
  return ref.watch(scheduleRepoProvider).watchToday();
});

/// Stream jadwal hari ini khusus `disetujui` untuk layar TV /papan (Aturan R8).
final todayApprovedScheduleProvider = StreamProvider<List<ScheduleSlot>>((ref) {
  return ref.watch(scheduleRepoProvider).watchToday(approvedOnly: true);
});
