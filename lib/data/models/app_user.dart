import 'package:cloud_firestore/cloud_firestore.dart';

enum UserRole {
  pemohon('pemohon', 'Pemohon'),
  admin('admin', 'Admin / Penyetuju'),
  superadmin('superadmin', 'Superadmin'),
  display('display', 'Layar TV');

  const UserRole(this.value, this.label);
  final String value;
  final String label;

  static UserRole fromValue(String? raw) {
    return UserRole.values.firstWhere(
      (r) => r.value == raw,
      orElse: () => UserRole.pemohon,
    );
  }

  bool get isAdmin => this == UserRole.admin || this == UserRole.superadmin;
  bool get isSuperadmin => this == UserRole.superadmin;
  bool get isDisplay => this == UserRole.display;
}

class AppUser {
  const AppUser({
    required this.uid,
    required this.nip,
    required this.nama,
    required this.noHp,
    required this.unitId,
    required this.role,
    required this.aktif,
    this.theme = 'sejuk',
    this.mode = 'terang',
    this.fcmTokens = const [],
    this.createdAt,
  });

  final String uid;
  final String nip;
  final String nama;
  final String noHp;
  final String unitId;
  final UserRole role;
  final bool aktif;
  final String theme;
  final String mode;
  final List<String> fcmTokens;
  final DateTime? createdAt;

  factory AppUser.fromMap(String uid, Map<String, dynamic> data) {
    return AppUser(
      uid: uid,
      nip: (data['nip'] as String?) ?? '',
      nama: (data['nama'] as String?) ?? '',
      noHp: (data['noHp'] as String?) ?? '',
      unitId: (data['unitId'] as String?) ?? '',
      role: UserRole.fromValue(data['role'] as String?),
      aktif: (data['aktif'] as bool?) ?? true,
      theme: (data['theme'] as String?) ?? 'sejuk',
      mode: (data['mode'] as String?) ?? 'terang',
      fcmTokens: ((data['fcmTokens'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
      createdAt: _parseDateTime(data['createdAt']),
    );
  }

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    return AppUser.fromMap(doc.id, doc.data() ?? const {});
  }

  Map<String, dynamic> toMap() => {
        'nip': nip,
        'nama': nama,
        'noHp': noHp,
        'unitId': unitId,
        'role': role.value,
        'aktif': aktif,
        'theme': theme,
        'mode': mode,
        'fcmTokens': fcmTokens,
        if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
      };

  AppUser copyWith({
    String? nip,
    String? nama,
    String? noHp,
    String? unitId,
    UserRole? role,
    bool? aktif,
    String? theme,
    String? mode,
    List<String>? fcmTokens,
    DateTime? createdAt,
  }) {
    return AppUser(
      uid: uid,
      nip: nip ?? this.nip,
      nama: nama ?? this.nama,
      noHp: noHp ?? this.noHp,
      unitId: unitId ?? this.unitId,
      role: role ?? this.role,
      aktif: aktif ?? this.aktif,
      theme: theme ?? this.theme,
      mode: mode ?? this.mode,
      fcmTokens: fcmTokens ?? this.fcmTokens,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

DateTime? _parseDateTime(Object? raw) {
  if (raw == null) return null;
  if (raw is Timestamp) return raw.toDate().toUtc();
  if (raw is DateTime) return raw.toUtc();
  if (raw is String) return DateTime.tryParse(raw)?.toUtc();
  return null;
}
