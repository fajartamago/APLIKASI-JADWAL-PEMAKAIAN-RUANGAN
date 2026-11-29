import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/conflict.dart';

enum ScheduleStatus {
  menunggu('menunggu', 'Menunggu'),
  disetujui('disetujui', 'Disetujui'),
  diblokir('diblokir', 'Diblokir');

  const ScheduleStatus(this.value, this.label);
  final String value;
  final String label;

  static ScheduleStatus fromValue(String? raw) {
    return ScheduleStatus.values.firstWhere(
      (s) => s.value == raw,
      orElse: () => ScheduleStatus.menunggu,
    );
  }

  bool get isLocked =>
      this == ScheduleStatus.disetujui || this == ScheduleStatus.diblokir;
}

/// Cermin aman jadwal dari koleksi `schedule/{id}` (Aturan R8:
/// TANPA noHp, lampiran, kebutuhan, deskripsi).
class ScheduleSlot implements TimeSlotLike {
  const ScheduleSlot({
    required this.id,
    required this.bookingId,
    required this.roomId,
    required this.roomNama,
    required this.judul,
    required this.unitNama,
    required this.mulai,
    required this.selesai,
    required this.statusEnum,
  });

  @override
  final String id;
  final String bookingId;
  @override
  final String roomId;
  final String roomNama;
  @override
  final String judul;
  final String unitNama;
  @override
  final DateTime mulai;
  @override
  final DateTime selesai;
  final ScheduleStatus statusEnum;

  @override
  String get status => statusEnum.value;

  bool isOngoingAt([DateTime? now]) {
    final t = (now ?? DateTime.now()).toUtc();
    return statusEnum == ScheduleStatus.disetujui &&
        !t.isBefore(mulai.toUtc()) &&
        t.isBefore(selesai.toUtc());
  }

  factory ScheduleSlot.fromMap(String id, Map<String, dynamic> data) {
    return ScheduleSlot(
      id: id,
      bookingId: (data['bookingId'] as String?) ?? id,
      roomId: (data['roomId'] as String?) ?? '',
      roomNama: (data['roomNama'] as String?) ?? '',
      judul: (data['judul'] as String?) ?? '',
      unitNama: (data['unitNama'] as String?) ?? '',
      mulai: _parseTs(data['mulai']) ?? DateTime.now().toUtc(),
      selesai: _parseTs(data['selesai']) ?? DateTime.now().toUtc(),
      statusEnum: ScheduleStatus.fromValue(data['status'] as String?),
    );
  }

  factory ScheduleSlot.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    return ScheduleSlot.fromMap(doc.id, doc.data() ?? const {});
  }
}

DateTime? _parseTs(Object? raw) {
  if (raw == null) return null;
  if (raw is Timestamp) return raw.toDate().toUtc();
  if (raw is DateTime) return raw.toUtc();
  if (raw is String) return DateTime.tryParse(raw)?.toUtc();
  return null;
}
