/**
 * Skrip seed data contoh untuk Emulator maupun inisialisasi awal produksi.
 * Menggunakan DATA CONTOH FIKTIF (bukan data pegawai nyata).
 *
 * Cara jalan di Emulator:
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 \
 *   FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
 *   GCLOUD_PROJECT=demo-jadwal-ruangan \
 *   npm run seed
 *
 * Cara jalan di Produksi (memakai GOOGLE_APPLICATION_CREDENTIALS):
 *   GOOGLE_APPLICATION_CREDENTIALS=/path/to/key.json npm run seed
 */
import * as admin from 'firebase-admin';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { nipToEmail, UserRole } from '../src/auth_helper';

const projectId =
  process.env.GCLOUD_PROJECT ||
  process.env.FIREBASE_PROJECT_ID ||
  'demo-jadwal-ruangan';

if (!admin.apps.length) {
  admin.initializeApp({ projectId });
}

const auth = admin.auth();
const db = admin.firestore();

interface SeedUser {
  nip: string;
  nama: string;
  noHp: string;
  unitId: string;
  role: UserRole;
  password: string;
}

const UNITS = [
  { id: 'unit_umum', nama: 'Subbagian Umum' },
  { id: 'unit_kepeg', nama: 'Pokja Pengangkatan & Kepangkatan' },
  { id: 'unit_mutasi', nama: 'Pokja Mutasi & Status Kepegawaian' },
  { id: 'unit_pensiun', nama: 'Pokja Pensiun' },
  { id: 'unit_inka', nama: 'Pokja Informasi Kepegawaian' },
  { id: 'unit_pdsk', nama: 'Pokja Pengembangan & Supervisi' },
  { id: 'unit_dwp', nama: 'Dharma Wanita Persatuan (DWP)' },
  { id: 'unit_korpri', nama: 'Korpri Kanreg II' },
];

const FACILITIES = [
  { id: 'fac_ac', nama: 'AC Sentral', ikon: 'ac' },
  { id: 'fac_wifi', nama: 'Wi-Fi Instansi', ikon: 'wifi' },
  { id: 'fac_proyektor', nama: 'Proyektor LCD', ikon: 'proyektor' },
  { id: 'fac_sound', nama: 'Sound System & Mic', ikon: 'sound' },
  { id: 'fac_tv', nama: 'Smart TV / Video Conf', ikon: 'tv' },
  { id: 'fac_papan', nama: 'Papan Tulis', ikon: 'papan' },
  { id: 'fac_podium', nama: 'Podium & Mimbar', ikon: 'podium' },
  { id: 'fac_kamera', nama: 'Kamera Konferensi', ikon: 'kamera' },
];

// Data akun contoh fiktif untuk pengujian 4 peran (R0).
const SEED_USERS: SeedUser[] = [
  {
    nip: '198001012005011001',
    nama: 'Superadmin Contoh (Pranata Komputer)',
    noHp: '081200000001',
    unitId: 'unit_inka',
    role: 'superadmin',
    password: 'Password123!',
  },
  {
    nip: '198202022006042002',
    nama: 'Admin Penyetuju Contoh (Kasubbag Umum)',
    noHp: '081200000002',
    unitId: 'unit_umum',
    role: 'admin',
    password: 'Password123!',
  },
  {
    nip: '199003032015031003',
    nama: 'Pemohon Contoh Satu (Pokja Mutasi)',
    noHp: '081200000003',
    unitId: 'unit_mutasi',
    role: 'pemohon',
    password: 'Password123!',
  },
  {
    nip: '199204042018012004',
    nama: 'Pemohon Contoh Dua (Pengurus DWP)',
    noHp: '081200000004',
    unitId: 'unit_dwp',
    role: 'pemohon',
    password: 'Password123!',
  },
  {
    nip: 'tvfrontoffice',
    nama: 'Layar TV Front Office',
    noHp: '',
    unitId: 'unit_umum',
    role: 'display',
    password: 'DisplayTV123!',
  },
];

