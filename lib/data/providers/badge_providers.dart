import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/auth_repo.dart';
import 'firebase_providers.dart';

/// Jumlah permohonan berstatus 'menunggu' untuk badge menu Persetujuan (admin+).
final pendingApprovalCountProvider = StreamProvider<int>((ref) {
  final user = ref.watch(currentUserProvider).asData?.value;
  if (user == null || !user.role.isAdmin) {
    return Stream.value(0);
  }
  final db = ref.watch(firestoreProvider);
  return db
      .collection('bookings')
      .where('status', isEqualTo: 'menunggu')
      .snapshots()
      .map((snap) => snap.docs.length);
});

/// Jumlah notifikasi belum dibaca untuk badge lonceng di AppBar.
final unreadNotificationCountProvider = StreamProvider<int>((ref) {
  final user = ref.watch(currentUserProvider).asData?.value;
  if (user == null || user.role.isDisplay) {
    return Stream.value(0);
  }
  final db = ref.watch(firestoreProvider);
  return db
      .collection('notifications')
      .where('userId', isEqualTo: user.uid)
      .where('dibaca', isEqualTo: false)
      .snapshots()
      .map((snap) => snap.docs.length);
});
