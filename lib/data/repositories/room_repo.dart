import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/room.dart';
import '../providers/firebase_providers.dart';

class RoomPageResult {
  const RoomPageResult({
    required this.items,
    required this.lastDocument,
    required this.hasMore,
  });

  final List<Room> items;
  final DocumentSnapshot<Map<String, dynamic>>? lastDocument;
  final bool hasMore;
}

class RoomRepository {
  RoomRepository({
    required this.firestore,
    required this.storage,
  });

  final FirebaseFirestore firestore;
  final FirebaseStorage storage;

  static const int defaultPageSize = 12;

  Stream<List<Room>> watchRooms({bool activeOnly = true}) {
    Query<Map<String, dynamic>> query = firestore.collection('rooms');
    if (activeOnly) {
      query = query.where('aktif', isEqualTo: true);
    }
    query = query.orderBy('urutan');
    return query
        .snapshots()
        .map((snap) => snap.docs.map(Room.fromDoc).toList());
  }

  Stream<Room?> watchRoom(String roomId) {
    return firestore.collection('rooms').doc(roomId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return Room.fromDoc(doc);
    });
  }

  /// Paging sisi server menggunakan `limit` + `startAfterDocument` dan
  /// pencarian awalan `namaLower >= q && namaLower < q + '\uf8ff'` (Bagian G3.2).
  Future<RoomPageResult> fetchRoomsPage({
    int pageSize = defaultPageSize,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
    String? searchPrefix,
    bool activeOnly = true,
  }) async {
    Query<Map<String, dynamic>> query = firestore.collection('rooms');
    if (activeOnly) {
      query = query.where('aktif', isEqualTo: true);
    }

    final q = searchPrefix?.trim().toLowerCase() ?? '';
    if (q.isNotEmpty) {
      query = query
          .where('namaLower', isGreaterThanOrEqualTo: q)
          .where('namaLower', isLessThan: '$q\uf8ff')
          .orderBy('namaLower');
    } else {
      query = query.orderBy('urutan');
    }

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    // Minta pageSize + 1 untuk mengetahui apakah masih ada halaman berikutnya.
    final snap = await query.limit(pageSize + 1).get();
    final hasMore = snap.docs.length > pageSize;
    final pageDocs = hasMore ? snap.docs.sublist(0, pageSize) : snap.docs;

    return RoomPageResult(
      items: pageDocs.map(Room.fromDoc).toList(),
      lastDocument: pageDocs.isNotEmpty ? pageDocs.last : null,
      hasMore: hasMore,
    );
  }

  Future<String> saveRoom(Room room) async {
    final col = firestore.collection('rooms');
    final data = room.toMap();
    if (room.id.isEmpty) {
      final doc = await col.add(data);
      return doc.id;
    }
    await col.doc(room.id).set(data, SetOptions(merge: true));
    return room.id;
  }

  Future<void> deleteRoom(String roomId) {
    return firestore.collection('rooms').doc(roomId).delete();
  }

  Future<void> updateOrder(List<Room> orderedRooms) async {
    final batch = firestore.batch();
    for (var i = 0; i < orderedRooms.length; i++) {
      batch.update(
        firestore.collection('rooms').doc(orderedRooms[i].id),
        {'urutan': i + 1},
      );
    }
    await batch.commit();
  }

  /// Unggah foto ruangan ke Storage `rooms/{roomId}/{file}` (<= 5 MB, image/*).
  Future<String> uploadRoomPhoto({
    required String roomId,
    required Uint8List bytes,
    required String fileName,
    String contentType = 'image/jpeg',
  }) async {
    const maxBytes = 5 * 1024 * 1024;
    if (bytes.length > maxBytes) {
      throw Exception('Ukuran foto melebihi batas maksimal 5 MB.');
    }
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path =
        'rooms/$roomId/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    final ref = storage.ref(path);
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    return ref.getDownloadURL();
  }
}

final roomRepoProvider = Provider<RoomRepository>((ref) {
  return RoomRepository(
    firestore: ref.watch(firestoreProvider),
    storage: ref.watch(firebaseStorageProvider),
  );
});

final activeRoomsProvider = StreamProvider<List<Room>>((ref) {
  return ref.watch(roomRepoProvider).watchRooms(activeOnly: true);
});

final allRoomsProvider = StreamProvider<List<Room>>((ref) {
  return ref.watch(roomRepoProvider).watchRooms(activeOnly: false);
});

final roomDetailProvider = StreamProvider.family<Room?, String>((ref, roomId) {
  return ref.watch(roomRepoProvider).watchRoom(roomId);
});
