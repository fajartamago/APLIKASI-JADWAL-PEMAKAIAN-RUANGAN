import * as admin from 'firebase-admin';
import { CallableRequest, HttpsError } from 'firebase-functions/v2/https';

export type UserRole = 'pemohon' | 'admin' | 'superadmin' | 'display';

export interface CallerProfile {
  uid: string;
  nip: string;
  nama: string;
  noHp: string;
  unitId: string;
  role: UserRole;
  aktif: boolean;
}

export const SYNTHETIC_EMAIL_DOMAIN = 'kanreg2.bkn.local';

export function nipToEmail(nip: string): string {
  const cleaned = nip.trim().replace(/\s+/g, '');
  return `${cleaned}@${SYNTHETIC_EMAIL_DOMAIN}`;
}

export async function requireRole(
  request: CallableRequest<unknown>,
  allowedRoles: UserRole[],
): Promise<CallerProfile> {
  if (!request.auth) {
    throw new HttpsError(
      'unauthenticated',
      'Silakan masuk terlebih dahulu sebelum melakukan tindakan ini.',
    );
  }

  const uid = request.auth.uid;
  const db = admin.firestore();
  const snap = await db.collection('users').doc(uid).get();

  if (!snap.exists) {
    throw new HttpsError(
      'permission-denied',
      'Profil pengguna tidak ditemukan di sistem.',
    );
  }

  const data = snap.data() as Record<string, unknown>;
  const aktif = Boolean(data.aktif);
  const role = (data.role as UserRole) ?? 'pemohon';

  if (!aktif) {
    throw new HttpsError(
      'permission-denied',
      'Akun Anda tidak aktif. Hubungi Pranata Komputer.',
    );
  }

  if (!allowedRoles.includes(role)) {
    throw new HttpsError(
      'permission-denied',
      'Anda tidak memiliki hak akses untuk tindakan ini.',
    );
  }

  return {
    uid,
    nip: String(data.nip ?? ''),
    nama: String(data.nama ?? ''),
    noHp: String(data.noHp ?? ''),
    unitId: String(data.unitId ?? ''),
    role,
    aktif,
  };
}
