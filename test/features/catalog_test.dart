import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jadwal_ruangan/core/theme/app_theme.dart';
import 'package:jadwal_ruangan/data/models/app_user.dart';
import 'package:jadwal_ruangan/data/models/facility.dart';
import 'package:jadwal_ruangan/data/models/room.dart';
import 'package:jadwal_ruangan/data/models/schedule_slot.dart';
import 'package:jadwal_ruangan/data/providers/badge_providers.dart';
import 'package:jadwal_ruangan/data/repositories/admin_repo.dart';
import 'package:jadwal_ruangan/data/repositories/auth_repo.dart';
import 'package:jadwal_ruangan/data/repositories/room_repo.dart';
import 'package:jadwal_ruangan/data/repositories/schedule_repo.dart';
import 'package:jadwal_ruangan/features/catalog/catalog_page.dart';
import 'package:mocktail/mocktail.dart';

class _MockStorage extends Mock implements FirebaseStorage {}

List<Room> _build30Rooms() {
  return List.generate(30, (i) {
    final idx = i + 1;
    final prefix = idx <= 5 ? 'Aula' : 'Ruang Rapat';
    final name = '$prefix Nusantara $idx';
    return Room(
      id: 'room_$idx',
      nama: name,
      kode: 'R-${idx.toString().padLeft(2, '0')}',
      lokasi: 'Gedung Utama, Lantai ${(i % 3) + 1}',
      lantai: (i % 3) + 1,
      kapasitas: idx <= 5 ? 100 : 20,
      fasilitasIds: const ['fac_ac', 'fac_wifi'],
      urutan: idx,
      namaLower: name.toLowerCase(),
    );
  });
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  group('RoomRepository (paging 12/halaman & pencarian awalan)', () {
    test('30 ruangan di Firestore terpaging 12 + 12 + 6 dan pencarian awalan bekerja',
        () async {
      final db = FakeFirebaseFirestore();
      final repo = RoomRepository(firestore: db, storage: _MockStorage());

      for (final r in _build30Rooms()) {
        await db.collection('rooms').doc(r.id).set(r.toMap());
      }

      final page1 = await repo.fetchRoomsPage(pageSize: 12);
      expect(page1.items, hasLength(12));
      expect(page1.hasMore, isTrue);

      final page2 = await repo.fetchRoomsPage(
        pageSize: 12,
        startAfter: page1.lastDocument,
      );
      expect(page2.items, hasLength(12));
      expect(page2.hasMore, isTrue);

      final page3 = await repo.fetchRoomsPage(
        pageSize: 12,
        startAfter: page2.lastDocument,
      );
      expect(page3.items, hasLength(6));
      expect(page3.hasMore, isFalse);

      // Pencarian awalan 'aula' hanya mengembalikan 5 Aula
      final searchAula = await repo.fetchRoomsPage(
        pageSize: 12,
        searchPrefix: 'aula',
      );
      expect(searchAula.items, hasLength(5));
      expect(
        searchAula.items.every((r) => r.namaLower.startsWith('aula')),
        isTrue,
      );
    });
  });

  group('CatalogPage widget (paging, cari, status realtime, responsif)', () {
    Widget buildApp(List<Room> rooms, List<ScheduleSlot> slots) {
      const user = AppUser(
        uid: 'u1',
        nip: '1990',
        nama: 'Budi Santoso',
        noHp: '',
        unitId: 'unit_umum',
        role: UserRole.pemohon,
        aktif: true,
      );
      const facs = [
        Facility(id: 'fac_ac', nama: 'AC', ikon: 'ac'),
        Facility(id: 'fac_wifi', nama: 'Wi-Fi', ikon: 'wifi'),
      ];

      return ProviderScope(
        overrides: [
          currentUserProvider.overrideWith((ref) => Stream.value(user)),
          activeRoomsProvider.overrideWith((ref) => Stream.value(rooms)),
          facilitiesProvider.overrideWith((ref) => Stream.value(facs)),
          todayScheduleProvider.overrideWith((ref) => Stream.value(slots)),
          unreadNotificationCountProvider.overrideWith((ref) => Stream.value(0)),
        ],
        child: MaterialApp(
          theme: AppTheme.build(
            AppThemePalette.sejuk,
            Brightness.light,
            useGoogleFonts: false,
          ),
          home: const CatalogPage(),
        ),
      );
    }

    testWidgets('30 ruangan tampil 12/halaman, halaman 1 dari 3, dan cari menyaring hasil',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime.now().toUtc();
      final slots = [
        ScheduleSlot(
          id: 's1',
          bookingId: 's1',
          roomId: 'room_1',
          roomNama: 'Aula Nusantara 1',
          judul: 'Rapat Berjalan',
          unitNama: 'Subbag Umum',
          mulai: now.subtract(const Duration(minutes: 30)),
          selesai: now.add(const Duration(hours: 1)),
          statusEnum: ScheduleStatus.disetujui,
        ),
      ];

      await tester.pumpWidget(buildApp(_build30Rooms(), slots));
      await tester.pumpAndSettle();

      expect(find.text('Menampilkan 1–12 dari 30 ruangan'), findsOneWidget);
      expect(find.text('Aula Nusantara 1'), findsOneWidget);

      // Cari awalan "Aula"
      await tester.enterText(find.byType(TextField), 'Aula');
      await tester.pumpAndSettle();
      expect(find.text('Menampilkan 1–5 dari 5 ruangan'), findsOneWidget);
      expect(find.text('Ruang Rapat Nusantara 6'), findsNothing);
    });

    testWidgets('tidak terjadi overflow pada layar ponsel 360x640 dan 390x844',
        (tester) async {
      for (final size in const [Size(360, 640), Size(390, 844)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(buildApp(_build30Rooms().take(4).toList(), const []));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      tester.view.resetPhysicalSize();
    });
  });
}
