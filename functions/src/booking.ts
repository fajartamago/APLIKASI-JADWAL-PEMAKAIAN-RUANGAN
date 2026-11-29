import * as admin from 'firebase-admin';
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { CallerProfile, requireRole } from './auth_helper';
import { overlap, validateBookingR4 } from './conflict';
import { notifyAdmins } from './notify';
import { buildSafeScheduleDoc } from './schedule';

export interface SubmitBookingInput {
  roomId: string;
  judul: string;
  deskripsi?: string;
  jumlahPeserta: number;
  kebutuhan?: string[];
  lampiranUrl?: string | null;
  mulai: string;
  selesai: string;
  ulangRentang?: Array<{ mulai: string; selesai: string }>;
  resubmitBookingId?: string | null;
}

export interface DecideBookingInput {
  bookingId: string;
  keputusan: 'setujui' | 'tolak' | 'revisi';
  catatan?: string;
}

export interface BlockSlotInput {
  roomId: string;
  mulai: string;
  selesai: string;
  alasan: string;
}

/**
 * F1 Core: mengajukan permohonan baru (tunggal/berulang) atau mengajukan ulang revisi.
 */
export async function submitBookingCore(
  db: FirebaseFirestore.Firestore,
  caller: CallerProfile,
  data: SubmitBookingInput,
  now: Date = new Date(),
): Promise<{ bookingId: string; bookingIds: string[]; grupUlang: string | null }> {
  const roomId = String(data.roomId ?? '').trim();
  const judul = String(data.judul ?? '').trim();
  const deskripsi = String(data.deskripsi ?? '').trim();
  const jumlahPeserta = Number(data.jumlahPeserta ?? 1);
  const kebutuhan = Array.isArray(data.kebutuhan)
    ? data.kebutuhan.map((k) => String(k).trim()).filter(Boolean)
    : [];
  const lampiranUrl = data.lampiranUrl ? String(data.lampiranUrl).trim() : null;
  const resubmitBookingId = data.resubmitBookingId
    ? String(data.resubmitBookingId).trim()
    : null;

  if (!roomId) {
    throw new HttpsError('invalid-argument', 'Ruangan wajib dipilih.');
  }
  if (!judul) {
    throw new HttpsError('invalid-argument', 'Judul kegiatan wajib diisi.');
  }

  // Daftar rentang waktu (1 untuk tunggal, >1 untuk berulang)
  const ranges: Array<{ mulai: Date; selesai: Date }> =
    Array.isArray(data.ulangRentang) && data.ulangRentang.length > 0
      ? data.ulangRentang.map((r) => ({
          mulai: new Date(r.mulai),
          selesai: new Date(r.selesai),
        }))
      : [{ mulai: new Date(data.mulai), selesai: new Date(data.selesai) }];

  if (ranges.length > 24) {
    throw new HttpsError(
      'invalid-argument',
      'Maksimal 24 jadwal berulang dalam satu pengajuan.',
    );
  }

  // Baca data pendukung: ruangan, pengaturan, hari libur, unit, kuota aktif
  const [roomSnap, settingsSnap, holidaysSnap, unitSnap, activeBookingsSnap] =
    await Promise.all([
      db.collection('rooms').doc(roomId).get(),
      db.collection('settings').doc('app').get(),
      db.collection('holidays').get(),
      caller.unitId
        ? db.collection('units').doc(caller.unitId).get()
        : Promise.resolve(null),
      db
        .collection('bookings')
        .where('userId', '==', caller.uid)
        .where('status', 'in', ['menunggu', 'disetujui', 'revisi'])
        .get(),
    ]);

  if (!roomSnap.exists) {
    throw new HttpsError('not-found', 'Ruangan tidak ditemukan.');
  }
  const room = roomSnap.data() as Record<string, unknown>;
  if (room.aktif === false) {
    throw new HttpsError(
      'failed-precondition',
      'Ruangan sedang nonaktif dan tidak dapat dipinjam.',
    );
  }

  const settings = (settingsSnap.data() as Record<string, unknown>) ?? {};
  const minLeadHours = Number(settings.minLeadHours ?? 24);
  const maxDurasiJam = Number(settings.maxDurasiJam ?? 12);
  const maxAktifPerPemohon = Number(settings.maxAktifPerPemohon ?? 0);

  const holidayNames: Record<string, string> = {};
  for (const h of holidaysSnap.docs) {
    holidayNames[h.id] = String(h.data().nama ?? '');
  }

  const unitNama = unitSnap?.exists
    ? String(unitSnap.data()?.nama ?? '')
    : caller.unitId;
  const activeCount = resubmitBookingId
    ? Math.max(0, activeBookingsSnap.size - 1)
    : activeBookingsSnap.size;

  // 1. Validasi R4 untuk setiap rentang
  for (let i = 0; i < ranges.length; i++) {
    const r = ranges[i];
    const check = validateBookingR4({
      mulai: r.mulai,
      selesai: r.selesai,
      jamBuka: String(room.jamBuka ?? '07:30'),
      jamTutup: String(room.jamTutup ?? '16:00'),
      minLeadHours,
      maxDurasiJam,
      maxAktifPerPemohon,
      activeBookingsCount: activeCount + i,
      holidayNames,
      jumlahPeserta,
      roomCapacity: Number(room.kapasitas ?? 0),
      now,
      bypassLeadTime: caller.role === 'admin' || caller.role === 'superadmin',
    });
    if (!check.valid) {
      throw new HttpsError(
        'failed-precondition',
        check.message ?? 'Pengajuan tidak memenuhi ketentuan.',
      );
    }
  }

  const grupUlang = ranges.length > 1 ? db.collection('bookings').doc().id : null;
  const bookingIds: string[] = [];

  // 2. Transaksi atomik: cek bentrok terhadap schedule disetujui/diblokir + tulis booking & schedule
  await db.runTransaction(async (tx) => {
    // Jika mengajukan ulang revisi, pastikan dokumen milik pemohon & berstatus 'revisi'
    let resubmitRef: FirebaseFirestore.DocumentReference | null = null;
    if (resubmitBookingId) {
      resubmitRef = db.collection('bookings').doc(resubmitBookingId);
      const existing = await tx.get(resubmitRef);
      if (!existing.exists) {
        throw new HttpsError('not-found', 'Permohonan yang akan direvisi tidak ditemukan.');
      }
      const existingData = existing.data()!;
      if (existingData.userId !== caller.uid && caller.role === 'pemohon') {
        throw new HttpsError('permission-denied', 'Anda tidak berhak mengubah permohonan ini.');
      }
      if (existingData.status !== 'revisi') {
        throw new HttpsError(
          'failed-precondition',
          'Hanya permohonan berstatus revisi yang dapat diajukan ulang.',
        );
      }
    }

    // Cek bentrok R1/R2 untuk setiap rentang
    for (const r of ranges) {
      const endTs = admin.firestore.Timestamp.fromDate(r.selesai);
      const conflictQuery = db
        .collection('schedule')
        .where('roomId', '==', roomId)
        .where('status', 'in', ['disetujui', 'diblokir'])
        .where('mulai', '<', endTs);

      const schedSnap = await tx.get(conflictQuery);
      for (const doc of schedSnap.docs) {
        if (resubmitBookingId && doc.id === resubmitBookingId) continue;
        const s = doc.data();
        const sMulai = (s.mulai as admin.firestore.Timestamp).toDate();
        const sSelesai = (s.selesai as admin.firestore.Timestamp).toDate();
        if (overlap(r, { mulai: sMulai, selesai: sSelesai })) {
          const title = String(s.judul ?? 'kegiatan lain');
          throw new HttpsError(
            'already-exists',
            `Waktu sudah terpakai oleh ${title}.`,
          );
        }
      }
    }

    const nowTs = admin.firestore.Timestamp.fromDate(now);

    if (resubmitRef && ranges.length === 1) {
      const r = ranges[0];
      const payload = {
        roomId,
        roomNama: String(room.nama ?? ''),
        judul,
        deskripsi,
        jumlahPeserta,
        kebutuhan,
        lampiranUrl,
        mulai: admin.firestore.Timestamp.fromDate(r.mulai),
        selesai: admin.firestore.Timestamp.fromDate(r.selesai),
        status: 'menunggu',
        catatanAdmin: null,
        flagBentrok: false,
        updatedAt: nowTs,
      };
      tx.update(resubmitRef, payload);
      tx.set(
        db.collection('schedule').doc(resubmitRef.id),
        buildSafeScheduleDoc(
          resubmitRef.id,
          { ...payload, unitNama },
          'menunggu',
        ),
      );
      bookingIds.push(resubmitRef.id);
      return;
    }

    for (const r of ranges) {
      const ref = db.collection('bookings').doc();
      const docData = {
        roomId,
        roomNama: String(room.nama ?? ''),
        userId: caller.uid,
        userNama: caller.nama,
        unitId: caller.unitId,
        unitNama,
        noHp: caller.noHp,
        judul,
        deskripsi,
        jumlahPeserta,
        kebutuhan,
        lampiranUrl,
        mulai: admin.firestore.Timestamp.fromDate(r.mulai),
        selesai: admin.firestore.Timestamp.fromDate(r.selesai),
        status: 'menunggu',
        catatanAdmin: null,
        diputuskanOleh: null,
        diputuskanPada: null,
        flagBentrok: false,
        grupUlang,
        createdAt: nowTs,
        updatedAt: nowTs,
      };
      tx.set(ref, docData);
      tx.set(
        db.collection('schedule').doc(ref.id),
        buildSafeScheduleDoc(ref.id, docData, 'menunggu'),
      );
      bookingIds.push(ref.id);
    }
  });

  return {
    bookingId: bookingIds[0],
    bookingIds,
    grupUlang,
  };
}

