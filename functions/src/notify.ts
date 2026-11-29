import * as admin from 'firebase-admin';
import { FieldValue } from 'firebase-admin/firestore';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { syncScheduleForBooking } from './schedule';

export interface NotificationPayload {
  userId: string;
  judul: string;
  isi: string;
  bookingId?: string;
}

export async function createNotificationAndSendFcm(
  db: FirebaseFirestore.Firestore,
  payload: NotificationPayload,
): Promise<void> {
  await db.collection('notifications').add({
    userId: payload.userId,
    judul: payload.judul,
    isi: payload.isi,
    bookingId: payload.bookingId ?? null,
    dibaca: false,
    createdAt: FieldValue.serverTimestamp(),
  });

  // Kirim push notification FCM bila pengguna memiliki token (aman bila emulator/tanpa kredensial FCM)
  try {
    const userDoc = await db.collection('users').doc(payload.userId).get();
    const tokens = ((userDoc.data()?.fcmTokens as unknown[]) ?? []).filter(
      (t): t is string => typeof t === 'string' && t.length > 0,
    );
    if (tokens.length === 0) return;

    const resp = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: {
        title: payload.judul,
        body: payload.isi,
      },
      data: {
        bookingId: payload.bookingId ?? '',
      },
    });

    const invalidTokens: string[] = [];
    resp.responses.forEach((r, idx) => {
      if (
        !r.success &&
        (r.error?.code === 'messaging/registration-token-not-registered' ||
          r.error?.code === 'messaging/invalid-registration-token')
      ) {
        invalidTokens.push(tokens[idx]);
      }
    });

    if (invalidTokens.length > 0) {
      await db.collection('users').doc(payload.userId).update({
        fcmTokens: FieldValue.arrayRemove(...invalidTokens),
      });
    }
  } catch {
    // Jangan gagalkan trigger bila FCM tidak aktif (mis. di Emulator lokal)
  }
}

export async function notifyAdmins(
  db: FirebaseFirestore.Firestore,
  payload: Omit<NotificationPayload, 'userId'>,
): Promise<void> {
  const adminsSnap = await db
    .collection('users')
    .where('role', 'in', ['admin', 'superadmin'])
    .where('aktif', '==', true)
    .get();

  await Promise.all(
    adminsSnap.docs.map((doc) =>
      createNotificationAndSendFcm(db, {
        userId: doc.id,
        ...payload,
      }),
    ),
  );
}

/**
 * F7: Firestore trigger pada setiap perubahan `bookings/{bookingId}`.
 * Menyelaraskan `schedule/{bookingId}` dan mengirim notifikasi ke admin/pemohon.
 */
export const onBookingWrite = onDocumentWritten(
  'bookings/{bookingId}',
  async (event) => {
    const db = admin.firestore();
    const bookingId = event.params.bookingId;
    const before = event.data?.before.data();
    const after = event.data?.after.data();

    await syncScheduleForBooking(db, bookingId, after);

    if (!after) return;

    const judul = String(after.judul ?? 'Kegiatan');
    const roomNama = String(after.roomNama ?? 'Ruangan');
    const userId = String(after.userId ?? '');
    const userNama = String(after.userNama ?? 'Pemohon');
    const newStatus = String(after.status ?? '');
    const oldStatus = before ? String(before.status ?? '') : null;

    if (!before && newStatus === 'menunggu') {
      await notifyAdmins(db, {
        judul: 'Permohonan Peminjaman Baru',
        isi: `${userNama} mengajukan "${judul}" di ${roomNama}.`,
        bookingId,
      });
      return;
    }

    if (oldStatus === 'revisi' && newStatus === 'menunggu') {
      await notifyAdmins(db, {
        judul: 'Permohonan Diajukan Ulang',
        isi: `${userNama} mengajukan ulang "${judul}" di ${roomNama}.`,
        bookingId,
      });
      return;
    }

    if (oldStatus !== newStatus && userId) {
      if (newStatus === 'disetujui') {
        await createNotificationAndSendFcm(db, {
          userId,
          judul: 'Permohonan Disetujui',
          isi: `Permohonan "${judul}" di ${roomNama} telah disetujui.`,
          bookingId,
        });
      } else if (newStatus === 'ditolak') {
        const reason = String(after.catatanAdmin ?? '');
        await createNotificationAndSendFcm(db, {
          userId,
          judul: 'Permohonan Ditolak',
          isi: `Permohonan "${judul}" ditolak.${reason ? ` Alasan: ${reason}` : ''}`,
          bookingId,
        });
      } else if (newStatus === 'revisi') {
        const reason = String(after.catatanAdmin ?? '');
        await createNotificationAndSendFcm(db, {
          userId,
          judul: 'Permohonan Perlu Revisi',
          isi: `Mohon perbaiki permohonan "${judul}".${reason ? ` Catatan: ${reason}` : ''}`,
          bookingId,
        });
      } else if (newStatus === 'dibatalkan') {
        await createNotificationAndSendFcm(db, {
          userId,
          judul: 'Permohonan Dibatalkan',
          isi: `Permohonan "${judul}" di ${roomNama} telah dibatalkan.`,
          bookingId,
        });
      }
    }

    // R3: beri tahu admin saat flagBentrok aktif
    const wasBentrok = Boolean(before?.flagBentrok);
    const isBentrok = Boolean(after.flagBentrok);
    if (!wasBentrok && isBentrok && newStatus === 'menunggu') {
      await notifyAdmins(db, {
        judul: 'Peringatan Jadwal Bentrok',
        isi: `Permohonan menunggu "${judul}" di ${roomNama} kini beririsan dengan jadwal yang disetujui.`,
        bookingId,
      });
    }
  },
);
