import * as admin from 'firebase-admin';

export interface SafeScheduleDoc {
  bookingId: string;
  roomId: string;
  roomNama: string;
  judul: string;
  unitNama: string;
  mulai: admin.firestore.Timestamp;
  selesai: admin.firestore.Timestamp;
  status: 'menunggu' | 'disetujui' | 'diblokir';
}

/**
 * Membangun dokumen cermin aman untuk koleksi `schedule/{id}`.
 * Aturan R8: TANPA noHp, lampiranUrl, kebutuhan, deskripsi.
 */
export function buildSafeScheduleDoc(
  bookingId: string,
  booking: FirebaseFirestore.DocumentData,
  status: 'menunggu' | 'disetujui' | 'diblokir',
): SafeScheduleDoc {
  return {
    bookingId,
    roomId: String(booking.roomId ?? ''),
    roomNama: String(booking.roomNama ?? ''),
    judul: String(booking.judul ?? ''),
    unitNama: String(booking.unitNama ?? ''),
    mulai: booking.mulai as admin.firestore.Timestamp,
    selesai: booking.selesai as admin.firestore.Timestamp,
    status,
  };
}

/**
 * Menyelaraskan `schedule/{bookingId}` dari perubahan pada `bookings/{bookingId}`.
 */
export async function syncScheduleForBooking(
  db: FirebaseFirestore.Firestore,
  bookingId: string,
  booking: FirebaseFirestore.DocumentData | undefined,
): Promise<void> {
  const schedRef = db.collection('schedule').doc(bookingId);

  if (!booking) {
    await schedRef.delete();
    return;
  }

  const status = String(booking.status ?? '');
  if (status === 'menunggu' || status === 'disetujui') {
    await schedRef.set(
      buildSafeScheduleDoc(bookingId, booking, status),
      { merge: true },
    );
  } else if (status === 'selesai') {
    // Tetap perbarui waktu selesai (bila finishBookingNow memotong durasi)
    // agar slot sesudahnya langsung terbuka; pembersihan >7 hari oleh markFinished.
    const existing = await schedRef.get();
    if (existing.exists) {
      await schedRef.update({
        selesai: booking.selesai,
        status: 'disetujui',
      });
    }
  } else {
    // ditolak | revisi | dibatalkan -> hapus dari schedule agar slot bersih
    await schedRef.delete();
  }
}
