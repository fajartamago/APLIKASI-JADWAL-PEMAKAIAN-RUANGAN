export interface TimeRange {
  mulai: Date;
  selesai: Date;
}

export interface R4ValidationInput {
  mulai: Date;
  selesai: Date;
  jamBuka: string;
  jamTutup: string;
  minLeadHours: number;
  maxDurasiJam: number;
  maxAktifPerPemohon: number;
  activeBookingsCount: number;
  holidayNames: Record<string, string>;
  jumlahPeserta: number;
  roomCapacity: number;
  now?: Date;
  bypassLeadTime?: boolean;
}

export interface R4ValidationResult {
  valid: boolean;
  message?: string;
}

const WIB_OFFSET_MS = 7 * 60 * 60 * 1000;

/**
 * Aturan R1 & F9:
 * Dua jadwal beririsan bila `mulaiA < selesaiB && selesaiA > mulaiB`.
 * Jadwal yang selesai tepat saat jadwal lain mulai TIDAK bentrok.
 */
export function overlap(a: TimeRange, b: TimeRange): boolean {
  return (
    a.mulai.getTime() < b.selesai.getTime() &&
    a.selesai.getTime() > b.mulai.getTime()
  );
}

export function toWibDate(d: Date): Date {
  return new Date(d.getTime() + WIB_OFFSET_MS);
}

export function parseMinutesOfDay(hhmm: string): number {
  const normalized = hhmm.trim().replace('.', ':');
  const parts = normalized.split(':');
  if (parts.length !== 2) {
    throw new Error(`Format jam tidak valid: ${hhmm}`);
  }
  const h = Number(parts[0]);
  const m = Number(parts[1]);
  if (!Number.isInteger(h) || !Number.isInteger(m) || h < 0 || h > 23 || m < 0 || m > 59) {
    throw new Error(`Nilai jam tidak valid: ${hhmm}`);
  }
  return h * 60 + m;
}

export function minutesOfWibDay(d: Date): number {
  const w = toWibDate(d);
  return w.getUTCHours() * 60 + w.getUTCMinutes();
}

export function holidayKeyWib(d: Date): string {
  const w = toWibDate(d);
  const y = String(w.getUTCFullYear()).padStart(4, '0');
  const m = String(w.getUTCMonth() + 1).padStart(2, '0');
  const day = String(w.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${day}`;
}

export function coveredHolidayKeys(mulai: Date, selesai: Date): string[] {
  const wStart = toWibDate(mulai);
  const wEnd = toWibDate(selesai);
  const cursor = new Date(
    Date.UTC(wStart.getUTCFullYear(), wStart.getUTCMonth(), wStart.getUTCDate()),
  );
  const last = new Date(
    Date.UTC(wEnd.getUTCFullYear(), wEnd.getUTCMonth(), wEnd.getUTCDate()),
  );
  const keys: string[] = [];
  while (cursor.getTime() <= last.getTime()) {
    const y = String(cursor.getUTCFullYear()).padStart(4, '0');
    const m = String(cursor.getUTCMonth() + 1).padStart(2, '0');
    const day = String(cursor.getUTCDate()).padStart(2, '0');
    keys.push(`${y}-${m}-${day}`);
    cursor.setUTCDate(cursor.getUTCDate() + 1);
  }
  return keys;
}

/**
 * Validasi aturan bisnis R4 di sisi server (konsisten dengan AppValidators di Flutter).
 */
export function validateBookingR4(input: R4ValidationInput): R4ValidationResult {
  const now = input.now ?? new Date();

  if (Number.isNaN(input.mulai.getTime()) || Number.isNaN(input.selesai.getTime())) {
    return { valid: false, message: 'Format tanggal atau jam tidak valid.' };
  }

  if (input.mulai.getTime() >= input.selesai.getTime()) {
    return {
      valid: false,
      message: 'Waktu selesai harus lebih lambat dari waktu mulai.',
    };
  }

  if (!input.bypassLeadTime && input.minLeadHours > 0) {
    if (input.mulai.getTime() < now.getTime()) {
      return {
        valid: false,
        message: 'Waktu mulai tidak boleh berada di masa lalu.',
      };
    }
    const minStartMs = now.getTime() + input.minLeadHours * 3600 * 1000;
    if (input.mulai.getTime() < minStartMs) {
      return {
        valid: false,
        message: `Pengajuan minimal dilakukan ${input.minLeadHours} jam sebelum kegiatan dimulai (H-1).`,
      };
    }
  }

  if (input.maxDurasiJam > 0) {
    const durationSec = (input.selesai.getTime() - input.mulai.getTime()) / 1000;
    if (durationSec > input.maxDurasiJam * 3600) {
      return {
        valid: false,
        message: `Durasi pemakaian melebihi batas maksimal ${input.maxDurasiJam} jam.`,
      };
    }
  }

  if (
    input.maxAktifPerPemohon > 0 &&
    input.activeBookingsCount >= input.maxAktifPerPemohon
  ) {
    return {
      valid: false,
      message: `Anda sudah mencapai batas maksimal ${input.maxAktifPerPemohon} permohonan aktif.`,
    };
  }

  // Validasi jam operasional saat aturan lead-time aktif (minLeadHours > 0).
  // Bila minLeadHours == 0 (mode bebas), pengajuan waktu bebas (termasuk < 1 menit).
  if (input.minLeadHours > 0) {
    const openMin = parseMinutesOfDay(input.jamBuka);
    const closeMin = parseMinutesOfDay(input.jamTutup);
    const startMin = minutesOfWibDay(input.mulai);
    const endMin = minutesOfWibDay(input.selesai);

    if (startMin < openMin || startMin >= closeMin) {
      return {
        valid: false,
        message: `Jam mulai harus berada dalam jam operasional ruangan (${input.jamBuka}–${input.jamTutup} WIB).`,
      };
    }

    if (endMin < openMin || endMin > closeMin) {
      return {
        valid: false,
        message: `Jam selesai harus berada dalam jam operasional ruangan (${input.jamBuka}–${input.jamTutup} WIB).`,
      };
    }
  }

  for (const key of coveredHolidayKeys(input.mulai, input.selesai)) {
    if (key in input.holidayNames) {
      const name = input.holidayNames[key];
      const suffix = name ? ` (${name})` : '';
      return {
        valid: false,
        message: `Tanggal ${key} merupakan hari libur${suffix} sehingga ruangan tidak dapat dipinjam.`,
      };
    }
  }

  if (input.jumlahPeserta <= 0) {
    return { valid: false, message: 'Jumlah peserta minimal 1 orang.' };
  }

  if (input.roomCapacity > 0 && input.jumlahPeserta > input.roomCapacity) {
    return {
      valid: false,
      message: `Jumlah peserta (${input.jumlahPeserta}) melebihi kapasitas ruangan (${input.roomCapacity} orang).`,
    };
  }

  return { valid: true };
}
