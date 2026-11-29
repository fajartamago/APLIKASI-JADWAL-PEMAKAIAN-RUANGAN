import 'datetime_utils.dart';

/// Kontrak minimum rentang waktu untuk pemeriksaan bentrok R1.
abstract class TimeSlotLike {
  String get id;
  String get roomId;
  DateTime get mulai;
  DateTime get selesai;
  String get status;
  String get judul;
}

/// Utilitas pemeriksaan bentrok dan ketersediaan ruangan (Aturan R1, R2, R3, R5).
class ConflictUtils {
  ConflictUtils._();

  /// Status yang mengunci slot ruangan (R1 & R2).
  static const Set<String> lockingStatuses = {'disetujui', 'diblokir'};

  /// Aturan R1:
  /// Dua interval beririsan jika dan hanya jika `mulaiA < selesaiB && selesaiA > mulaiB`.
  /// Jadwal yang selesai tepat saat jadwal lain mulai (`selesaiA == mulaiB`) TIDAK bentrok.
  static bool hasOverlap({
    required DateTime mulaiA,
    required DateTime selesaiA,
    required DateTime mulaiB,
    required DateTime selesaiB,
  }) {
    final aStart = mulaiA.toUtc();
    final aEnd = selesaiA.toUtc();
    final bStart = mulaiB.toUtc();
    final bEnd = selesaiB.toUtc();
    return aStart.isBefore(bEnd) && aEnd.isAfter(bStart);
  }

  /// Mencari semua slot pengunci (`disetujui` / `diblokir`) pada ruangan yang sama
  /// yang beririsan dengan rentang `[mulai, selesai]`.
  static List<T> findLockingConflicts<T extends TimeSlotLike>({
    required Iterable<T> existingSlots,
    required String roomId,
    required DateTime mulai,
    required DateTime selesai,
    String? excludeId,
  }) {
    return existingSlots.where((slot) {
      if (slot.roomId != roomId) return false;
      if (excludeId != null && slot.id == excludeId) return false;
      if (!lockingStatuses.contains(slot.status)) return false;
      return hasOverlap(
        mulaiA: mulai,
        selesaiA: selesai,
        mulaiB: slot.mulai,
        selesaiB: slot.selesai,
      );
    }).toList();
  }

  /// Mencari slot berstatus `menunggu` yang beririsan (untuk info peringatan R3).
  static List<T> findPendingOverlaps<T extends TimeSlotLike>({
    required Iterable<T> existingSlots,
    required String roomId,
    required DateTime mulai,
    required DateTime selesai,
    String? excludeId,
  }) {
    return existingSlots.where((slot) {
      if (slot.roomId != roomId) return false;
      if (excludeId != null && slot.id == excludeId) return false;
      if (slot.status != 'menunggu') return false;
      return hasOverlap(
        mulaiA: mulai,
        selesaiA: selesai,
        mulaiB: slot.mulai,
        selesaiB: slot.selesai,
      );
    }).toList();
  }

  /// Menghitung status ketersediaan realtime ruangan pada saat [now] (Aturan R5).
  /// Tidak bergantung pada field tersimpan sehingga akurat meski scheduler belum jalan.
  static RoomLiveStatus computeRoomLiveStatus<T extends TimeSlotLike>({
    required Iterable<T> roomSlots,
    required String roomId,
    DateTime? now,
  }) {
    final current = (now ?? DateTime.now()).toUtc();
    final activeLocks = roomSlots.where((s) {
      if (s.roomId != roomId) return false;
      if (!lockingStatuses.contains(s.status)) return false;
      final start = s.mulai.toUtc();
      final end = s.selesai.toUtc();
      return !current.isBefore(start) && current.isBefore(end);
    }).toList()
      ..sort((a, b) => a.selesai.compareTo(b.selesai));

    if (activeLocks.isNotEmpty) {
      final slot = activeLocks.first;
      return RoomLiveStatus(
        available: false,
        blocked: slot.status == 'diblokir',
        until: slot.selesai,
        activeTitle: slot.judul,
        label: slot.status == 'diblokir'
            ? 'Diblokir sampai ${DateTimeUtils.formatTime(slot.selesai)}'
            : 'Dipakai sampai ${DateTimeUtils.formatTime(slot.selesai)}',
      );
    }

    return const RoomLiveStatus(
      available: true,
      blocked: false,
      label: 'Tersedia',
    );
  }
}

class RoomLiveStatus {
  const RoomLiveStatus({
    required this.available,
    required this.blocked,
    required this.label,
    this.until,
    this.activeTitle,
  });

  final bool available;
  final bool blocked;
  final String label;
  final DateTime? until;
  final String? activeTitle;
}