/**
 * F2 Core: keputusan admin (setujui / tolak / revisi) dalam transaksi Firestore atomik.
 * Menjamin bila dua admin menyetujui dua permohonan bentrok bersamaan, hanya SATU berhasil.
 */
export async function decideBookingCore(
  db: FirebaseFirestore.Firestore,
  caller: CallerProfile,
  data: DecideBookingInput,
  now: Date = new Date(),
): Promise<{ bookingId: string; status: string; conflictedPendingCount: number }> {
  const bookingId = String(data.bookingId ?? '').trim();
  const keputusan = data.keputusan;
  const catatan = String(data.catatan ?? '').trim();

  if (!bookingId) {
    throw new HttpsError('invalid-argument', 'ID permohonan wajib diisi.');
  }
  if (!['setujui', 'tolak', 'revisi'].includes(keputusan)) {
    throw new HttpsError('invalid-argument', 'Keputusan tidak valid.');
  }
  if ((keputusan === 'tolak' || keputusan === 'revisi') && !catatan) {
    throw new HttpsError(
      'invalid-argument',
      'Catatan alasan wajib diisi untuk keputusan tolak atau revisi.',
    );
  }

  let approvedBooking: {
    roomId: string;
    roomNama: string;
    judul: string;
    mulai: Date;
    selesai: Date;
  } | null = null;

  const nextStatus =
    keputusan === 'setujui'
      ? 'disetujui'
      : keputusan === 'tolak'
        ? 'ditolak'
        : 'revisi';

  await db.runTransaction(async (tx) => {
    const bookingRef = db.collection('bookings').doc(bookingId);
    const bookingSnap = await tx.get(bookingRef);
    if (!bookingSnap.exists) {
      throw new HttpsError('not-found', 'Permohonan tidak ditemukan.');
    }

    const booking = bookingSnap.data()!;
    const currentStatus = String(booking.status ?? '');
    if (currentStatus !== 'menunggu') {
      throw new HttpsError(
        'failed-precondition',
        `Permohonan berstatus "${currentStatus}" tidak dapat diproses lagi.`,
      );
    }

    const roomId = String(booking.roomId);
    const bMulai = (booking.mulai as admin.firestore.Timestamp).toDate();
    const bSelesai = (booking.selesai as admin.firestore.Timestamp).toDate();

    if (keputusan === 'setujui') {
      // Baca dan kunci query schedule di dalam transaksi atomik!
      const lockQuery = db
        .collection('schedule')
        .where('roomId', '==', roomId)
        .where('status', 'in', ['disetujui', 'diblokir'])
        .where('mulai', '<', booking.selesai);

      const lockSnap = await tx.get(lockQuery);
      for (const doc of lockSnap.docs) {
        if (doc.id === bookingId) continue;
        const s = doc.data();
        const sMulai = (s.mulai as admin.firestore.Timestamp).toDate();
        const sSelesai = (s.selesai as admin.firestore.Timestamp).toDate();
        if (overlap({ mulai: bMulai, selesai: bSelesai }, { mulai: sMulai, selesai: sSelesai })) {
          throw new HttpsError(
            'already-exists',
            `Gagal menyetujui: waktu sudah terpakai oleh ${String(s.judul ?? 'jadwal lain')}.`,
          );
        }
      }

      approvedBooking = {
        roomId,
        roomNama: String(booking.roomNama ?? ''),
        judul: String(booking.judul ?? ''),
        mulai: bMulai,
        selesai: bSelesai,
      };
    }

    const nowTs = admin.firestore.Timestamp.fromDate(now);
    tx.update(bookingRef, {
      status: nextStatus,
      catatanAdmin: catatan || null,
      diputuskanOleh: caller.uid,
      diputuskanPada: nowTs,
      flagBentrok: false,
      updatedAt: nowTs,
    });

    const schedRef = db.collection('schedule').doc(bookingId);
    if (keputusan === 'setujui') {
      tx.set(schedRef, buildSafeScheduleDoc(bookingId, booking, 'disetujui'));
    } else {
      tx.delete(schedRef);
    }

    const auditRef = db.collection('auditLogs').doc();
    tx.set(auditRef, {
      userId: caller.uid,
      aksi: `decide_${keputusan}`,
      objek: 'bookings',
      objekId: bookingId,
      sebelum: { status: currentStatus },
      sesudah: { status: nextStatus, catatanAdmin: catatan || null },
      waktu: nowTs,
    });
  });

  // R3: setelah disetujui, tandai flagBentrok=true pada booking menunggu lain yang beririsan
  let conflictedPendingCount = 0;
  if (approvedBooking) {
    const ab = approvedBooking as {
      roomId: string;
      roomNama: string;
      judul: string;
      mulai: Date;
      selesai: Date;
    };
    const pendingSnap = await db
      .collection('bookings')
      .where('roomId', '==', ab.roomId)
      .where('status', '==', 'menunggu')
      .where('mulai', '<', admin.firestore.Timestamp.fromDate(ab.selesai))
      .get();

    const batch = db.batch();
    const conflictedTitles: string[] = [];

    for (const doc of pendingSnap.docs) {
      if (doc.id === bookingId) continue;
      const p = doc.data();
      const pMulai = (p.mulai as admin.firestore.Timestamp).toDate();
      const pSelesai = (p.selesai as admin.firestore.Timestamp).toDate();
      if (overlap({ mulai: ab.mulai, selesai: ab.selesai }, { mulai: pMulai, selesai: pSelesai })) {
        batch.update(doc.ref, {
          flagBentrok: true,
          updatedAt: admin.firestore.Timestamp.fromDate(now),
        });
        conflictedPendingCount++;
        conflictedTitles.push(String(p.judul ?? 'Permohonan lain'));
      }
    }

    if (conflictedPendingCount > 0) {
      await batch.commit();
      await notifyAdmins(db, {
        judul: `${conflictedPendingCount} Permohonan Menunggu Bentrok`,
        isi: `Persetujuan "${ab.judul}" di ${ab.roomNama} menyebabkan bentrok pada: ${conflictedTitles.join(', ')}.`,
        bookingId,
      });
    }
  }

  return { bookingId, status: nextStatus, conflictedPendingCount };
}

