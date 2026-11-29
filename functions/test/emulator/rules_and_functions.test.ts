import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test, { after, before, beforeEach } from 'node:test';
import * as admin from 'firebase-admin';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { ref as storageRef, uploadBytes } from 'firebase/storage';
import {
  cancelBookingCore,
  decideBookingCore,
  finishBookingNowCore,
  submitBookingCore,
} from '../../src/booking';
import { runMarkFinished } from '../../src/scheduler';
import { CallerProfile } from '../../src/auth_helper';

const PROJECT_ID = 'demo-jadwal-ruangan';
const ROOT_DIR = path.resolve(__dirname, '../../../..');

let testEnv: RulesTestEnvironment;
let adminDb: FirebaseFirestore.Firestore;

before(async () => {
  const firestoreRules = fs.readFileSync(
    path.join(ROOT_DIR, 'firestore.rules'),
    'utf8',
  );
  const storageRules = fs.readFileSync(
    path.join(ROOT_DIR, 'storage.rules'),
    'utf8',
  );

  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      host: '127.0.0.1',
      port: 8080,
      rules: firestoreRules,
    },
    storage: {
      host: '127.0.0.1',
      port: 9199,
      rules: storageRules,
    },
  });

  if (!admin.apps.length) {
    admin.initializeApp({ projectId: PROJECT_ID });
  }
  adminDb = admin.firestore();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.clearStorage();

  // Seed pengguna 4 peran + ruangan + settings dasar lewat Admin SDK
  await adminDb.collection('users').doc('uid_pemohon1').set({
    nip: '199001',
    nama: 'Pemohon Satu',
    noHp: '0812000001',
    unitId: 'unit_mutasi',
    role: 'pemohon',
    aktif: true,
    theme: 'sejuk',
    mode: 'terang',
  });
  await adminDb.collection('users').doc('uid_pemohon2').set({
    nip: '199002',
    nama: 'Pemohon Dua',
    noHp: '0812000002',
    unitId: 'unit_dwp',
    role: 'pemohon',
    aktif: true,
    theme: 'sejuk',
    mode: 'terang',
  });
  await adminDb.collection('users').doc('uid_admin1').set({
    nip: '198001',
    nama: 'Admin Satu',
    noHp: '0812000003',
    unitId: 'unit_umum',
    role: 'admin',
    aktif: true,
  });
  await adminDb.collection('users').doc('uid_admin2').set({
    nip: '198002',
    nama: 'Admin Dua',
    noHp: '0812000004',
    unitId: 'unit_umum',
    role: 'admin',
    aktif: true,
  });
  await adminDb.collection('users').doc('uid_super').set({
    nip: '197501',
    nama: 'Superadmin',
    noHp: '0812000005',
    unitId: 'unit_inka',
    role: 'superadmin',
    aktif: true,
  });
  await adminDb.collection('users').doc('uid_display').set({
    nip: 'tv01',
    nama: 'Layar TV Lobby',
    noHp: '',
    unitId: 'unit_umum',
    role: 'display',
    aktif: true,
  });

  await adminDb.collection('units').doc('unit_mutasi').set({ nama: 'Pokja Mutasi' });
  await adminDb.collection('units').doc('unit_dwp').set({ nama: 'DWP' });
  await adminDb.collection('rooms').doc('room_01').set({
    nama: 'Aula Majapahit',
    kode: 'AUL-01',
    lokasi: 'Gedung Utama Lt. 2',
    lantai: 2,
    kapasitas: 80,
    jamBuka: '07:30',
    jamTutup: '16:00',
    aktif: true,
    urutan: 1,
    namaLower: 'aula majapahit',
  });
  await adminDb.collection('settings').doc('app').set({
    minLeadHours: 24,
    maxDurasiJam: 12,
    maxAktifPerPemohon: 0,
    pengumumanTV: 'Selamat datang',
    tvJamAktif: { mulai: '07:00', akhir: '17:00' },
    tvBergulirDetik: 10,
  });
});

after(async () => {
  await testEnv?.cleanup();
});

// ======================== FIRESTORE SECURITY RULES ========================

