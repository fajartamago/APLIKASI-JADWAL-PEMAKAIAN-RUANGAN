import 'package:intl/intl.dart';

/// Utilitas tanggal dan waktu untuk zona waktu Asia/Jakarta (WIB, UTC+7).
/// Semua Timestamp di Firestore disimpan dalam UTC dan ditampilkan dalam WIB.
class DateTimeUtils {
  DateTimeUtils._();

  static const Duration wibOffset = Duration(hours: 7);

  /// Mengonversi [DateTime] apa pun menjadi representasi dinding jam WIB
  /// (disimpan dalam objek DateTime UTC yang sudah digeser +7 jam sehingga
  /// properti year/month/day/hour/minute konsisten di semua zona perangkat).
  static DateTime toWib(DateTime dt) => dt.toUtc().add(wibOffset);

  /// Membuat [DateTime] UTC sejati dari komponen tanggal/jam WIB.
  static DateTime fromWib(
    int year,
    int month,
    int day, [
    int hour = 0,
    int minute = 0,
    int second = 0,
  ]) {
    return DateTime.utc(year, month, day, hour, minute, second)
        .subtract(wibOffset);
  }

  /// Waktu saat ini dalam UTC sejati.
  static DateTime nowUtc() => DateTime.now().toUtc();

  /// Waktu saat ini dalam representasi dinding jam WIB.
  static DateTime nowWib() => toWib(DateTime.now());

  /// Awal hari (00:00 WIB) sebagai DateTime UTC sejati.
  static DateTime startOfWibDay(DateTime dt) {
    final w = toWib(dt);
    return fromWib(w.year, w.month, w.day);
  }

  /// Akhir hari (23:59:59.999 WIB) sebagai DateTime UTC sejati.
  static DateTime endOfWibDay(DateTime dt) {
    final w = toWib(dt);
    return fromWib(w.year, w.month, w.day, 23, 59, 59)
        .add(const Duration(milliseconds: 999));
  }

  /// Apakah dua tanggal berada pada hari kalender WIB yang sama.
  static bool isSameWibDay(DateTime a, DateTime b) {
    final wa = toWib(a);
    final wb = toWib(b);
    return wa.year == wb.year && wa.month == wb.month && wa.day == wb.day;
  }