/**
 * F3 Core: pembatalan permohonan (R6: pemohon hanya sebelum waktu mulai; admin bebas).
 */
export async function cancelBookingCore(
  db: FirebaseFirestore.Firestore,
  caller: CallerProfile,
  bookingId: string,
  now: Date = new Date(),
): Promise<{ bookingId: string; status: string }> {
  const ref = db.collection('bookings').doc(bookingId);
  const snap = await ref.get();
  if (!snap.exists) {
    throw new HttpsError('not-found', 'Permohonan tidak ditemukan.');
  }

  const booking = snap.data()!;
  const isAdmin = caller.role === 'admin' || caller.role === 'superadmin';
  const isOwner = booking.userId === caller.uid;

  if (!isOwner && !isAdmin) {
    throw new HttpsError(
      'permission-denied',
      'Anda tidak berhak membatalkan permohonan ini.',
    );
  }

  const status = String(booking.status ?? '');
  if (!['menunggu', 'revisi', 'disetujui'].includes(status)) {
    throw new HttpsError(
      'failed-precondition',
      `Permohonan berstatus "${status}" tidak dapat dibatalkan.`,
    );
  }

  const mulai = (booking.mulai as admin.firestore.Timestamp).toDate();
  if (!isAdmin && status === 'disetujui' && mulai.getTime() <= now.getTime()) {
    throw new HttpsError(
      'failed-precondition',
      'Pemohon hanya dapat membatalkan permohonan sebelum waktu mulai (Aturan R6).',
    );
  }

  const nowTs = admin.firestore.Timestamp.fromDate(now);
  const batch = db.batch();
  batch.update(ref, { status: 'dibatalkan', updatedAt: nowTs });
  batch.delete(db.collection('schedule').doc(bookingId));
  batch.set(db.collection('auditLogs').doc(), {
    userId: caller.uid,
    aksi: 'cancel_booking',
    objek: 'bookings',
    objekId: bookingId,
    sebelum: { status },
    sesudah: { status: 'dibatalkan' },
    waktu: nowTs,
  });
  await batch.commit();

  return { bookingId, status: 'dibatalkan' };
}

