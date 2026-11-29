import * as admin from 'firebase-admin';
import { Timestamp } from 'firebase-admin/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';

/**
 * Logika F8 (dapat dipanggil langsung pada pengujian emulator):
 * 1. Mengubah bookings status 'disetujui' dengan selesai < now menjadi 'selesai' (R5).
 * 2. Menghapus dokumen cermin `schedule` yang sudah lebih dari 7 hari selesai (Bagian D).
 */
export async function runMarkFinished(
  db: FirebaseFirestore.Firestore,
  now: Date = new Date(),
): Promise<{ finishedCount: number; cleanedScheduleCount: number }> {
  const nowTs = Timestamp.fromDate(now);
  const sevenDaysAgoTs = Timestamp.fromDate(
    new Date(now.getTime() - 7 * 24 * 3600 * 1000),
  );

  // 1. Tandai booking lampau sebagai 'selesai'
  const pastApprovedSnap = await db
    .collection('bookings')
    .where('status', '==', 'disetujui')
    .where('selesai', '<', nowTs)
    .limit(400)
    .get();

  let finishedCount = 0;
  if (!pastApprovedSnap.empty) {
    const batch = db.batch();
    for (const doc of pastApprovedSnap.docs) {
      batch.update(doc.ref, {
        status: 'selesai',
        updatedAt: nowTs,
      });
      finishedCount++;
    }
    await batch.commit();
  }

  // 2. Bersihkan dokumen `schedule` yang telah lewat > 7 hari
  const oldScheduleSnap = await db
    .collection('schedule')
    .where('selesai', '<', sevenDaysAgoTs)
    .limit(400)
    .get();

  let cleanedScheduleCount = 0;
  if (!oldScheduleSnap.empty) {
    const batch = db.batch();
    for (const doc of oldScheduleSnap.docs) {
      batch.delete(doc.ref);
      cleanedScheduleCount++;
    }
    await batch.commit();
  }

  return { finishedCount, cleanedScheduleCount };
}

export const markFinished = onSchedule(
  {
    schedule: 'every 5 minutes',
    timeZone: 'Asia/Jakarta',
  },
  async () => {
    await runMarkFinished(admin.firestore());
  },
);
