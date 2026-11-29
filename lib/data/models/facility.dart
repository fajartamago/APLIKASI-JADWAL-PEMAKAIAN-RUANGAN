import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class Facility {
  const Facility({
    required this.id,
    required this.nama,
    required this.ikon,
  });

  final String id;
  final String nama;
  final String ikon;

  factory Facility.fromMap(String id, Map<String, dynamic> data) {
    return Facility(
      id: id,
      nama: (data['nama'] as String?) ?? '',
      ikon: (data['ikon'] as String?) ?? 'check_circle',
    );
  }

  factory Facility.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    return Facility.fromMap(doc.id, doc.data() ?? const {});
  }

  Map<String, dynamic> toMap() => {
        'nama': nama,
        'ikon': ikon,
      };

  IconData get iconData => facilityIconFromKey(ikon);

  static IconData facilityIconFromKey(String key) {
    switch (key.toLowerCase()) {
      case 'proyektor':
      case 'videocam':
      case 'cast':
        return Icons.cast_for_education_outlined;
      case 'ac':
      case 'ac_unit':
        return Icons.ac_unit_rounded;
      case 'wifi':
        return Icons.wifi_rounded;
      case 'sound':
      case 'mic':
      case 'volume_up':
        return Icons.mic_none_rounded;
      case 'tv':
      case 'videoconf':
      case 'tv_rounded':
        return Icons.tv_rounded;
      case 'papan':
      case 'whiteboard':
      case 'edit':
        return Icons.draw_outlined;
      case 'komputer':
      case 'computer':
        return Icons.computer_rounded;
      case 'podium':
      case 'stage':
        return Icons.record_voice_over_outlined;
      case 'kamera':
      case 'camera':
        return Icons.videocam_outlined;
      default:
        return Icons.verified_outlined;
    }
  }
}
