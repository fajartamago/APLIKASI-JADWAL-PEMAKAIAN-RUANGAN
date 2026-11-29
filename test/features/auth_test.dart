import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jadwal_ruangan/core/theme/app_theme.dart';
import 'package:jadwal_ruangan/core/widgets/app_scaffold.dart';
import 'package:jadwal_ruangan/data/models/app_user.dart';
import 'package:jadwal_ruangan/data/providers/badge_providers.dart';
import 'package:jadwal_ruangan/data/repositories/auth_repo.dart';

void main() {
  group('AuthRepository (Login NIP)', () {
    test('login NIP berhasil untuk akun aktif dan membaca peran dari Firestore',
        () async {
      final db = FakeFirebaseFirestore();
      final mockUser = MockUser(
        uid: 'uid_pemohon_1',
        email: '199003032015031003@kanreg2.bkn.local',
      );
      final auth = MockFirebaseAuth(mockUser: mockUser);

      await db.collection('users').doc('uid_pemohon_1').set({
        'nip': '199003032015031003',
        'nama': 'Pemohon Contoh',
        'noHp': '081200000003',
        'unitId': 'unit_mutasi',
        'role': 'pemohon',
        'aktif': true,
        'theme': 'sejuk',
        'mode': 'terang',
      });

      final repo = AuthRepository(auth: auth, firestore: db);
      final profile = await repo.signInWithNip(
        nip: '199003032015031003',
        password: 'Password123!',
      );

      expect(profile.uid, 'uid_pemohon_1');
      expect(profile.role, UserRole.pemohon);
      expect(profile.nama, 'Pemohon Contoh');
    });

    test('login NIP menolak akun nonaktif dan melakukan signOut', () async {
      final db = FakeFirebaseFirestore();
      final mockUser = MockUser(
        uid: 'uid_nonaktif',
        email: '199999@kanreg2.bkn.local',
      );
      final auth = MockFirebaseAuth(mockUser: mockUser);

      await db.collection('users').doc('uid_nonaktif').set({
        'nip': '199999',
        'nama': 'Akun Nonaktif',
        'noHp': '',
        'unitId': 'unit_umum',
        'role': 'pemohon',
        'aktif': false,
      });

      final repo = AuthRepository(auth: auth, firestore: db);

      await expectLater(
        repo.signInWithNip(nip: '199999', password: 'Password123!'),
        throwsA(
          isA<AuthException>()
              .having((e) => e.message, 'message', contains('dinonaktifkan')),
        ),
      );
      expect(auth.currentUser, isNull);
    });
  });

  group('Menu sesuai peran (pemohon, admin, superadmin)', () {
    Future<void> pumpRailForRole(WidgetTester tester, UserRole role) async {
      final user = AppUser(
        uid: 'u_${role.value}',
        nip: '123456',
        nama: 'Uji ${role.label}',
        noHp: '',
        unitId: 'unit_umum',
        role: role,
        aktif: true,
      );

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWith((ref) => Stream.value(user)),
            pendingApprovalCountProvider.overrideWith((ref) => Stream.value(3)),
            unreadNotificationCountProvider
                .overrideWith((ref) => Stream.value(0)),
          ],
          child: MaterialApp(
            theme: AppTheme.build(
              AppThemePalette.sejuk,
              Brightness.light,
              useGoogleFonts: false,
            ),
            home: const AppScaffold(
              currentPath: '/ruangan',
              child: SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('pemohon melihat Ruangan, Permohonan, Profil (tanpa Persetujuan/Admin)',
        (tester) async {
      await pumpRailForRole(tester, UserRole.pemohon);
      expect(find.text('Ruangan'), findsOneWidget);
      expect(find.text('Permohonan'), findsOneWidget);
      expect(find.text('Profil'), findsOneWidget);
      expect(find.text('Persetujuan'), findsNothing);
      expect(find.text('Rekap'), findsNothing);
      expect(find.text('Admin'), findsNothing);
    });

    testWidgets('admin melihat Persetujuan & Rekap tetapi bukan Admin',
        (tester) async {
      await pumpRailForRole(tester, UserRole.admin);
      expect(find.text('Persetujuan'), findsOneWidget);
      expect(find.text('Rekap'), findsOneWidget);
      expect(find.text('Admin'), findsNothing);
    });

    testWidgets('superadmin melihat semua menu termasuk Admin', (tester) async {
      await pumpRailForRole(tester, UserRole.superadmin);
      expect(find.text('Persetujuan'), findsOneWidget);
      expect(find.text('Rekap'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);
    });
  });
}