/**
 * F4 Core: "Selesaikan sekarang" saat kegiatan sedang berlangsung -> membuka sisa waktu (R5).
 */
export async function finishBookingNowCore(
  db: FirebaseFirestore.Firestore,
  caller: CallerProfile,
  bookingId: string,
  now: Date = new Date(),
): Promise<{ bookingId: string; status: string }> {
  const ref = db.collection('bookings').doc(bookingId);
  const snap = await ref.get();
  if (!snap.exists) {
    throw new HttpsError('not-found', 'Permohonan tidak ditemukan.');
  }

  const booking = snap.data()!;
  const isAdmin = caller.role === 'admin' || caller.role === 'superadmin';
  if (booking.userId !== caller.uid && !isAdmin) {
    throw new HttpsError(
      'permission-denied',
      'Anda tidak berhak menyelesaikan permohonan ini.',
    );
  }

  if (booking.status !== 'disetujui') {
    throw new HttpsError(
      'failed-precondition',
      'Hanya permohonan yang disetujui yang dapat diselesaikan lebih awal.',
    );
  }

  const mulai = (booking.mulai as admin.firestore.Timestamp).toDate();
  const selesai = (booking.selesai as admin.firestore.Timestamp).toDate();
  if (now.getTime() < mulai.getTime() || now.getTime() >= selesai.getTime()) {
    throw new HttpsError(
      'failed-precondition',
      'Tindakan ini hanya tersedia saat kegiatan sedang berlangsung.',
    );
  }

  const nowTs = admin.firestore.Timestamp.fromDate(now);
  const batch = db.batch();
  batch.update(ref, {
    selesai: nowTs,
    status: 'selesai',
    updatedAt: nowTs,
  });
  batch.set(
    db.collection('schedule').doc(bookingId),
    { selesai: nowTs },
    { merge: true },
  );
  batch.set(db.collection('auditLogs').doc(), {
    userId: caller.uid,
    aksi: 'finish_booking_now',
    objek: 'bookings',
    objekId: bookingId,
    sebelum: { status: 'disetujui', selesai: booking.selesai },
    sesudah: { status: 'selesai', selesai: nowTs },
    waktu: nowTs,
  });
  await batch.commit();

  return { bookingId, status: 'selesai' };
}