  /// Kunci hari libur `yyyy-MM-dd` dalam WIB (sesuai koleksi `holidays/{yyyy-MM-dd}`).
  static String holidayKey(DateTime dt) {
    final w = toWib(dt);
    final y = w.year.toString().padLeft(4, '0');
    final m = w.month.toString().padLeft(2, '0');
    final d = w.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Format tanggal standar: `29 Nov 2026`.
  static String formatDate(DateTime dt) {
    final w = toWib(dt);
    return DateFormat('dd MMM yyyy', 'id_ID').format(w);
  }

  /// Format hari + tanggal lengkap singkat: `Minggu, 29 Nov 2026`.
  static String formatFullDate(DateTime dt) {
    final w = toWib(dt);
    return DateFormat('EEEE, dd MMM yyyy', 'id_ID').format(w);
  }

  /// Format hari + tanggal lengkap bulan penuh untuk Papan TV: `Sabtu, 28 November 2026`.
  static String formatFullDateLong(DateTime dt) {
    final w = toWib(dt);
    return DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(w);
  }

  /// Format jam 24-jam dengan titik: `09.00`.
  static String formatTime(DateTime dt) {
    final w = toWib(dt);
    final h = w.hour.toString().padLeft(2, '0');
    final m = w.minute.toString().padLeft(2, '0');
    return '$h.$m';
  }

  /// Format jam dengan detik bila ada komponen detik (untuk durasi < 1 menit): `09.00.30`.
  static String formatTimePrecise(DateTime dt) {
    final w = toWib(dt);
    final h = w.hour.toString().padLeft(2, '0');
    final m = w.minute.toString().padLeft(2, '0');
    if (w.second == 0) return '$h.$m';
    final s = w.second.toString().padLeft(2, '0');
    return '$h.$m.$s';
  }

  /// Format jam digital dengan detik untuk TV: `09:05:12`.
  static String formatClockSeconds(DateTime dt) {
    final w = toWib(dt);
    final h = w.hour.toString().padLeft(2, '0');
    final m = w.minute.toString().padLeft(2, '0');
    final s = w.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  /// Format rentang tanggal & jam ramah manusia (mendukung lintas hari & detik bila < 1 menit).
  static String formatDateTimeRange(DateTime mulai, DateTime selesai) {
    if (isSameWibDay(mulai, selesai)) {
      return '${formatDate(mulai)}, ${formatTimePrecise(mulai)}–${formatTimePrecise(selesai)} WIB';
    }
    return '${formatDate(mulai)} ${formatTimePrecise(mulai)} – '
        '${formatDate(selesai)} ${formatTimePrecise(selesai)} WIB';
  }

  /// Format rentang jam singkat: `09.00–12.00` (atau dengan detik bila ada).
  static String formatTimeRange(DateTime mulai, DateTime selesai) {
    return '${formatTimePrecise(mulai)}–${formatTimePrecise(selesai)}';
  }

  /// Sapaan sesuai jam WIB.
  static String greetingFor(DateTime dt) {
    final hour = toWib(dt).hour;
    if (hour >= 4 && hour < 11) return 'Selamat pagi';
    if (hour >= 11 && hour < 15) return 'Selamat siang';
    if (hour >= 15 && hour < 18) return 'Selamat sore';
    return 'Selamat malam';
  }

  /// Parse string `"HH:mm"` atau `"HH.mm"` menjadi jumlah menit sejak 00:00.
  static int parseMinutesOfDay(String hhmm) {
    final normalized = hhmm.trim().replaceAll('.', ':');
    final parts = normalized.split(':');
    if (parts.length != 2) {
      throw FormatException('Format jam tidak valid: $hhmm');
    }
    final h = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    if (h < 0 || h > 23 || m < 0 || m > 59) {
      throw FormatException('Nilai jam di luar rentang: $hhmm');
    }
    return h * 60 + m;
  }

  /// Jumlah menit sejak 00:00 WIB untuk [dt].
  static int minutesOfWibDay(DateTime dt) {
    final w = toWib(dt);
    return w.hour * 60 + w.minute;
  }

  /// Format sisa waktu ramah: `1 jam 25 mnt` atau `18 menit`.
  static String formatRemaining(Duration d) {
    if (d.isNegative || d.inSeconds < 60) {
      return 'Kurang dari 1 menit';
    }
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    if (hours > 0 && minutes > 0) {
      return '$hours jam $minutes menit lagi';
    }
    if (hours > 0) {
      return '$hours jam lagi';
    }
    return '$minutes menit lagi';
  }

  /// Format sisa waktu ringkas untuk Papan TV: `sisa 1 jam 8 menit`, `sisa 38 menit`, atau `sisa 25 detik`.
  static String formatBoardRemaining(Duration d) {
    if (d.isNegative || d.inSeconds <= 0) {
      return 'segera selesai';
    }
    if (d.inSeconds < 60) {
      return 'sisa ${d.inSeconds} detik';
    }
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    if (hours > 0 && minutes > 0) {
      return 'sisa $hours jam $minutes menit';
    }
    if (hours > 0) {
      return 'sisa $hours jam';
    }
    return 'sisa $minutes menit';
  }

  /// Daftar semua kunci tanggal (`yyyy-MM-dd`) yang tercakup dari [mulai] sampai [selesai] dalam WIB.
  static List<String> coveredHolidayKeys(DateTime mulai, DateTime selesai) {
    final wStart = toWib(mulai);
    final wEnd = toWib(selesai);
    var cursor = DateTime.utc(wStart.year, wStart.month, wStart.day);
    final last = DateTime.utc(wEnd.year, wEnd.month, wEnd.day);
    final keys = <String>[];
    while (!cursor.isAfter(last)) {
      final y = cursor.year.toString().padLeft(4, '0');
      final m = cursor.month.toString().padLeft(2, '0');
      final d = cursor.day.toString().padLeft(2, '0');
      keys.add('$y-$m-$d');
      cursor = cursor.add(const Duration(days: 1));
    }
    return keys;
  }
}