// 30 ruangan contoh untuk menguji paging 12 kartu/halaman & pencarian awalan (FASE 3).
function buildSeedRooms() {
  const names = [
    ['Aula Majapahit', 'AUL-01', 'Gedung Utama', 2, 120],
    ['Aula Airlangga', 'AUL-02', 'Gedung Utama', 3, 100],
    ['Ruang Rapat Brawijaya', 'RR-01', 'Gedung Utama', 1, 30],
    ['Ruang Rapat Ken Arok', 'RR-02', 'Gedung Utama', 1, 24],
    ['Ruang Rapat Hayam Wuruk', 'RR-03', 'Gedung Utama', 2, 40],
    ['Ruang Rapat Gajah Mada', 'RR-04', 'Gedung Utama', 2, 35],
    ['Ruang Rapat Raden Wijaya', 'RR-05', 'Gedung Utama', 2, 20],
    ['Ruang Rapat Tribhuwana', 'RR-06', 'Gedung Utama', 3, 25],
    ['Ruang Rapat Singasari', 'RR-07', 'Gedung Utama', 3, 18],
    ['Ruang Rapat Kahuripan', 'RR-08', 'Gedung Pelayanan', 1, 16],
    ['Ruang Rapat Daha', 'RR-09', 'Gedung Pelayanan', 1, 20],
    ['Ruang Rapat Jenggala', 'RR-10', 'Gedung Pelayanan', 2, 22],
    ['Ruang Rapat Trowulan', 'RR-11', 'Gedung Pelayanan', 2, 28],
    ['Ruang Rapat Penanggungan', 'RR-12', 'Gedung Pelayanan', 3, 30],
    ['Ruang Diskusi Bromo', 'RD-01', 'Gedung Layanan', 1, 12],
    ['Ruang Diskusi Semeru', 'RD-02', 'Gedung Layanan', 1, 10],
    ['Ruang Diskusi Arjuno', 'RD-03', 'Gedung Layanan', 2, 12],
    ['Ruang Diskusi Welirang', 'RD-04', 'Gedung Layanan', 2, 14],
    ['Ruang Diskusi Kelud', 'RD-05', 'Gedung Layanan', 2, 10],
    ['Ruang Diskusi Ijen', 'RD-06', 'Gedung Layanan', 3, 12],
    ['Ruang CAT Nusantara 1', 'CAT-01', 'Gedung CAT', 1, 80],
    ['Ruang CAT Nusantara 2', 'CAT-02', 'Gedung CAT', 2, 80],
    ['Ruang Video Conference 1', 'VC-01', 'Gedung Utama', 2, 16],
    ['Ruang Video Conference 2', 'VC-02', 'Gedung Utama', 3, 16],
    ['Ruang Konsultasi Kepegawaian A', 'RK-01', 'Gedung Pelayanan', 1, 8],
    ['Ruang Konsultasi Kepegawaian B', 'RK-02', 'Gedung Pelayanan', 1, 8],
    ['Ruang Sekretariat DWP', 'DWP-01', 'Gedung Penunjang', 1, 20],
    ['Ruang Sekretariat Korpri', 'KRP-01', 'Gedung Penunjang', 1, 20],
    ['Ruang Pelatihan Digital 1', 'PLT-01', 'Gedung Penunjang', 2, 36],
    ['Ruang Pelatihan Digital 2', 'PLT-02', 'Gedung Penunjang', 2, 36],
  ] as const;

  const allFacIds = FACILITIES.map((f) => f.id);
  return names.map((item, idx) => {
    const [nama, kode, lokasi, lantai, kapasitas] = item;
    const facSubset = allFacIds.slice(0, 3 + (idx % 5));
    return {
      id: `room_${String(idx + 1).padStart(2, '0')}`,
      nama,
      kode,
      lokasi: `${lokasi}, Lantai ${lantai}`,
      lantai,
      kapasitas,
      deskripsi: `${nama} berlokasi di ${lokasi} Lantai ${lantai} dengan kapasitas hingga ${kapasitas} peserta. Cocok untuk rapat koordinasi, sosialisasi, dan pembinaan kepegawaian.`,
      aturan:
        '1. Mohon menjaga kebersihan dan merapikan meja/kursi setelah kegiatan.\n2. Matikan proyektor, lampu, dan AC saat selesai.\n3. Ajukan pembatalan atau tekan "Selesaikan sekarang" jika kegiatan usai lebih awal.',
      fasilitasIds: facSubset,
      fotoUrls: [],
      jamBuka: '07:30',
      jamTutup: '16:00',
      aktif: true,
      urutan: idx + 1,
      namaLower: nama.toLowerCase(),
    };
  });
}