/**
 * F5 Core: blokir & buka blokir slot ruangan oleh admin/superadmin.
 */
export async function blockSlotCore(
  db: FirebaseFirestore.Firestore,
  caller: CallerProfile,
  data: BlockSlotInput,
  now: Date = new Date(),
): Promise<{ blockedId: string }> {
  const roomId = String(data.roomId ?? '').trim();
  const alasan = String(data.alasan ?? '').trim();
  const mulai = new Date(data.mulai);
  const selesai = new Date(data.selesai);

  if (!roomId || !alasan) {
    throw new HttpsError('invalid-argument', 'Ruangan dan alasan blokir wajib diisi.');
  }
  if (Number.isNaN(mulai.getTime()) || Number.isNaN(selesai.getTime()) || mulai >= selesai) {
    throw new HttpsError('invalid-argument', 'Rentang waktu blokir tidak valid.');
  }

  const roomSnap = await db.collection('rooms').doc(roomId).get();
  if (!roomSnap.exists) {
    throw new HttpsError('not-found', 'Ruangan tidak ditemukan.');
  }
  const roomNama = String(roomSnap.data()?.nama ?? '');

  const blockedRef = db.collection('blocked').doc();
  const nowTs = admin.firestore.Timestamp.fromDate(now);

  await db.runTransaction(async (tx) => {
    const endTs = admin.firestore.Timestamp.fromDate(selesai);
    const q = db
      .collection('schedule')
      .where('roomId', '==', roomId)
      .where('status', 'in', ['disetujui', 'diblokir'])
      .where('mulai', '<', endTs);

    const snap = await tx.get(q);
    for (const doc of snap.docs) {
      const s = doc.data();
      const sMulai = (s.mulai as admin.firestore.Timestamp).toDate();
      const sSelesai = (s.selesai as admin.firestore.Timestamp).toDate();
      if (overlap({ mulai, selesai }, { mulai: sMulai, selesai: sSelesai })) {
        throw new HttpsError(
          'already-exists',
          `Tidak dapat memblokir: beririsan dengan ${String(s.judul ?? 'jadwal disetujui')}.`,
        );
      }
    }

    const startTs = admin.firestore.Timestamp.fromDate(mulai);
    tx.set(blockedRef, {
      roomId,
      roomNama,
      mulai: startTs,
      selesai: endTs,
      alasan,
      dibuatOleh: caller.uid,
      createdAt: nowTs,
    });

    tx.set(db.collection('schedule').doc(`blocked_${blockedRef.id}`), {
      bookingId: `blocked_${blockedRef.id}`,
      roomId,
      roomNama,
      judul: `Diblokir: ${alasan}`,
      unitNama: 'Pengelola Ruangan',
      mulai: startTs,
      selesai: endTs,
      status: 'diblokir',
    });

    tx.set(db.collection('auditLogs').doc(), {
      userId: caller.uid,
      aksi: 'block_slot',
      objek: 'blocked',
      objekId: blockedRef.id,
      sebelum: null,
      sesudah: { roomId, mulai: startTs, selesai: endTs, alasan },
      waktu: nowTs,
    });
  });

  return { blockedId: blockedRef.id };
}

