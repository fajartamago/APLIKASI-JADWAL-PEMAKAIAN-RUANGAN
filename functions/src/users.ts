import * as admin from 'firebase-admin';
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { nipToEmail, requireRole, UserRole } from './auth_helper';

const VALID_ROLES: UserRole[] = ['pemohon', 'admin', 'superadmin', 'display'];

interface CreateUserInput {
  nip: string;
  nama: string;
  unitId: string;
  role: UserRole;
  noHp?: string;
  passwordAwal: string;
}

interface UpdateUserInput {
  uid: string;
  nama?: string;
  unitId?: string;
  role?: UserRole;
  noHp?: string;
  aktif?: boolean;
}

interface ResetPasswordInput {
  uid: string;
  passwordBaru: string;
}

export const createUserByAdmin = onCall<CreateUserInput>(async (request) => {
  const caller = await requireRole(request, ['superadmin']);
  const data = request.data ?? ({} as CreateUserInput);

  const nip = String(data.nip ?? '').trim();
  const nama = String(data.nama ?? '').trim();
  const unitId = String(data.unitId ?? '').trim();
  const noHp = String(data.noHp ?? '').trim();
  const role = data.role;
  const passwordAwal = String(data.passwordAwal ?? '');

  if (!nip || !/^[a-zA-Z0-9._-]{4,30}$/.test(nip)) {
    throw new HttpsError(
      'invalid-argument',
      'Format NIP tidak valid (4–30 karakter huruf/angka).',
    );
  }
  if (!nama) {
    throw new HttpsError('invalid-argument', 'Nama lengkap wajib diisi.');
  }
  if (!VALID_ROLES.includes(role)) {
    throw new HttpsError('invalid-argument', 'Peran pengguna tidak valid.');
  }
  if (passwordAwal.length < 6) {
    throw new HttpsError(
      'invalid-argument',
      'Kata sandi awal minimal 6 karakter.',
    );
  }

  const email = nipToEmail(nip);
  const auth = admin.auth();
  const db = admin.firestore();

  try {
    const userRecord = await auth.createUser({
      email,
      password: passwordAwal,
      displayName: nama,
      disabled: false,
    });

    await auth.setCustomUserClaims(userRecord.uid, { role });

    const profile = {
      nip,
      nama,
      noHp,
      unitId,
      role,
      aktif: true,
      theme: 'sejuk',
      mode: 'terang',
      fcmTokens: [],
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    };

    await db.collection('users').doc(userRecord.uid).set(profile);

    await db.collection('auditLogs').add({
      userId: caller.uid,
      aksi: 'create_user',
      objek: 'users',
      objekId: userRecord.uid,
      sebelum: null,
      sesudah: { nip, nama, unitId, role, aktif: true },
      waktu: admin.firestore.FieldValue.serverTimestamp(),
    });

    return { uid: userRecord.uid, nip, role };
  } catch (err: unknown) {
    const code = (err as { code?: string })?.code;
    if (code === 'auth/email-already-exists') {
      throw new HttpsError(
        'already-exists',
        `Pengguna dengan NIP ${nip} sudah terdaftar.`,
      );
    }
    throw new HttpsError(
      'internal',
      'Gagal membuat akun pengguna. Silakan coba lagi.',
    );
  }
});

export const updateUserByAdmin = onCall<UpdateUserInput>(async (request) => {
  const caller = await requireRole(request, ['superadmin']);
  const data = request.data ?? ({} as UpdateUserInput);

  const uid = String(data.uid ?? '').trim();
  if (!uid) {
    throw new HttpsError('invalid-argument', 'ID pengguna wajib diisi.');
  }

  const db = admin.firestore();
  const userRef = db.collection('users').doc(uid);
  const snap = await userRef.get();
  if (!snap.exists) {
    throw new HttpsError('not-found', 'Pengguna tidak ditemukan.');
  }

  const before = snap.data() as Record<string, unknown>;
  const updates: Record<string, unknown> = {};

  if (data.nama !== undefined) updates.nama = String(data.nama).trim();
  if (data.noHp !== undefined) updates.noHp = String(data.noHp).trim();
  if (data.unitId !== undefined) updates.unitId = String(data.unitId).trim();
  if (data.aktif !== undefined) updates.aktif = Boolean(data.aktif);
  if (data.role !== undefined) {
    if (!VALID_ROLES.includes(data.role)) {
      throw new HttpsError('invalid-argument', 'Peran pengguna tidak valid.');
    }
    updates.role = data.role;
  }

  await userRef.update(updates);

  const auth = admin.auth();
  if (data.aktif !== undefined || data.nama !== undefined) {
    await auth.updateUser(uid, {
      ...(data.aktif !== undefined ? { disabled: !data.aktif } : {}),
      ...(data.nama !== undefined ? { displayName: String(data.nama).trim() } : {}),
    });
  }
  if (data.role !== undefined) {
    await auth.setCustomUserClaims(uid, { role: data.role });
  }

  await db.collection('auditLogs').add({
    userId: caller.uid,
    aksi: 'update_user',
    objek: 'users',
    objekId: uid,
    sebelum: {
      nama: before.nama,
      unitId: before.unitId,
      role: before.role,
      aktif: before.aktif,
    },
    sesudah: updates,
    waktu: admin.firestore.FieldValue.serverTimestamp(),
  });

  return { uid, updated: true };
});

export const resetUserPassword = onCall<ResetPasswordInput>(async (request) => {
  const caller = await requireRole(request, ['superadmin']);
  const data = request.data ?? ({} as ResetPasswordInput);

  const uid = String(data.uid ?? '').trim();
  const passwordBaru = String(data.passwordBaru ?? '');

  if (!uid) {
    throw new HttpsError('invalid-argument', 'ID pengguna wajib diisi.');
  }
  if (passwordBaru.length < 6) {
    throw new HttpsError(
      'invalid-argument',
      'Kata sandi baru minimal 6 karakter.',
    );
  }

  await admin.auth().updateUser(uid, { password: passwordBaru });

  await admin.firestore().collection('auditLogs').add({
    userId: caller.uid,
    aksi: 'reset_password',
    objek: 'users',
    objekId: uid,
    sebelum: null,
    sesudah: { reset: true },
    waktu: admin.firestore.FieldValue.serverTimestamp(),
  });

  return { uid, reset: true };
});