async function upsertUser(u: SeedUser): Promise<string> {
  const email = nipToEmail(u.nip);
  let uid: string;
  try {
    const existing = await auth.getUserByEmail(email);
    uid = existing.uid;
    await auth.updateUser(uid, {
      displayName: u.nama,
      password: u.password,
      disabled: false,
    });
  } catch {
    const created = await auth.createUser({
      email,
      password: u.password,
      displayName: u.nama,
      disabled: false,
    });
    uid = created.uid;
  }

  await auth.setCustomUserClaims(uid, { role: u.role });

  await db.collection('users').doc(uid).set(
    {
      nip: u.nip,
      nama: u.nama,
      noHp: u.noHp,
      unitId: u.unitId,
      role: u.role,
      aktif: true,
      theme: 'sejuk',
      mode: 'terang',
      fcmTokens: [],
      createdAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );

  return uid;
}

async function main() {
  console.log(`Menjalankan seed ke proyek: ${projectId}`);

  // 1. Units
  for (const unit of UNITS) {
    await db.collection('units').doc(unit.id).set({ nama: unit.nama });
  }
  console.log(`✔ ${UNITS.length} unit kerja ditulis.`);

  // 2. Facilities
  for (const fac of FACILITIES) {
    await db
      .collection('facilities')
      .doc(fac.id)
      .set({ nama: fac.nama, ikon: fac.ikon });
  }
  console.log(`✔ ${FACILITIES.length} fasilitas ditulis.`);

  // 3. Settings
  await db.collection('settings').doc('app').set(
    {
      minLeadHours: 0,
      maxDurasiJam: 0,
      maxAktifPerPemohon: 0,
      pengumumanTV:
        'Ruangan yang sudah selesai dipakai otomatis tersedia kembali. Ajukan peminjaman melalui aplikasi Jadwal Ruangan.',
      tvJamAktif: { mulai: '07:00', akhir: '17:00' },
      tvBergulirDetik: 10,
      tvTheme: 'biru',
      tvMode: 'terang',
    },
    { merge: true },
  );
  console.log('✔ settings/app ditulis.');

  // 4. Holidays contoh
  const holidays = [
    { id: '2026-12-25', nama: 'Hari Raya Natal' },
    { id: '2027-01-01', nama: 'Tahun Baru 2027 Masehi' },
    { id: '2027-08-17', nama: 'Hari Kemerdekaan RI' },
  ];
  for (const h of holidays) {
    await db.collection('holidays').doc(h.id).set({ nama: h.nama });
  }
  console.log(`✔ ${holidays.length} hari libur contoh ditulis.`);

  // 5. Users contoh (4 peran)
  const uids: Record<string, string> = {};
  const adminUids: string[] = [];
  for (const u of SEED_USERS) {
    const uid = await upsertUser(u);
    uids[u.role + '_' + u.nip] = uid;
    if (u.role === 'admin' || u.role === 'superadmin') {
      adminUids.push(uid);
    }
    console.log(`✔ Akun ${u.role.padEnd(10)} | NIP: ${u.nip} | Pass: ${u.password}`);
  }
  await db.collection('settings').doc('app').set({ adminUids }, { merge: true });

  // 6. 30 Ruangan
  const rooms = buildSeedRooms();
  const batch = db.batch();
  for (const room of rooms) {
    const { id, ...rest } = room;
    batch.set(db.collection('rooms').doc(id), rest, { merge: true });
  }
  await batch.commit();
  console.log(`✔ ${rooms.length} ruangan contoh ditulis.`);

  // 7. Contoh jadwal hari ini (3 sedang berlangsung + 3 selanjutnya) agar TV /papan langsung hidup
  const now = new Date();
  const wibMs = now.getTime() + 7 * 3600 * 1000;
  const wibDate = new Date(wibMs);
  const wibDayStartUtcMs =
    Date.UTC(wibDate.getUTCFullYear(), wibDate.getUTCMonth(), wibDate.getUTCDate(), 0, 0, 0) -
    7 * 3600 * 1000;
  const wibDayEndUtcMs = wibDayStartUtcMs + 23 * 3600 * 1000 + 50 * 60 * 1000;
  const clampToday = (ms: number) =>
    new Date(Math.min(wibDayEndUtcMs, Math.max(wibDayStartUtcMs, ms)));
  const roundTo5Min = (ms: number) => Math.floor(ms / (5 * 60 * 1000)) * (5 * 60 * 1000);
  const baseMs = roundTo5Min(now.getTime());

  const pemohonUid = uids['pemohon_199003032015031003'];
  const adminUid = uids['admin_198202022006042002'];

  const sampleBookings = [
    {
      id: 'seed_booking_01',
      roomId: 'room_01',
      roomNama: 'Aula Majapahit',
      userId: pemohonUid,
      userNama: 'Pemohon Contoh Satu (Pokja Mutasi)',
      unitId: 'unit_mutasi',
      unitNama: 'Pokja Mutasi & Status Kepegawaian',
      noHp: '081200000003',
      judul: 'Rapat Koordinasi Pokja Mutasi',
      deskripsi: 'Pembahasan percepatan pertimbangan teknis mutasi antar instansi.',
      jumlahPeserta: 45,
      kebutuhan: ['Proyektor', 'Sound System'],
      lampiranUrl: null,
      mulai: Timestamp.fromDate(clampToday(baseMs - 95 * 60 * 1000)),
      selesai: Timestamp.fromDate(clampToday(baseMs + 70 * 60 * 1000)),
      status: 'disetujui',
      catatanAdmin: 'Disetujui sesuai jadwal.',
      diputuskanOleh: adminUid,
      diputuskanPada: FieldValue.serverTimestamp(),
      flagBentrok: false,
      grupUlang: null,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    {
      id: 'seed_booking_02',
      roomId: 'room_03',
      roomNama: 'Ruang Rapat Brawijaya',
      userId: pemohonUid,
      userNama: 'Pemohon Contoh Satu (Pokja Mutasi)',
      unitId: 'unit_dwp',
      unitNama: 'Dharma Wanita Persatuan (DWP)',
      noHp: '081200000003',
      judul: 'Rapat Pengurus DWP',
      deskripsi: 'Koordinasi program kerja rutin Dharma Wanita Persatuan.',
      jumlahPeserta: 20,
      kebutuhan: ['Proyektor'],
      lampiranUrl: null,
      mulai: Timestamp.fromDate(clampToday(baseMs - 50 * 60 * 1000)),
      selesai: Timestamp.fromDate(clampToday(baseMs + 40 * 60 * 1000)),
      status: 'disetujui',
      catatanAdmin: 'Disetujui.',
      diputuskanOleh: adminUid,
      diputuskanPada: FieldValue.serverTimestamp(),
      flagBentrok: false,
      grupUlang: null,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    {
      id: 'seed_booking_03',
      roomId: 'room_04',
      roomNama: 'Ruang Rapat Ken Arok',
      userId: pemohonUid,
      userNama: 'Pemohon Contoh Satu (Pokja Mutasi)',
      unitId: 'unit_umum',
      unitNama: 'Subbagian Umum',
      noHp: '081200000003',
      judul: 'Pembahasan Anggaran Subbag Umum',
      deskripsi: 'Evaluasi realisasi anggaran dan rencana operasional bulanan.',
      jumlahPeserta: 18,
      kebutuhan: ['Proyektor'],
      lampiranUrl: null,
      mulai: Timestamp.fromDate(clampToday(baseMs - 20 * 60 * 1000)),
      selesai: Timestamp.fromDate(clampToday(baseMs + 70 * 60 * 1000)),
      status: 'disetujui',
      catatanAdmin: 'Disetujui.',
      diputuskanOleh: adminUid,
      diputuskanPada: FieldValue.serverTimestamp(),
      flagBentrok: false,
      grupUlang: null,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    {
      id: 'seed_booking_04',
      roomId: 'room_04',
      roomNama: 'Ruang Rapat Ken Arok',
      userId: pemohonUid,
      userNama: 'Pemohon Contoh Satu (Pokja Mutasi)',
      unitId: 'unit_korpri',
      unitNama: 'Korpri Kanreg II',
      noHp: '081200000003',
      judul: 'Sosialisasi Korpri',
      deskripsi: 'Sosialisasi program kesejahteraan anggota Korpri.',
      jumlahPeserta: 22,
      kebutuhan: ['Proyektor'],
      lampiranUrl: null,
      mulai: Timestamp.fromDate(clampToday(baseMs + 95 * 60 * 1000)),
      selesai: Timestamp.fromDate(clampToday(baseMs + 150 * 60 * 1000)),
      status: 'disetujui',
      catatanAdmin: 'Disetujui.',
      diputuskanOleh: adminUid,
      diputuskanPada: FieldValue.serverTimestamp(),
      flagBentrok: false,
      grupUlang: null,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    {
      id: 'seed_booking_05',
      roomId: 'room_01',
      roomNama: 'Aula Majapahit',
      userId: pemohonUid,
      userNama: 'Pemohon Contoh Satu (Pokja Mutasi)',
      unitId: 'unit_umum',
      unitNama: 'Subbagian Umum',
      noHp: '081200000003',
      judul: 'Pelatihan Kearsipan',
      deskripsi: 'Pelatihan tata kelola arsip dinamis elektronik.',
      jumlahPeserta: 50,
      kebutuhan: ['Proyektor', 'Sound System'],
      lampiranUrl: null,
      mulai: Timestamp.fromDate(clampToday(baseMs + 150 * 60 * 1000)),
      selesai: Timestamp.fromDate(clampToday(baseMs + 210 * 60 * 1000)),
      status: 'disetujui',
      catatanAdmin: 'Disetujui.',
      diputuskanOleh: adminUid,
      diputuskanPada: FieldValue.serverTimestamp(),
      flagBentrok: false,
      grupUlang: null,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    {
      id: 'seed_booking_06',
      roomId: 'room_27',
      roomNama: 'Ruang Sekretariat DWP',
      userId: pemohonUid,
      userNama: 'Pemohon Contoh Satu (Pokja Mutasi)',
      unitId: 'unit_dwp',
      unitNama: 'Dharma Wanita Persatuan (DWP)',
      noHp: '081200000003',
      judul: 'Pertemuan Rutin DWP',
      deskripsi: 'Pertemuan bulanan anggota Dharma Wanita Persatuan.',
      jumlahPeserta: 18,
      kebutuhan: [],
      lampiranUrl: null,
      mulai: Timestamp.fromDate(clampToday(baseMs + 210 * 60 * 1000)),
      selesai: Timestamp.fromDate(clampToday(baseMs + 270 * 60 * 1000)),
      status: 'disetujui',
      catatanAdmin: 'Disetujui.',
      diputuskanOleh: adminUid,
      diputuskanPada: FieldValue.serverTimestamp(),
      flagBentrok: false,
      grupUlang: null,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
  ];

  for (const b of sampleBookings) {
    const { id, ...doc } = b;
    await db.collection('bookings').doc(id).set(doc, { merge: true });
    await db.collection('schedule').doc(id).set(
      {
        bookingId: id,
        roomId: b.roomId,
        roomNama: b.roomNama,
        judul: b.judul,
        unitNama: b.unitNama,
        mulai: b.mulai,
        selesai: b.selesai,
        status: b.status,
      },
      { merge: true },
    );
  }
  console.log(`✔ ${sampleBookings.length} contoh jadwal & booking ditulis.`);
  console.log('Seed selesai.');
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error('Seed gagal:', err);
    process.exit(1);
  });