test('Rules: pemohon tidak bisa baca booking orang lain dan tidak bisa menulis bookings langsung (R7)', async () => {
  await adminDb.collection('bookings').doc('bk_p2').set({
    userId: 'uid_pemohon2',
    roomId: 'room_01',
    judul: 'Rapat Rahasia DWP',
    status: 'menunggu',
  });
  await adminDb.collection('bookings').doc('bk_p1').set({
    userId: 'uid_pemohon1',
    roomId: 'room_01',
    judul: 'Rapat Mutasi',
    status: 'menunggu',
  });

  const pemohon1Db = testEnv.authenticatedContext('uid_pemohon1').firestore();

  // Boleh membaca miliknya sendiri
  await assertSucceeds(pemohon1Db.collection('bookings').doc('bk_p1').get());
  // Ditolak membaca milik orang lain
  await assertFails(pemohon1Db.collection('bookings').doc('bk_p2').get());
  // Ditolak menulis langsung ke bookings (Aturan R7)
  await assertFails(
    pemohon1Db.collection('bookings').doc('bk_hack').set({
      userId: 'uid_pemohon1',
      status: 'disetujui',
    }),
  );
  // Ditolak menaikkan role sendiri
  await assertFails(
    pemohon1Db.collection('users').doc('uid_pemohon1').update({
      role: 'superadmin',
    }),
  );
  // Boleh mengganti tema & mode sendiri
  await assertSucceeds(
    pemohon1Db.collection('users').doc('uid_pemohon1').update({
      theme: 'biru',
      mode: 'gelap',
    }),
  );
});

test('Rules: peran display hanya boleh membaca schedule/rooms/settings, ditolak pada bookings & user lain (R8)', async () => {
  await adminDb.collection('schedule').doc('s1').set({
    bookingId: 's1',
    roomId: 'room_01',
    roomNama: 'Aula Majapahit',
    judul: 'Rapat Pagi',
    unitNama: 'Pokja Mutasi',
    status: 'disetujui',
  });
  await adminDb.collection('bookings').doc('s1').set({
    userId: 'uid_pemohon1',
    noHp: '0812000001',
    status: 'disetujui',
  });

  const displayDb = testEnv.authenticatedContext('uid_display').firestore();

  await assertSucceeds(displayDb.collection('schedule').doc('s1').get());
  await assertSucceeds(displayDb.collection('rooms').doc('room_01').get());
  await assertSucceeds(displayDb.collection('settings').doc('app').get());
  await assertFails(displayDb.collection('bookings').doc('s1').get());
  await assertFails(displayDb.collection('users').doc('uid_pemohon1').get());
  await assertFails(displayDb.collection('schedule').doc('s1').delete());
});

test('Rules: hanya superadmin yang boleh menulis rooms', async () => {
  const pemohonDb = testEnv.authenticatedContext('uid_pemohon1').firestore();
  const adminRoleDb = testEnv.authenticatedContext('uid_admin1').firestore();
  const superDb = testEnv.authenticatedContext('uid_super').firestore();

  await assertFails(
    pemohonDb.collection('rooms').doc('room_01').update({ kapasitas: 999 }),
  );
  await assertFails(
    adminRoleDb.collection('rooms').doc('room_01').update({ kapasitas: 999 }),
  );
  await assertSucceeds(
    superDb.collection('rooms').doc('room_01').update({ kapasitas: 90 }),
  );
});

// ======================== CLOUD FUNCTIONS & TRANSAKSI ATOMIK ========================