export async function unblockSlotCore(
  db: FirebaseFirestore.Firestore,
  caller: CallerProfile,
  blockedId: string,
  now: Date = new Date(),
): Promise<{ blockedId: string; removed: boolean }> {
  const ref = db.collection('blocked').doc(blockedId);
  const snap = await ref.get();
  if (!snap.exists) {
    throw new HttpsError('not-found', 'Data blokir tidak ditemukan.');
  }

  const batch = db.batch();
  batch.delete(ref);
  batch.delete(db.collection('schedule').doc(`blocked_${blockedId}`));
  batch.set(db.collection('auditLogs').doc(), {
    userId: caller.uid,
    aksi: 'unblock_slot',
    objek: 'blocked',
    objekId: blockedId,
    sebelum: snap.data(),
    sesudah: null,
    waktu: admin.firestore.Timestamp.fromDate(now),
  });
  await batch.commit();

  return { blockedId, removed: true };
}

// --- Ekspor Firebase Callable v2 ---

export const submitBooking = onCall<SubmitBookingInput>(async (request) => {
  const caller = await requireRole(request, ['pemohon', 'admin', 'superadmin']);
  return submitBookingCore(admin.firestore(), caller, request.data);
});

export const decideBooking = onCall<DecideBookingInput>(async (request) => {
  const caller = await requireRole(request, ['admin', 'superadmin']);
  return decideBookingCore(admin.firestore(), caller, request.data);
});

export const cancelBooking = onCall<{ bookingId: string }>(async (request) => {
  const caller = await requireRole(request, ['pemohon', 'admin', 'superadmin']);
  return cancelBookingCore(
    admin.firestore(),
    caller,
    String(request.data?.bookingId ?? ''),
  );
});

export const finishBookingNow = onCall<{ bookingId: string }>(async (request) => {
  const caller = await requireRole(request, ['pemohon', 'admin', 'superadmin']);
  return finishBookingNowCore(
    admin.firestore(),
    caller,
    String(request.data?.bookingId ?? ''),
  );
});

export const blockSlot = onCall<BlockSlotInput>(async (request) => {
  const caller = await requireRole(request, ['admin', 'superadmin']);
  return blockSlotCore(admin.firestore(), caller, request.data);
});

export const unblockSlot = onCall<{ blockedId: string }>(async (request) => {
  const caller = await requireRole(request, ['admin', 'superadmin']);
  return unblockSlotCore(
    admin.firestore(),
    caller,
    String(request.data?.blockedId ?? ''),
  );
});
