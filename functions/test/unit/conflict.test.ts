import assert from 'node:assert/strict';
import test from 'node:test';
import { overlap, validateBookingR4, coveredHolidayKeys } from '../../src/conflict';

test('R1/F9: overlap mendeteksi jadwal beririsan', () => {
  const a = {
    mulai: new Date('2026-12-10T02:00:00Z'), // 09:00 WIB
    selesai: new Date('2026-12-10T04:00:00Z'), // 11:00 WIB
  };
  const b = {
    mulai: new Date('2026-12-10T03:30:00Z'), // 10:30 WIB
    selesai: new Date('2026-12-10T05:00:00Z'), // 12:00 WIB
  };
  assert.equal(overlap(a, b), true);
});

test('R1/F9: jadwal selesai tepat saat jadwal lain mulai TIDAK bentrok', () => {
  const a = {
    mulai: new Date('2026-12-10T02:00:00Z'),
    selesai: new Date('2026-12-10T04:00:00Z'),
  };
  const b = {
    mulai: new Date('2026-12-10T04:00:00Z'),
    selesai: new Date('2026-12-10T06:00:00Z'),
  };
  assert.equal(overlap(a, b), false);
});

test('R1/F9: jadwal lintas hari beririsan terdeteksi', () => {
  const a = {
    mulai: new Date('2026-12-10T07:00:00Z'), // 14:00 WIB
    selesai: new Date('2026-12-11T03:00:00Z'), // 10:00 WIB besok
  };
  const b = {
    mulai: new Date('2026-12-11T02:00:00Z'), // 09:00 WIB besok
    selesai: new Date('2026-12-11T05:00:00Z'), // 12:00 WIB besok
  };
  assert.equal(overlap(a, b), true);
});

test('R4: menolak H-1 < 24 jam, di luar jam operasional, dan hari libur', () => {
  const now = new Date('2026-12-01T01:00:00Z'); // 08:00 WIB

  // Kurang dari 24 jam
  const tooSoon = validateBookingR4({
    mulai: new Date('2026-12-01T06:00:00Z'), // 13:00 WIB hari sama
    selesai: new Date('2026-12-01T08:00:00Z'), // 15:00 WIB
    jamBuka: '07:30',
    jamTutup: '16:00',
    minLeadHours: 24,
    maxDurasiJam: 12,
    maxAktifPerPemohon: 0,
    activeBookingsCount: 0,
    holidayNames: {},
    jumlahPeserta: 10,
    roomCapacity: 30,
    now,
  });
  assert.equal(tooSoon.valid, false);
  assert.match(tooSoon.message ?? '', /24 jam/);

  // Di luar jam operasional
  const afterClose = validateBookingR4({
    mulai: new Date('2026-12-03T07:00:00Z'), // 14:00 WIB
    selesai: new Date('2026-12-03T10:00:00Z'), // 17:00 WIB
    jamBuka: '07:30',
    jamTutup: '16:00',
    minLeadHours: 24,
    maxDurasiJam: 12,
    maxAktifPerPemohon: 0,
    activeBookingsCount: 0,
    holidayNames: {},
    jumlahPeserta: 10,
    roomCapacity: 30,
    now,
  });
  assert.equal(afterClose.valid, false);
  assert.match(afterClose.message ?? '', /jam operasional/);

  // Hari libur
  const onHoliday = validateBookingR4({
    mulai: new Date('2026-12-25T02:00:00Z'), // 09:00 WIB
    selesai: new Date('2026-12-25T04:00:00Z'), // 11:00 WIB
    jamBuka: '07:30',
    jamTutup: '16:00',
    minLeadHours: 24,
    maxDurasiJam: 12,
    maxAktifPerPemohon: 0,
    activeBookingsCount: 0,
    holidayNames: { '2026-12-25': 'Hari Raya Natal' },
    jumlahPeserta: 10,
    roomCapacity: 30,
    now,
  });
  assert.equal(onHoliday.valid, false);
  assert.match(onHoliday.message ?? '', /Hari Raya Natal/);

  // Valid
  const ok = validateBookingR4({
    mulai: new Date('2026-12-03T02:00:00Z'), // 09:00 WIB
    selesai: new Date('2026-12-03T04:00:00Z'), // 11:00 WIB
    jamBuka: '07:30',
    jamTutup: '16:00',
    minLeadHours: 24,
    maxDurasiJam: 12,
    maxAktifPerPemohon: 0,
    activeBookingsCount: 0,
    holidayNames: { '2026-12-25': 'Hari Raya Natal' },
    jumlahPeserta: 10,
    roomCapacity: 30,
    now,
  });
  assert.equal(ok.valid, true);
});

test('Mode bebas (minLeadHours = 0): pengajuan < 1 menit & durasi 30 detik diterima', () => {
  const now = new Date('2026-12-01T01:00:00Z');
  const startSoon = new Date(now.getTime() + 10 * 1000);
  const endSoon = new Date(startSoon.getTime() + 30 * 1000);

  const freeMode = validateBookingR4({
    mulai: startSoon,
    selesai: endSoon,
    jamBuka: '07:30',
    jamTutup: '16:00',
    minLeadHours: 0,
    maxDurasiJam: 0,
    maxAktifPerPemohon: 0,
    activeBookingsCount: 0,
    holidayNames: {},
    jumlahPeserta: 5,
    roomCapacity: 30,
    now,
  });
  assert.equal(freeMode.valid, true);
});

test('coveredHolidayKeys mencakup semua tanggal lintas hari dalam WIB', () => {
  const keys = coveredHolidayKeys(
    new Date('2026-12-01T02:00:00Z'), // 09:00 WIB
    new Date('2026-12-03T08:00:00Z'), // 15:00 WIB
  );
  assert.deepEqual(keys, ['2026-12-01', '2026-12-02', '2026-12-03']);
});
