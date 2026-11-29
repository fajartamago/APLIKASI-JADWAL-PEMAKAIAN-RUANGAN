import 'package:cloud_firestore/cloud_firestore.dart';

class Unit {
  const Unit({required this.id, required this.nama});

  final String id;
  final String nama;

  factory Unit.fromMap(String id, Map<String, dynamic> data) {
    return Unit(
      id: id,
      nama: (data['nama'] as String?) ?? '',
    );
  }

  factory Unit.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    return Unit.fromMap(doc.id, doc.data() ?? const {});
  }

  Map<String, dynamic> toMap() => {'nama': nama};
}
