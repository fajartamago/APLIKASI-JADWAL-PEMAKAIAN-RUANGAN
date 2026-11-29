# Aplikasi Jadwal Pemakaian Ruangan — Kantor Regional II BKN Surabaya

Aplikasi manajemen peminjaman dan jadwal ruangan rapat (Android, iOS, Web + Layar TV Front Office `/papan`) berbasis **Flutter (Material 3)** dan **Firebase** (Authentication, Cloud Firestore, Cloud Storage, Cloud Functions v2 `asia-southeast2`, FCM, Hosting, App Check).

## Fitur Utama
- **Autentikasi NIP**: Login memakai NIP (dikonversi otomatis menjadi `<nip>@kanreg2.bkn.local`), akun dikelola oleh Superadmin.
- **4 Peran**: `pemohon`, `admin` (penyetuju), `superadmin` (pranata komputer), `display` (khusus layar TV `/papan`).
- **Katalog & Kalender Ruangan**: Grid responsif terpaging 12 kartu/halaman, pencarian awalan nama/kode, filter kapasitas/lantai/fasilitas/tersedia sekarang, detail galeri foto, strip 14 hari, kalender Bulan/Minggu/Hari/Agenda.
- **Anti-Bentrok Atomik (R1–R8)**:
  - Pengecekan bentrok langsung di klien (debounce 400 ms) + transaksi atomik server (`decideBooking`, `submitBooking`) agar 2 admin tidak dapat menyetujui 2 jadwal beririsan bersamaan.
  - Validasi R4 (H-1 / `minLeadHours`, jam operasional WIB, hari libur, durasi maksimal, kapasitas).
  - Status ketersediaan dihitung realtime dari jam WIB; aksi **"Selesaikan sekarang"** langsung membuka sisa waktu.
  - Scheduler `markFinished` setiap 5 menit (WIB) menandai kegiatan lampau menjadi `selesai` dan membersihkan cermin `schedule` > 7 hari.
- **Persetujuan & Notifikasi**: Antrean master-detail, penanda `Bentrok`, mini timeline ruangan, tombol Telepon/WhatsApp/Lampiran, notifikasi aplikasi + FCM.
- **Layar TV Front Office (`/papan`)**: Mode kios 16:9, Wakelock, jam digital WIB realtime, gulir otomatis, layar standby gelap di luar jam aktif, kepatuhan privasi R8 (tanpa kontak/lampiran/kebutuhan), dan parameter URL `?tema=sejuk&mode=terang`.
- **Rekap & Ekspor**: Filter periode/ruangan/unit, statistik per ruangan & per unit, ekspor Excel (`.xlsx` 3 sheet), ekspor PDF, dan cetak **Surat Bukti Pemakaian Ruangan**.
- **Tema & Tampilan**: Tema bawaan **Teal Sejuk (`#0E7C86`)** + 4 palet lain (`Biru Instansi`, `Hijau Zamrud`, `Ungu Senja`, `Oranye Hangat`) × mode Terang/Gelap/Sistem (10 kombinasi).

## Menjalankan Secara Lokal (Firebase Emulators)

1. Jalankan emulator & isi data contoh fiktif (4 peran, 30 ruangan, fasilitas, unit, hari libur):
   ```bash
   firebase emulators:start --project demo-jadwal-ruangan --import=./emu --export-on-exit
   ```
   Di terminal lain:
   ```bash
   cd functions
   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 \
   FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
   GCLOUD_PROJECT=demo-jadwal-ruangan \
   npm run seed
   ```
2. Jalankan aplikasi Flutter:
   ```bash
   flutter run -d chrome --dart-define=USE_EMULATORS=true
   ```

### Akun Contoh (Hasil `npm run seed`, Data Fiktif)
| Peran | NIP / ID Akun | Kata Sandi |
| :--- | :--- | :--- |
| Superadmin | `198001012005011001` | `Password123!` |
| Admin / Penyetuju | `198202022006042002` | `Password123!` |
| Pemohon 1 | `199003032015031003` | `Password123!` |
| Pemohon 2 | `199204042018012004` | `Password123!` |
| Layar TV (`/papan`) | `tvfrontoffice` | `DisplayTV123!` |

## Menjalankan Pengujian
```bash
# Analisis & unit/widget/responsive test Flutter
flutter analyze && flutter test

# Unit test Cloud Functions
cd functions && npm test

# Integration test Firestore Rules, Storage Rules & transaksi atomik di Emulator
cd functions && npm run test:emu
```

## Menghubungkan & Rilis ke Proyek Firebase Produksi
1. Login Firebase CLI dan pilih proyek Anda (paket Blaze diperlukan untuk Cloud Functions):
   ```bash
   firebase login
   firebase use <PROJECT_ID_ANDA>
   ```
2. Hasilkan `lib/firebase_options.dart`, `google-services.json`, dan `GoogleService-Info.plist`:
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure --project=<PROJECT_ID_ANDA>
   ```
3. Build web & deploy:
   ```bash
   flutter build web --release
   firebase deploy --only firestore:rules,firestore:indexes,storage
   firebase deploy --only functions
   firebase deploy --only hosting
   ```
4. Build Android rilis:
   ```bash
   flutter build apk --release
   flutter build appbundle --release
   ```
