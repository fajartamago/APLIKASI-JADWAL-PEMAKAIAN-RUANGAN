import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/conflict.dart';

enum BookingStatus {
  menunggu('menunggu', 'Menunggu'),
  disetujui('disetujui', 'Disetujui'),
  ditolak('ditolak', 'Ditolak'),
  revisi('revisi', 'Perlu Revisi'),
  dibatalkan('dibatalkan', 'Dibatalkan'),
  selesai('selesai', 'Selesai');

  const BookingStatus(this.value, this.label);
  final String value;
  final String label;

  static BookingStatus fromValue(String? raw) {
    return BookingStatus.values.firstWhere(
      (s) => s.value == raw,
      orElse: () => BookingStatus.menunggu,
    );
  }

  bool get isActiveTab =>
      this == BookingStatus.menunggu ||
      this == BookingStatus.disetujui ||
      this == BookingStatus.revisi;
}

class Booking implements TimeSlotLike {
  const Booking({
    required this.id,
    required this.roomId,
    required this.roomNama,
    required this.userId,
    required this.userNama,
    required this.unitId,
    required this.unitNama,
    required this.noHp,
    required this.judul,
    required this.deskripsi,
    required this.jumlahPeserta,
    required this.kebutuhan,
    required this.mulai,
    required this.selesai,
    required this.statusEnum,
    this.lampiranUrl,
    this.catatanAdmin,
    this.diputuskanOleh,
    this.diputuskanPada,
    this.flagBentrok = false,
    this.grupUlang,
    this.createdAt,
    this.updatedAt,
  });

  @override
  final String id;
  @override
  final String roomId;
  final String roomNama;
  final String userId;
  final String userNama;
  final String unitId;
  final String unitNama;
  final String noHp;
  @override
  final String judul;
  final String deskripsi;
  final int jumlahPeserta;
  final List<String> kebutuhan;
  final String? lampiranUrl;
  @override
  final DateTime mulai;
  @override
  final DateTime selesai;
  final BookingStatus statusEnum;
  final String? catatanAdmin;
  final String? diputuskanOleh;
  final DateTime? diputuskanPada;
  final bool flagBentrok;
  final String? grupUlang;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  @override
  String get status => statusEnum.value;

  /// Apakah permohonan sedang berlangsung pada saat [now] (untuk aksi "Selesaikan sekarang").
  bool isOngoingAt([DateTime? now]) {
    final t = (now ?? DateTime.now()).toUtc();
    return statusEnum == BookingStatus.disetujui &&
        !t.isBefore(mulai.toUtc()) &&
        t.isBefore(selesai.toUtc());
  }

  /// Apakah pemohon masih boleh membatalkan (R6: sebelum waktu mulai).
  bool canCancelByOwner([DateTime? now]) {
    final t = (now ?? DateTime.now()).toUtc();
    if (statusEnum == BookingStatus.menunggu ||
        statusEnum == BookingStatus.revisi) {
      return true;
    }
    if (statusEnum == BookingStatus.disetujui) {
      return t.isBefore(mulai.toUtc());
    }
    return false;
  }

  double get durationHours =>
      selesai.toUtc().difference(mulai.toUtc()).inMinutes / 60.0;

  factory Booking.fromMap(String id, Map<String, dynamic> data) {
    return Booking(
      id: id,
      roomId: (data['roomId'] as String?) ?? '',
      roomNama: (data['roomNama'] as String?) ?? '',
      userId: (data['userId'] as String?) ?? '',
      userNama: (data['userNama'] as String?) ?? '',
      unitId: (data['unitId'] as String?) ?? '',
      unitNama: (data['unitNama'] as String?) ?? '',
      noHp: (data['noHp'] as String?) ?? '',
      judul: (data['judul'] as String?) ?? '',
      deskripsi: (data['deskripsi'] as String?) ?? '',
      jumlahPeserta: (data['jumlahPeserta'] as num?)?.toInt() ?? 1,
      kebutuhan: ((data['kebutuhan'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
      lampiranUrl: data['lampiranUrl'] as String?,
      mulai: _ts(data['mulai']) ?? DateTime.now().toUtc(),
      selesai: _ts(data['selesai']) ?? DateTime.now().toUtc(),
      statusEnum: BookingStatus.fromValue(data['status'] as String?),
      catatanAdmin: data['catatanAdmin'] as String?,
      diputuskanOleh: data['diputuskanOleh'] as String?,
      diputuskanPada: _ts(data['diputuskanPada']),
      flagBentrok: (data['flagBentrok'] as bool?) ?? false,
      grupUlang: data['grupUlang'] as String?,
      createdAt: _ts(data['createdAt']),
      updatedAt: _ts(data['updatedAt']),
    );
  }

  factory Booking.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    return Booking.fromMap(doc.id, doc.data() ?? const {});
  }
}

DateTime? _ts(Object? raw) {
  if (raw == null) return null;
  if (raw is Timestamp) return raw.toDate().toUtc();
  if (raw is DateTime) return raw.toUtc();
  if (raw is String) return DateTime.tryParse(raw)?.toUtc();
  return null;
}