test('Functions: submitBooking menolak bentrok & decideBooking atomik saat 2 admin menyetujui bersamaan', async () => {
  const now = new Date('2026-12-01T01:00:00Z'); // 08:00 WIB
  const startIso = '2026-12-05T02:00:00Z'; // 09:00 WIB
  const endIso = '2026-12-05T04:00:00Z'; // 11:00 WIB

  const pemohon1: CallerProfile = {
    uid: 'uid_pemohon1',
    nip: '199001',
    nama: 'Pemohon Satu',
    noHp: '0812000001',
    unitId: 'unit_mutasi',
    role: 'pemohon',
    aktif: true,
  };
  const pemohon2: CallerProfile = {
    uid: 'uid_pemohon2',
    nip: '199002',
    nama: 'Pemohon Dua',
    noHp: '0812000002',
    unitId: 'unit_dwp',
    role: 'pemohon',
    aktif: true,
  };
  const admin1: CallerProfile = {
    uid: 'uid_admin1',
    nip: '198001',
    nama: 'Admin Satu',
    noHp: '',
    unitId: 'unit_umum',
    role: 'admin',
    aktif: true,
  };
  const admin2: CallerProfile = {
    uid: 'uid_admin2',
    nip: '198002',
    nama: 'Admin Dua',
    noHp: '',
    unitId: 'unit_umum',
    role: 'admin',
    aktif: true,
  };

  // Dua pemohon mengajukan slot yang sama -> keduanya boleh masuk antrean 'menunggu' (R3)
  const b1 = await submitBookingCore(
    adminDb,
    pemohon1,
    {
      roomId: 'room_01',
      judul: 'Rapat Mutasi A',
      jumlahPeserta: 20,
      mulai: startIso,
      selesai: endIso,
    },
    now,
  );
  const b2 = await submitBookingCore(
    adminDb,
    pemohon2,
    {
      roomId: 'room_01',
      judul: 'Pertemuan DWP B',
      jumlahPeserta: 15,
      mulai: '2026-12-05T03:00:00Z', // 10:00 WIB (beririsan!)
      selesai: '2026-12-05T05:00:00Z', // 12:00 WIB
    },
    now,
  );
  // Permohonan ke-3 juga beririsan untuk uji flagBentrok
  const b3 = await submitBookingCore(
    adminDb,
    pemohon2,
    {
      roomId: 'room_01',
      judul: 'Koordinasi C',
      jumlahPeserta: 10,
      mulai: '2026-12-05T02:30:00Z',
      selesai: '2026-12-05T03:30:00Z',
    },
    now,
  );

  // Dua admin menyetujui b1 dan b2 secara BERSAMAAN (race condition test!)
  const [res1, res2] = await Promise.allSettled([
    decideBookingCore(
      adminDb,
      admin1,
      { bookingId: b1.bookingId, keputusan: 'setujui' },
      now,
    ),
    decideBookingCore(
      adminDb,
      admin2,
      { bookingId: b2.bookingId, keputusan: 'setujui' },
      now,
    ),
  ]);

  const fulfilled = [res1, res2].filter((r) => r.status === 'fulfilled');
  const rejected = [res1, res2].filter((r) => r.status === 'rejected');

  // TEPAT SATU transaksi berhasil, satunya lagi wajib abort!
  assert.equal(fulfilled.length, 1, 'Harus tepat satu persetujuan berhasil');
  assert.equal(rejected.length, 1, 'Persetujuan bentrok kedua wajib ditolak');

  // Permohonan ke-3 (menunggu yang bentrok) wajib ditandai flagBentrok = true (R3)
  const b3Snap = await adminDb.collection('bookings').doc(b3.bookingId).get();
  assert.equal(b3Snap.data()?.flagBentrok, true);

  // Pengajuan baru pada slot yang sudah disetujui wajib ditolak server (R2)
  await assert.rejects(
    submitBookingCore(
      adminDb,
      pemohon1,
      {
        roomId: 'room_01',
        judul: 'Rapat Bentrok Baru',
        jumlahPeserta: 10,
        mulai: '2026-12-05T03:00:00Z',
        selesai: '2026-12-05T04:00:00Z',
      },
      now,
    ),
    /Waktu sudah terpakai/,
  );
});

