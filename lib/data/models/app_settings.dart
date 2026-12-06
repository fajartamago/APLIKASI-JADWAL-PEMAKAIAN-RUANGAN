import 'package:cloud_firestore/cloud_firestore.dart';

class AppSettings {
  const AppSettings({
    this.minLeadHours = 0,
    this.maxDurasiJam = 0,
    this.maxAktifPerPemohon = 0,
    this.pengumumanTV =
        'Ruangan yang sudah selesai dipakai otomatis tersedia kembali. Ajukan peminjaman melalui aplikasi Jadwal Ruangan.',
    this.tvJamAktifMulai = '07:00',
    this.tvJamAktifAkhir = '17:00',
    this.tvBergulirDetik = 10,
    this.tvTheme = 'biru',
    this.tvMode = 'terang',
  });

  final int minLeadHours;
  final int maxDurasiJam;
  final int maxAktifPerPemohon;
  final String pengumumanTV;
  final String tvJamAktifMulai;
  final String tvJamAktifAkhir;
  final int tvBergulirDetik;
  final String tvTheme;
  final String tvMode;

  factory AppSettings.fromMap(Map<String, dynamic>? data) {
    if (data == null) return const AppSettings();
    final tvJam = data['tvJamAktif'] as Map<String, dynamic>?;
    return AppSettings(
      minLeadHours: (data['minLeadHours'] as num?)?.toInt() ?? 0,
      maxDurasiJam: (data['maxDurasiJam'] as num?)?.toInt() ?? 0,
      maxAktifPerPemohon: (data['maxAktifPerPemohon'] as num?)?.toInt() ?? 0,
      pengumumanTV: (data['pengumumanTV'] as String?) ??
          'Ruangan yang sudah selesai dipakai otomatis tersedia kembali. Ajukan peminjaman melalui aplikasi Jadwal Ruangan.',
      tvJamAktifMulai: (tvJam?['mulai'] as String?) ?? '07:00',
      tvJamAktifAkhir: (tvJam?['akhir'] as String?) ?? '17:00',
      tvBergulirDetik: (data['tvBergulirDetik'] as num?)?.toInt() ?? 10,
      tvTheme: (data['tvTheme'] as String?) ?? 'biru',
      tvMode: (data['tvMode'] as String?) ?? 'terang',
    );
  }

  factory AppSettings.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    return AppSettings.fromMap(doc.data());
  }

  Map<String, dynamic> toMap() => {
        'minLeadHours': minLeadHours,
        'maxDurasiJam': maxDurasiJam,
        'maxAktifPerPemohon': maxAktifPerPemohon,
        'pengumumanTV': pengumumanTV,
        'tvJamAktif': {
          'mulai': tvJamAktifMulai,
          'akhir': tvJamAktifAkhir,
        },
        'tvBergulirDetik': tvBergulirDetik,
        'tvTheme': tvTheme,
        'tvMode': tvMode,
      };

  AppSettings copyWith({
    int? minLeadHours,
    int? maxDurasiJam,
    int? maxAktifPerPemohon,
    String? pengumumanTV,
    String? tvJamAktifMulai,
    String? tvJamAktifAkhir,
    int? tvBergulirDetik,
    String? tvTheme,
    String? tvMode,
  }) {
    return AppSettings(
      minLeadHours: minLeadHours ?? this.minLeadHours,
      maxDurasiJam: maxDurasiJam ?? this.maxDurasiJam,
      maxAktifPerPemohon: maxAktifPerPemohon ?? this.maxAktifPerPemohon,
      pengumumanTV: pengumumanTV ?? this.pengumumanTV,
      tvJamAktifMulai: tvJamAktifMulai ?? this.tvJamAktifMulai,
      tvJamAktifAkhir: tvJamAktifAkhir ?? this.tvJamAktifAkhir,
      tvBergulirDetik: tvBergulirDetik ?? this.tvBergulirDetik,
      tvTheme: tvTheme ?? this.tvTheme,
      tvMode: tvMode ?? this.tvMode,
    );
  }
}

class Holiday {
  const Holiday({required this.id, required this.nama});

  /// Format `yyyy-MM-dd` dalam WIB.
  final String id;
  final String nama;

  factory Holiday.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return Holiday(
      id: doc.id,
      nama: (data['nama'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toMap() => {'nama': nama};
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.userId,
    required this.judul,
    required this.isi,
    required this.dibaca,
    this.bookingId,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String judul;
  final String isi;
  final String? bookingId;
  final bool dibaca;
  final DateTime? createdAt;

  factory AppNotification.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    final ts = data['createdAt'];
    return AppNotification(
      id: doc.id,
      userId: (data['userId'] as String?) ?? '',
      judul: (data['judul'] as String?) ?? '',
      isi: (data['isi'] as String?) ?? '',
      bookingId: data['bookingId'] as String?,
      dibaca: (data['dibaca'] as bool?) ?? false,
      createdAt: ts is Timestamp ? ts.toDate().toUtc() : null,
    );
  }
}
