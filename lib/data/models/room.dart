import 'package:cloud_firestore/cloud_firestore.dart';

class Room {
  const Room({
    required this.id,
    required this.nama,
    required this.kode,
    required this.lokasi,
    required this.lantai,
    required this.kapasitas,
    this.deskripsi = '',
    this.aturan = '',
    this.fasilitasIds = const [],
    this.fotoUrls = const [],
    this.jamBuka = '07:30',
    this.jamTutup = '16:00',
    this.aktif = true,
    this.urutan = 0,
    String? namaLower,
  }) : namaLower = namaLower ?? '';

  final String id;
  final String nama;
  final String kode;
  final String lokasi;
  final int lantai;
  final int kapasitas;
  final String deskripsi;
  final String aturan;
  final List<String> fasilitasIds;
  final List<String> fotoUrls;
  final String jamBuka;
  final String jamTutup;
  final bool aktif;
  final int urutan;
  final String namaLower;

  String? get coverUrl => fotoUrls.isNotEmpty ? fotoUrls.first : null;

  factory Room.fromMap(String id, Map<String, dynamic> data) {
    final nama = (data['nama'] as String?) ?? '';
    return Room(
      id: id,
      nama: nama,
      kode: (data['kode'] as String?) ?? '',
      lokasi: (data['lokasi'] as String?) ?? '',
      lantai: (data['lantai'] as num?)?.toInt() ?? 1,
      kapasitas: (data['kapasitas'] as num?)?.toInt() ?? 10,
      deskripsi: (data['deskripsi'] as String?) ?? '',
      aturan: (data['aturan'] as String?) ?? '',
      fasilitasIds: ((data['fasilitasIds'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
      fotoUrls: ((data['fotoUrls'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
      jamBuka: (data['jamBuka'] as String?) ?? '07:30',
      jamTutup: (data['jamTutup'] as String?) ?? '16:00',
      aktif: (data['aktif'] as bool?) ?? true,
      urutan: (data['urutan'] as num?)?.toInt() ?? 0,
      namaLower: ((data['namaLower'] as String?) ?? nama).toLowerCase(),
    );
  }

  factory Room.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    return Room.fromMap(doc.id, doc.data() ?? const {});
  }

  Map<String, dynamic> toMap() => {
        'nama': nama,
        'kode': kode,
        'lokasi': lokasi,
        'lantai': lantai,
        'kapasitas': kapasitas,
        'deskripsi': deskripsi,
        'aturan': aturan,
        'fasilitasIds': fasilitasIds,
        'fotoUrls': fotoUrls,
        'jamBuka': jamBuka,
        'jamTutup': jamTutup,
        'aktif': aktif,
        'urutan': urutan,
        'namaLower': nama.toLowerCase(),
      };

  Room copyWith({
    String? nama,
    String? kode,
    String? lokasi,
    int? lantai,
    int? kapasitas,
    String? deskripsi,
    String? aturan,
    List<String>? fasilitasIds,
    List<String>? fotoUrls,
    String? jamBuka,
    String? jamTutup,
    bool? aktif,
    int? urutan,
  }) {
    final nextNama = nama ?? this.nama;
    return Room(
      id: id,
      nama: nextNama,
      kode: kode ?? this.kode,
      lokasi: lokasi ?? this.lokasi,
      lantai: lantai ?? this.lantai,
      kapasitas: kapasitas ?? this.kapasitas,
      deskripsi: deskripsi ?? this.deskripsi,
      aturan: aturan ?? this.aturan,
      fasilitasIds: fasilitasIds ?? this.fasilitasIds,
      fotoUrls: fotoUrls ?? this.fotoUrls,
      jamBuka: jamBuka ?? this.jamBuka,
      jamTutup: jamTutup ?? this.jamTutup,
      aktif: aktif ?? this.aktif,
      urutan: urutan ?? this.urutan,
      namaLower: nextNama.toLowerCase(),
    );
  }
}
