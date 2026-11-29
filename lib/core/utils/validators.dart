import 'datetime_utils.dart';

/// Hasil validasi aturan bisnis R4.
class BookingValidationResult {
  const BookingValidationResult.valid()
      : isValid = true,
        message = null;

  const BookingValidationResult.invalid(this.message) : isValid = false;

  final bool isValid;
  final String? message;
}

/// Validasi input formulir dan aturan bisnis R4 (konsisten dengan Cloud Functions).
class AppValidators {
  AppValidators._();

  static const String syntheticEmailDomain = 'kanreg2.bkn.local';

  /// Mengubah NIP menjadi email sintetis Firebase Auth (`<nip>@kanreg2.bkn.local`).
  static String nipToEmail(String nip) {
    final cleaned = nip.trim().replaceAll(RegExp(r'\s+'), '');
    return '$cleaned@$syntheticEmailDomain';
  }

  /// Validasi format NIP (minimal 4 karakter alfanumerik/angka; akun khusus TV boleh huruf/angka).
  static String? validateNip(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'NIP wajib diisi';
    if (!RegExp(r'^[a-zA-Z0-9._-]{4,30}$').hasMatch(v)) {
      return 'Format NIP tidak valid (4–30 karakter huruf/angka)';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Kata sandi wajib diisi';
    if (v.length < 6) return 'Kata sandi minimal 6 karakter';
    return null;
  }

  static String? validateRequired(String? value, String label) {
    if (value == null || value.trim().isEmpty) {
      return '$label wajib diisi';
    }
    return null;
  }

  static String? validatePhone(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return null;
    final digits = v.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.length < 9 || digits.length > 16) {
      return 'Nomor telepon tidak valid';
    }
    return null;
  }

  /// Validasi Aturan R4 secara menyeluruh:
  /// - mulai < selesai
  /// - tidak di masa lalu
  /// - memenuhi minLeadHours (kecuali bypass admin bila diizinkan)
  /// - dalam jam operasional ruangan (jamBuka..jamTutup WIB)
  /// - bukan hari libur (collection holidays)
  /// - tidak melebihi maxDurasiJam (bila > 0)
  /// - tidak melebihi maxAktifPerPemohon (bila > 0)
  /// - jumlah peserta > 0 dan <= kapasitas ruangan (bila diisi)
  static BookingValidationResult validateBookingR4({
    required DateTime mulai,
    required DateTime selesai,
    required String jamBuka,
    required String jamTutup,
    required int minLeadHours,
    int maxDurasiJam = 0,
    int maxAktifPerPemohon = 0,
    int activeBookingsCount = 0,
    Set<String> holidayKeys = const {},
    Map<String, String> holidayNames = const {},
    int? jumlahPeserta,
    int? roomCapacity,
    DateTime? now,
    bool bypassLeadTime = false,
  }) {
    final currentUtc = (now ?? DateTime.now()).toUtc();
    final startUtc = mulai.toUtc();
    final endUtc = selesai.toUtc();

    if (!startUtc.isBefore(endUtc)) {
      return const BookingValidationResult.invalid(
        'Waktu selesai harus lebih lambat dari waktu mulai.',
      );
    }

    if (!bypassLeadTime && minLeadHours > 0) {
      if (startUtc.isBefore(currentUtc)) {
        return const BookingValidationResult.invalid(
          'Waktu mulai tidak boleh berada di masa lalu.',
        );
      }
      final minStart = currentUtc.add(Duration(hours: minLeadHours));
      if (startUtc.isBefore(minStart)) {
        return BookingValidationResult.invalid(
          'Pengajuan minimal dilakukan $minLeadHours jam sebelum kegiatan dimulai (H-1).',
        );
      }
    }

    if (maxDurasiJam > 0) {
      final durationSeconds = endUtc.difference(startUtc).inSeconds;
      if (durationSeconds > maxDurasiJam * 3600) {
        return BookingValidationResult.invalid(
          'Durasi pemakaian melebihi batas maksimal $maxDurasiJam jam.',
        );
      }
    }

    if (maxAktifPerPemohon > 0 && activeBookingsCount >= maxAktifPerPemohon) {
      return BookingValidationResult.invalid(
        'Anda sudah mencapai batas maksimal $maxAktifPerPemohon permohonan aktif.',
      );
    }

    // Validasi jam operasional ruangan (WIB) saat aturan lead-time aktif (minLeadHours > 0).
    // Bila minLeadHours == 0 (mode bebas), waktu pengajuan bebas (termasuk < 1 menit).
    if (minLeadHours > 0) {
      final openMin = DateTimeUtils.parseMinutesOfDay(jamBuka);
      final closeMin = DateTimeUtils.parseMinutesOfDay(jamTutup);
      final startMin = DateTimeUtils.minutesOfWibDay(startUtc);
      final endMin = DateTimeUtils.minutesOfWibDay(endUtc);

      if (startMin < openMin || startMin >= closeMin) {
        return BookingValidationResult.invalid(
          'Jam mulai harus berada dalam jam operasional ruangan ($jamBuka–$jamTutup WIB).',
        );
      }
      if (endMin < openMin || endMin > closeMin) {
        return BookingValidationResult.invalid(
          'Jam selesai harus berada dalam jam operasional ruangan ($jamBuka–$jamTutup WIB).',
        );
      }
    }

    // Validasi hari libur
    final coveredDays = DateTimeUtils.coveredHolidayKeys(startUtc, endUtc);
    for (final dayKey in coveredDays) {
      if (holidayKeys.contains(dayKey) || holidayNames.containsKey(dayKey)) {
        final name = holidayNames[dayKey];
        final detail = name != null && name.isNotEmpty ? ' ($name)' : '';
        return BookingValidationResult.invalid(
          'Tanggal $dayKey merupakan hari libur$detail sehingga ruangan tidak dapat dipinjam.',
        );
      }
    }

    if (jumlahPeserta != null) {
      if (jumlahPeserta <= 0) {
        return const BookingValidationResult.invalid(
          'Jumlah peserta minimal 1 orang.',
        );
      }
      if (roomCapacity != null &&
          roomCapacity > 0 &&
          jumlahPeserta > roomCapacity) {
        return BookingValidationResult.invalid(
          'Jumlah peserta ($jumlahPeserta) melebihi kapasitas ruangan ($roomCapacity orang).',
        );
      }
    }

    return const BookingValidationResult.valid();
  }
}
