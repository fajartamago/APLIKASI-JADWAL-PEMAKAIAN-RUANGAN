import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jadwal_ruangan/core/utils/conflict.dart';
import 'package:jadwal_ruangan/core/utils/datetime_utils.dart';
import 'package:jadwal_ruangan/core/utils/validators.dart';

class _TestSlot implements TimeSlotLike {
  _TestSlot({
    required this.id,
    required this.roomId,
    required this.mulai,
    required this.selesai,
    required this.status,
    required this.judul,
  });

  @override
  final String id;
  @override
  final String roomId;
  @override
  final DateTime mulai;
  @override
  final DateTime selesai;
  @override
  final String status;
  @override
  final String judul;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  group('DateTimeUtils (WIB UTC+7)', () {
    test('konversi WIB dan format tanggal/jam 24 jam dengan titik', () {
      // 29 Nov 2026 09.00 WIB == 29 Nov 2026 02:00 UTC
      final dt = DateTimeUtils.fromWib(2026, 11, 29, 9, 0);
      expect(dt.isUtc, isTrue);
      expect(dt.hour, 2);
      expect(DateTimeUtils.formatTime(dt), '09.00');
      expect(DateTimeUtils.formatDate(dt), '29 Nov 2026');
      expect(DateTimeUtils.holidayKey(dt), '2026-11-29');
    });

    test('rentang lintas hari menghasilkan daftar kunci libur semua hari', () {
      final mulai = DateTimeUtils.fromWib(2026, 12, 1, 9, 0);
      final selesai = DateTimeUtils.fromWib(2026, 12, 3, 15, 0);
      expect(
        DateTimeUtils.coveredHolidayKeys(mulai, selesai),
        ['2026-12-01', '2026-12-02', '2026-12-03'],
      );
      expect(
        DateTimeUtils.formatDateTimeRange(mulai, selesai),
        '01 Des 2026 09.00 – 03 Des 2026 15.00 WIB',
      );
    });
  });

  group('ConflictUtils (R1, R2, R3, R5)', () {
    test('R1: dua jadwal beririsan terdeteksi bentrok', () {
      final a1 = DateTimeUtils.fromWib(2026, 12, 5, 9, 0);
      final a2 = DateTimeUtils.fromWib(2026, 12, 5, 11, 0);
      final b1 = DateTimeUtils.fromWib(2026, 12, 5, 10, 30);
      final b2 = DateTimeUtils.fromWib(2026, 12, 5, 12, 0);

      expect(
        ConflictUtils.hasOverlap(
          mulaiA: a1,
          selesaiA: a2,
          mulaiB: b1,
          selesaiB: b2,
        ),
        isTrue,
      );
    });

    test('R1: jadwal yang selesai tepat saat jadwal lain mulai TIDAK bentrok', () {
      final a1 = DateTimeUtils.fromWib(2026, 12, 5, 9, 0);
      final a2 = DateTimeUtils.fromWib(2026, 12, 5, 11, 0);
      final b1 = DateTimeUtils.fromWib(2026, 12, 5, 11, 0);
      final b2 = DateTimeUtils.fromWib(2026, 12, 5, 13, 0);

      expect(
        ConflictUtils.hasOverlap(
          mulaiA: a1,
          selesaiA: a2,
          mulaiB: b1,
          selesaiB: b2,
        ),
        isFalse,
      );
    });

    test('R1: jadwal lintas hari beririsan terdeteksi bentrok', () {
      final a1 = DateTimeUtils.fromWib(2026, 12, 5, 14, 0);
      final a2 = DateTimeUtils.fromWib(2026, 12, 6, 10, 0);
      final b1 = DateTimeUtils.fromWib(2026, 12, 6, 9, 0);
      final b2 = DateTimeUtils.fromWib(2026, 12, 6, 12, 0);

      expect(
        ConflictUtils.hasOverlap(
          mulaiA: a1,
          selesaiA: a2,
          mulaiB: b1,
          selesaiB: b2,
        ),
        isTrue,
      );
    });

    test('R2 & R3: hanya disetujui/diblokir mengunci, menunggu tidak mengunci', () {
      final slots = [
        _TestSlot(
          id: 's1',
          roomId: 'r1',
          mulai: DateTimeUtils.fromWib(2026, 12, 5, 9, 0),
          selesai: DateTimeUtils.fromWib(2026, 12, 5, 11, 0),
          status: 'menunggu',
          judul: 'Rapat Pending',
        ),
        _TestSlot(
          id: 's2',
          roomId: 'r1',
          mulai: DateTimeUtils.fromWib(2026, 12, 5, 13, 0),
          selesai: DateTimeUtils.fromWib(2026, 12, 5, 15, 0),
          status: 'disetujui',
          judul: 'Rapat Disetujui',
        ),
      ];

      // Di slot menunggu: tidak ada konflik pengunci, tapi ada pending overlap
      final lockAt9 = ConflictUtils.findLockingConflicts(
        existingSlots: slots,
        roomId: 'r1',
        mulai: DateTimeUtils.fromWib(2026, 12, 5, 9, 30),
        selesai: DateTimeUtils.fromWib(2026, 12, 5, 10, 30),
      );
      final pendingAt9 = ConflictUtils.findPendingOverlaps(
        existingSlots: slots,
        roomId: 'r1',
        mulai: DateTimeUtils.fromWib(2026, 12, 5, 9, 30),
        selesai: DateTimeUtils.fromWib(2026, 12, 5, 10, 30),
      );
      expect(lockAt9, isEmpty);
      expect(pendingAt9, hasLength(1));

      // Di slot disetujui: ada konflik pengunci
      final lockAt14 = ConflictUtils.findLockingConflicts(
        existingSlots: slots,
        roomId: 'r1',
        mulai: DateTimeUtils.fromWib(2026, 12, 5, 14, 0),
        selesai: DateTimeUtils.fromWib(2026, 12, 5, 16, 0),
      );
      expect(lockAt14, hasLength(1));
      expect(lockAt14.first.judul, 'Rapat Disetujui');
    });

    test('R5: ketersediaan realtime otomatis kembali tersedia setelah jam selesai', () {
      final slots = [
        _TestSlot(
          id: 's1',
          roomId: 'r1',
          mulai: DateTimeUtils.fromWib(2026, 12, 5, 9, 0),
          selesai: DateTimeUtils.fromWib(2026, 12, 5, 11, 30),
          status: 'disetujui',
          judul: 'Rapat Pagi',
        ),
      ];

      final during = ConflictUtils.computeRoomLiveStatus(
        roomSlots: slots,
        roomId: 'r1',
        now: DateTimeUtils.fromWib(2026, 12, 5, 10, 0),
      );
      expect(during.available, isFalse);
      expect(during.label, 'Dipakai sampai 11.30');

      final after = ConflictUtils.computeRoomLiveStatus(
        roomSlots: slots,
        roomId: 'r1',
        now: DateTimeUtils.fromWib(2026, 12, 5, 11, 30),
      );
      expect(after.available, isTrue);
      expect(after.label, 'Tersedia');
    });
  });