test('Functions: finishBookingNow (R5), cancelBooking (R6), dan markFinished (F8)', async () => {
  const pemohon: CallerProfile = {
    uid: 'uid_pemohon1',
    nip: '199001',
    nama: 'Pemohon Satu',
    noHp: '0812000001',
    unitId: 'unit_mutasi',
    role: 'pemohon',
    aktif: true,
  };

  // Seed booking disetujui 09:00–12:00 WIB
  const start = new Date('2026-12-05T02:00:00Z');
  const end = new Date('2026-12-05T05:00:00Z');
  await adminDb.collection('bookings').doc('bk_live').set({
    roomId: 'room_01',
    roomNama: 'Aula Majapahit',
    userId: 'uid_pemohon1',
    userNama: 'Pemohon Satu',
    unitId: 'unit_mutasi',
    unitNama: 'Pokja Mutasi',
    noHp: '0812000001',
    judul: 'Rapat Berjalan',
    mulai: admin.firestore.Timestamp.fromDate(start),
    selesai: admin.firestore.Timestamp.fromDate(end),
    status: 'disetujui',
  });
  await adminDb.collection('schedule').doc('bk_live').set({
    bookingId: 'bk_live',
    roomId: 'room_01',
    roomNama: 'Aula Majapahit',
    judul: 'Rapat Berjalan',
    unitNama: 'Pokja Mutasi',
    mulai: admin.firestore.Timestamp.fromDate(start),
    selesai: admin.firestore.Timestamp.fromDate(end),
    status: 'disetujui',
  });

  // R6: saat pukul 10:00 WIB (sudah mulai), pemohon ditolak membatalkan
  const at10Wib = new Date('2026-12-05T03:00:00Z');
  await assert.rejects(
    cancelBookingCore(adminDb, pemohon, 'bk_live', at10Wib),
    /sebelum waktu mulai/,
  );

  // R5: pemohon menekan "Selesaikan sekarang" pukul 10:00 WIB -> status 'selesai' & sisa waktu terbuka
  const fin = await finishBookingNowCore(adminDb, pemohon, 'bk_live', at10Wib);
  assert.equal(fin.status, 'selesai');
  const schedAfter = await adminDb.collection('schedule').doc('bk_live').get();
  assert.equal(
    (schedAfter.data()?.selesai as admin.firestore.Timestamp).toDate().getTime(),
    at10Wib.getTime(),
  );

  // F8: markFinished menandai booking lampau menjadi 'selesai' & membersihkan schedule >7 hari
  const tenDaysAgoStart = new Date('2026-11-20T02:00:00Z');
  const tenDaysAgoEnd = new Date('2026-11-20T04:00:00Z');
  await adminDb.collection('bookings').doc('bk_past').set({
    roomId: 'room_01',
    userId: 'uid_pemohon1',
    judul: 'Rapat Lampau',
    mulai: admin.firestore.Timestamp.fromDate(tenDaysAgoStart),
    selesai: admin.firestore.Timestamp.fromDate(tenDaysAgoEnd),
    status: 'disetujui',
  });
  await adminDb.collection('schedule').doc('bk_past').set({
    bookingId: 'bk_past',
    roomId: 'room_01',
    judul: 'Rapat Lampau',
    mulai: admin.firestore.Timestamp.fromDate(tenDaysAgoStart),
    selesai: admin.firestore.Timestamp.fromDate(tenDaysAgoEnd),
    status: 'disetujui',
  });

  const mf = await runMarkFinished(adminDb, new Date('2026-12-05T06:00:00Z'));
  assert.equal(mf.finishedCount, 1);
  assert.equal(mf.cleanedScheduleCount, 1);

  const pastBooking = await adminDb.collection('bookings').doc('bk_past').get();
  assert.equal(pastBooking.data()?.status, 'selesai');
  const pastSched = await adminDb.collection('schedule').doc('bk_past').get();
  assert.equal(pastSched.exists, false);
});

// ======================== STORAGE SECURITY RULES ========================

test('Storage Rules: hanya superadmin unggah foto ruangan; pemohon hanya unggah lampiran miliknya', async () => {
  const pemohonStorage = testEnv
    .authenticatedContext('uid_pemohon1', { role: 'pemohon' })
    .storage();
  const superStorage = testEnv
    .authenticatedContext('uid_super', { role: 'superadmin' })
    .storage();

  const imgBytes = new Uint8Array([0xff, 0xd8, 0xff, 0xe0]);
  const pdfBytes = new Uint8Array([0x25, 0x50, 0x44, 0x46]);

  // Pemohon ditolak unggah foto ruangan
  await assertFails(
    uploadBytes(storageRef(pemohonStorage, 'rooms/room_01/foto.jpg'), imgBytes, {
      contentType: 'image/jpeg',
    }),
  );

  // Superadmin diizinkan unggah foto ruangan image/*
  await assertSucceeds(
    uploadBytes(storageRef(superStorage, 'rooms/room_01/foto.jpg'), imgBytes, {
      contentType: 'image/jpeg',
    }),
  );

  // Pemohon diizinkan unggah PDF ke folder lampiran miliknya sendiri
  await assertSucceeds(
    uploadBytes(
      storageRef(pemohonStorage, 'lampiran/uid_pemohon1/surat.pdf'),
      pdfBytes,
      { contentType: 'application/pdf' },
    ),
  );

  // Pemohon ditolak unggah ke folder lampiran orang lain
  await assertFails(
    uploadBytes(
      storageRef(pemohonStorage, 'lampiran/uid_pemohon2/surat.pdf'),
      pdfBytes,
      { contentType: 'application/pdf' },
    ),
  );
});