  group('AppValidators (R4 & NIP)', () {
    final now = DateTimeUtils.fromWib(2026, 12, 1, 8, 0);

    test('nipToEmail menghasilkan email sintetis kanreg2.bkn.local', () {
      expect(
        AppValidators.nipToEmail('199001012015031001'),
        '199001012015031001@kanreg2.bkn.local',
      );
    });

    test('R4: menolak pengajuan kurang dari H-1 (24 jam)', () {
      final res = AppValidators.validateBookingR4(
        mulai: DateTimeUtils.fromWib(2026, 12, 1, 13, 0),
        selesai: DateTimeUtils.fromWib(2026, 12, 1, 15, 0),
        jamBuka: '07:30',
        jamTutup: '16:00',
        minLeadHours: 24,
        now: now,
      );
      expect(res.isValid, isFalse);
      expect(res.message, contains('24 jam'));
    });

    test('R4: menolak di luar jam operasional ruangan', () {
      final res = AppValidators.validateBookingR4(
        mulai: DateTimeUtils.fromWib(2026, 12, 3, 15, 0),
        selesai: DateTimeUtils.fromWib(2026, 12, 3, 17, 0),
        jamBuka: '07:30',
        jamTutup: '16:00',
        minLeadHours: 24,
        now: now,
      );
      expect(res.isValid, isFalse);
      expect(res.message, contains('jam operasional'));
    });

    test('R4: menolak pada hari libur', () {
      final res = AppValidators.validateBookingR4(
        mulai: DateTimeUtils.fromWib(2026, 12, 25, 9, 0),
        selesai: DateTimeUtils.fromWib(2026, 12, 25, 11, 0),
        jamBuka: '07:30',
        jamTutup: '16:00',
        minLeadHours: 24,
        holidayNames: const {'2026-12-25': 'Hari Raya Natal'},
        now: now,
      );
      expect(res.isValid, isFalse);
      expect(res.message, contains('Hari Raya Natal'));
    });

    test('R4: menerima pengajuan valid', () {
      final res = AppValidators.validateBookingR4(
        mulai: DateTimeUtils.fromWib(2026, 12, 3, 9, 0),
        selesai: DateTimeUtils.fromWib(2026, 12, 3, 11, 30),
        jamBuka: '07:30',
        jamTutup: '16:00',
        minLeadHours: 24,
        maxDurasiJam: 12,
        jumlahPeserta: 20,
        roomCapacity: 40,
        now: now,
      );
      expect(res.isValid, isTrue);
    });

    test('mode bebas (minLeadHours = 0): boleh mengajukan < 1 menit & durasi 30 detik',
        () {
      final start = now.add(const Duration(seconds: 10));
      final end = start.add(const Duration(seconds: 30));
      final res = AppValidators.validateBookingR4(
        mulai: start,
        selesai: end,
        jamBuka: '07:30',
        jamTutup: '16:00',
        minLeadHours: 0,
        maxDurasiJam: 0,
        jumlahPeserta: 5,
        roomCapacity: 40,
        now: now,
      );
      expect(res.isValid, isTrue);
    });
  });
}
