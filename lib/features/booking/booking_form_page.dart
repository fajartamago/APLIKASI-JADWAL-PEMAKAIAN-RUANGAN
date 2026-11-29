import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/conflict.dart';
import '../../core/utils/datetime_utils.dart';
import '../../core/utils/responsive.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/room.dart';
import '../../data/models/schedule_slot.dart';
import '../../data/repositories/admin_repo.dart';
import '../../data/repositories/auth_repo.dart';
import '../../data/repositories/booking_repo.dart';
import '../../data/repositories/room_repo.dart';
import '../../data/repositories/schedule_repo.dart';

enum RecurrenceMode { tidak, mingguan, bulanan }

/// Form Permohonan Peminjaman Ruangan (Bagian G3.4, G5.3, G5.4):
/// - Ponsel (< 600 dp): 3 langkah (1 Waktu, 2 Kegiatan, 3 Tinjau) dengan tombol bawah melekat.
/// - Tablet/Desktop (>= 600 dp): 1 halaman terstruktur.
/// - Pengecekan bentrok langsung (debounce 400 ms) terhadap `schedule` + validasi R4.
/// - Mendukung lintas hari, kegiatan berulang, unggah lampiran, dan ajukan ulang revisi.
class BookingFormPage extends ConsumerStatefulWidget {
  const BookingFormPage({
    super.key,
    required this.roomId,
    this.initialStart,
    this.initialEnd,
    this.resubmitBookingId,
  });

  final String roomId;
  final DateTime? initialStart;
  final DateTime? initialEnd;
  final String? resubmitBookingId;

  @override
  ConsumerState<BookingFormPage> createState() => _BookingFormPageState();
}

class _BookingFormPageState extends ConsumerState<BookingFormPage> {
  static const List<String> _kebutuhanOptions = [
    'Proyektor / LCD',
    'Sound System & Mic',
    'Konsumsi / Snack',
    'Video Conference',
    'Penataan Kursi / Layout',
    'Dokumentasi',
  ];

  final _judulCtrl = TextEditingController();
  final _deskripsiCtrl = TextEditingController();

  late DateTime _mulai;
  late DateTime _selesai;
  int _jumlahPeserta = 10;
  final Set<String> _kebutuhan = {};
  RecurrenceMode _recurrence = RecurrenceMode.tidak;
  late DateTime _recurrenceUntil;

  String? _lampiranUrl;
  String? _lampiranName;
  bool _uploadingAttachment = false;

  int _step = 0; // 0: Waktu, 1: Kegiatan, 2: Tinjau
  bool _checkingConflict = false;
  ScheduleSlot? _lockingConflict;
  ScheduleSlot? _pendingOverlap;
  String? _r4Error;
  Timer? _debounce;

  bool _submitting = false;
  bool _submittedSuccess = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    final nowUtc = DateTime.now().toUtc();
    _mulai = widget.initialStart ?? nowUtc;
    _selesai = widget.initialEnd ?? _mulai.add(const Duration(hours: 1));
    _recurrenceUntil = _mulai.add(const Duration(days: 28));

    if (widget.resubmitBookingId != null) {
      _loadRevisionBooking(widget.resubmitBookingId!);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleCheck());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _judulCtrl.dispose();
    _deskripsiCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRevisionBooking(String bookingId) async {
    final existing = await ref.read(bookingRepoProvider).getBooking(bookingId);
    if (existing == null || !mounted) return;
    setState(() {
      _judulCtrl.text = existing.judul;
      _deskripsiCtrl.text = existing.deskripsi;
      _mulai = existing.mulai;
      _selesai = existing.selesai;
      _jumlahPeserta = existing.jumlahPeserta;
      _kebutuhan
        ..clear()
        ..addAll(existing.kebutuhan);
      _lampiranUrl = existing.lampiranUrl;
    });
    _scheduleCheck();
  }

  /// Menghasilkan daftar rentang jadwal (1 bila tidak berulang, >1 bila mingguan/bulanan).
  List<({DateTime mulai, DateTime selesai})> _generateOccurrences() {
    if (_recurrence == RecurrenceMode.tidak ||
        widget.resubmitBookingId != null) {
      return [(mulai: _mulai, selesai: _selesai)];
    }

    final duration = _selesai.difference(_mulai);
    final result = <({DateTime mulai, DateTime selesai})>[];
    var cursorWib = DateTimeUtils.toWib(_mulai);
    final untilEnd = DateTimeUtils.endOfWibDay(_recurrenceUntil);

    for (var i = 0; i < 24; i++) {
      final startUtc = DateTimeUtils.fromWib(
        cursorWib.year,
        cursorWib.month,
        cursorWib.day,
        cursorWib.hour,
        cursorWib.minute,
      );
      if (startUtc.isAfter(untilEnd)) break;
      result.add((mulai: startUtc, selesai: startUtc.add(duration)));
      if (_recurrence == RecurrenceMode.mingguan) {
        cursorWib = cursorWib.add(const Duration(days: 7));
      } else {
        cursorWib = DateTime.utc(
          cursorWib.year,
          cursorWib.month + 1,
          cursorWib.day,
          cursorWib.hour,
          cursorWib.minute,
        );
      }
    }
    return result.isEmpty ? [(mulai: _mulai, selesai: _selesai)] : result;
  }

  /// Pengecekan bentrok langsung dengan debounce 400 ms sesuai Bagian G3.4.
  void _scheduleCheck() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _runValidationAndCheck);
  }

  Future<void> _runValidationAndCheck() async {
    if (!mounted) return;
    final room = ref.read(roomDetailProvider(widget.roomId)).asData?.value;
    final settings =
        ref.read(appSettingsProvider).asData?.value ?? const AppSettings();
    final holidays =
        ref.read(holidaysProvider).asData?.value ?? const <Holiday>[];
    final user = ref.read(currentUserProvider).asData?.value;
    final myBookings =
        ref.read(myBookingsProvider).asData?.value ?? const [];

    if (room == null) return;

    final holidayMap = {for (final h in holidays) h.id: h.nama};
    final activeCount = myBookings
        .where(
          (b) =>
              b.statusEnum.isActiveTab && b.id != widget.resubmitBookingId,
        )
        .length;

    final occurrences = _generateOccurrences();
    String? r4Error;
    for (var i = 0; i < occurrences.length; i++) {
      final occ = occurrences[i];
      final res = AppValidators.validateBookingR4(
        mulai: occ.mulai,
        selesai: occ.selesai,
        jamBuka: room.jamBuka,
        jamTutup: room.jamTutup,
        minLeadHours: settings.minLeadHours,
        maxDurasiJam: settings.maxDurasiJam,
        maxAktifPerPemohon: settings.maxAktifPerPemohon,
        activeBookingsCount: activeCount + i,
        holidayNames: holidayMap,
        jumlahPeserta: _jumlahPeserta,
        roomCapacity: room.kapasitas,
        bypassLeadTime: user?.role.isAdmin ?? false,
      );
      if (!res.isValid) {
        r4Error = res.message;
        break;
      }
    }

    setState(() {
      _r4Error = r4Error;
      _checkingConflict = true;
    });

    try {
      final firstStart = occurrences.first.mulai;
      final lastEnd = occurrences.last.selesai;
      final slots = await ref.read(scheduleRepoProvider).fetchRoomSlots(
            roomId: widget.roomId,
            rangeStart: firstStart.subtract(const Duration(days: 1)),
            rangeEnd: lastEnd.add(const Duration(days: 1)),
          );

      ScheduleSlot? locking;
      ScheduleSlot? pending;
      for (final occ in occurrences) {
        final locks = ConflictUtils.findLockingConflicts(
          existingSlots: slots,
          roomId: widget.roomId,
          mulai: occ.mulai,
          selesai: occ.selesai,
          excludeId: widget.resubmitBookingId,
        );
        if (locks.isNotEmpty) {
          locking = locks.first;
          break;
        }
        final pends = ConflictUtils.findPendingOverlaps(
          existingSlots: slots,
          roomId: widget.roomId,
          mulai: occ.mulai,
          selesai: occ.selesai,
          excludeId: widget.resubmitBookingId,
        );
        if (pends.isNotEmpty && pending == null) {
          pending = pends.first;
        }
      }

      if (mounted) {
        setState(() {
          _lockingConflict = locking;
          _pendingOverlap = pending;
          _checkingConflict = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _checkingConflict = false);
    }
  }

  bool get _hasBlockingIssue =>
      _lockingConflict != null || _r4Error != null || _checkingConflict;

  Future<void> _pickDateTime({required bool isStart}) async {
    final currentWib = DateTimeUtils.toWib(isStart ? _mulai : _selesai);
    final initialDate =
        DateTime(currentWib.year, currentWib.month, currentWib.day);

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2025, 1, 1),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      locale: const Locale('id', 'ID'),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime:
          TimeOfDay(hour: currentWib.hour, minute: currentWib.minute),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (pickedTime == null || !mounted) return;

    final selectedUtc = DateTimeUtils.fromWib(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    HapticFeedback.selectionClick();
    setState(() {
      if (isStart) {
        _mulai = selectedUtc;
        if (!_selesai.isAfter(_mulai)) {
          _selesai = _mulai.add(const Duration(hours: 2));
        }
      } else {
        _selesai = selectedUtc;
      }
    });
    _scheduleCheck();
  }

  Future<void> _pickAttachment() async {
    final user = ref.read(currentUserProvider).asData?.value;
    if (user == null) return;

    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (files.isEmpty) return;
    final file = files.first;
    final bytes = await file.readAsBytes();

    setState(() => _uploadingAttachment = true);
    try {
      final ext = (file.extension ?? '').toLowerCase();
      final contentType = ext == 'pdf'
          ? 'application/pdf'
          : (ext == 'png' ? 'image/png' : 'image/jpeg');
      final url = await ref.read(bookingRepoProvider).uploadAttachment(
            uid: user.uid,
            bytes: bytes,
            fileName: file.name,
            contentType: contentType,
          );
      if (mounted) {
        setState(() {
          _lampiranUrl = url;
          _lampiranName = file.name;
          _uploadingAttachment = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _uploadingAttachment = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengunggah lampiran: $e')),
        );
      }
    }
  }

  Future<void> _submit() async {
    setState(() => _submitError = null);
    if (_judulCtrl.text.trim().isEmpty) {
      setState(() => _submitError = 'Judul kegiatan wajib diisi.');
      return;
    }

    await _runValidationAndCheck();
    if (_hasBlockingIssue) return;

    setState(() => _submitting = true);
    try {
      final occurrences = _generateOccurrences();
      await ref.read(bookingRepoProvider).submitBooking(
            roomId: widget.roomId,
            judul: _judulCtrl.text.trim(),
            deskripsi: _deskripsiCtrl.text.trim(),
            jumlahPeserta: _jumlahPeserta,
            kebutuhan: _kebutuhan.toList(),
            mulai: occurrences.first.mulai,
            selesai: occurrences.first.selesai,
            lampiranUrl: _lampiranUrl,
            ulangRentang: occurrences.length > 1 ? occurrences : null,
            resubmitBookingId: widget.resubmitBookingId,
          );
      HapticFeedback.mediumImpact();
      if (mounted) {
        setState(() {
          _submitting = false;
          _submittedSuccess = true;
        });
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _submitError = e.message ?? 'Pengajuan ditolak oleh server.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _submitError = 'Gagal mengirim permohonan: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final roomAsync = ref.watch(roomDetailProvider(widget.roomId));
    final sizeClass = WindowSizeClass.of(context);

    if (_submittedSuccess) {
      return _buildSuccessView(context);
    }

    return roomAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Ajukan Peminjaman')),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: SkeletonBox(height: 180),
        ),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Ajukan Peminjaman')),
        body: EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Gagal memuat ruangan',
          subtitle: '$e',
        ),
      ),
      data: (room) {
        if (room == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Ajukan Peminjaman')),
            body: const EmptyState(
              icon: Icons.meeting_room_outlined,
              title: 'Ruangan tidak ditemukan',
            ),
          );
        }

        if (sizeClass.isCompact) {
          return _buildCompact3StepScaffold(context, room);
        }
        return _buildWideSinglePageScaffold(context, room);
      },
    );
  }

  Widget _buildSuccessView(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.4, end: 1.0),
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeOutBack,
                    builder: (_, val, child) => Transform.scale(
                      scale: val,
                      child: child,
                    ),
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: context.statusColors.tersediaBg,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 52,
                        color: context.statusColors.tersediaFg,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    widget.resubmitBookingId != null
                        ? 'Revisi Diajukan Ulang!'
                        : 'Permohonan Terkirim!',
                    textAlign: TextAlign.center,
                    style: textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Permohonan Anda berstatus Menunggu Persetujuan. Anda akan menerima notifikasi setelah pejabat menyetujui atau memberikan catatan.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => context.go('/permohonan'),
                      child: const Text('Lihat permohonan saya'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => context.go('/ruangan'),
                      child: const Text('Kembali ke Katalog'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Ponsel (< 600 dp): Form 3 langkah sesuai G5.3 dengan indikator langkah di atas.
  Widget _buildCompact3StepScaffold(BuildContext context, Room room) {
    final scheme = Theme.of(context).colorScheme;
    final canProceedStep0 = !_hasBlockingIssue;
    final canProceedStep1 = _judulCtrl.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.resubmitBookingId != null
              ? 'Ajukan Ulang Revisi'
              : 'Ajukan Peminjaman',
        ),
      ),
      body: Column(
        children: [
          // Indikator 3 langkah
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                _StepPill(index: 0, current: _step, label: '1. Waktu'),
                const SizedBox(width: 8),
                _StepPill(index: 1, current: _step, label: '2. Kegiatan'),
                const SizedBox(width: 8),
                _StepPill(index: 2, current: _step, label: '3. Tinjau'),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: switch (_step) {
                0 => _buildStep1Waktu(context, room),
                1 => _buildStep2Kegiatan(context, room),
                _ => _buildStep3Tinjau(context, room),
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Row(
            children: [
              if (_step > 0) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _step--),
                    child: const Text('Kembali'),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: _step < 2
                    ? FilledButton(
                        onPressed: (_step == 0 && !canProceedStep0) ||
                                (_step == 1 && !canProceedStep1)
                            ? null
                            : () => setState(() => _step++),
                        child: const Text('Lanjut'),
                      )
                    : FilledButton(
                        onPressed:
                            _submitting || _hasBlockingIssue ? null : _submit,
                        child: _submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Kirim Permohonan'),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tablet/Desktop (>= 600 dp): Form 1 halaman sesuai G5.4.
  Widget _buildWideSinglePageScaffold(BuildContext context, Room room) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.resubmitBookingId != null
              ? 'Ajukan Ulang Revisi'
              : 'Ajukan Peminjaman — ${room.nama}',
        ),
      ),
      body: CenteredContent(
        maxWidth: 920,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildStep1Waktu(context, room),
              const SizedBox(height: 24),
              _buildStep2Kegiatan(context, room),
              const SizedBox(height: 24),
              _buildStep3Tinjau(context, room),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _submitting ||
                        _hasBlockingIssue ||
                        _judulCtrl.text.trim().isEmpty
                    ? null
                    : _submit,
                icon: const Icon(Icons.send_rounded),
                label: Text(_submitting ? 'Mengirim...' : 'Kirim Permohonan'),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep1Waktu(BuildContext context, Room room) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final statusColors = context.statusColors;
    final occurrences = _generateOccurrences();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Ruangan terkunci
        Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: scheme.primaryContainer,
              child: Icon(
                Icons.meeting_room_outlined,
                color: scheme.onPrimaryContainer,
              ),
            ),
            title: Text(room.nama, style: textTheme.titleMedium),
            subtitle: Text(
              '${room.kode} • Kapasitas ${room.kapasitas} org • Jam operasional ${room.jamBuka}–${room.jamTutup} WIB',
              style: textTheme.bodySmall,
            ),
          ),
        ),
        const SizedBox(height: 16),

        Text('Waktu Pemakaian (WIB)', style: textTheme.titleMedium),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _DateTimePickerCard(
                label: 'Mulai',
                dateText: DateTimeUtils.formatDate(_mulai),
                timeText: '${DateTimeUtils.formatTimePrecise(_mulai)} WIB',
                onTap: () => _pickDateTime(isStart: true),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _DateTimePickerCard(
                label: 'Selesai',
                dateText: DateTimeUtils.formatDate(_selesai),
                timeText: '${DateTimeUtils.formatTimePrecise(_selesai)} WIB',
                onTap: () => _pickDateTime(isStart: false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(Icons.bolt_rounded, size: 16),
              label: const Text('Mulai sekarang'),
              onPressed: () {
                HapticFeedback.selectionClick();
                final dur = _selesai.isAfter(_mulai)
                    ? _selesai.difference(_mulai)
                    : const Duration(hours: 1);
                final nowUtc = DateTime.now().toUtc();
                setState(() {
                  _mulai = nowUtc;
                  _selesai = nowUtc.add(dur);
                });
                _scheduleCheck();
              },
            ),
            for (final preset in const [
              ('30 dtk', Duration(seconds: 30)),
              ('1 mnt', Duration(minutes: 1)),
              ('15 mnt', Duration(minutes: 15)),
              ('1 jam', Duration(hours: 1)),
              ('2 jam', Duration(hours: 2)),
            ])
              ChoiceChip(
                label: Text(preset.$1),
                selected: _selesai.difference(_mulai) == preset.$2,
                onSelected: (_) {
                  HapticFeedback.selectionClick();
                  setState(() => _selesai = _mulai.add(preset.$2));
                  _scheduleCheck();
                },
              ),
          ],
        ),
        const SizedBox(height: 14),

        // Banner pengecekan bentrok langsung (R1, R2, R3, R4)
        if (_checkingConflict)
          const LinearProgressIndicator()
        else if (_lockingConflict != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: statusColors.disetujuiBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: statusColors.disetujuiFg.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.event_busy_rounded, color: statusColors.disetujuiFg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Bentrok dengan ${_lockingConflict!.judul} '
                    '${DateTimeUtils.formatTimeRange(_lockingConflict!.mulai, _lockingConflict!.selesai)}. '
                    'Silakan pilih waktu lain.',
                    style: textTheme.bodySmall?.copyWith(
                      color: statusColors.disetujuiFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (_r4Error != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: statusColors.disetujuiBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded,
                    color: statusColors.disetujuiFg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _r4Error!,
                    style: textTheme.bodySmall?.copyWith(
                      color: statusColors.disetujuiFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          if (_pendingOverlap != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: statusColors.menungguBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.schedule_rounded, color: statusColors.menungguFg),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Catatan: Ada permohonan menunggu "${_pendingOverlap!.judul}" '
                      '(${DateTimeUtils.formatTimeRange(_pendingOverlap!.mulai, _pendingOverlap!.selesai)}). '
                      'Slot belum terkunci sehingga Anda tetap dapat mengajukan.',
                      style: textTheme.bodySmall?.copyWith(
                        color: statusColors.menungguFg,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: statusColors.tersediaBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle_outline_rounded,
                      color: statusColors.tersediaFg),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      occurrences.length > 1
                          ? '${occurrences.length} jadwal berulang tersedia dan siap diajukan.'
                          : 'Jadwal tersedia dan memenuhi ketentuan.',
                      style: textTheme.bodySmall?.copyWith(
                        color: statusColors.tersediaFg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],

        if (widget.resubmitBookingId == null) ...[
          const SizedBox(height: 18),
          Text('Pengulangan Jadwal', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Tidak berulang'),
                selected: _recurrence == RecurrenceMode.tidak,
                onSelected: (_) {
                  setState(() => _recurrence = RecurrenceMode.tidak);
                  _scheduleCheck();
                },
              ),
              ChoiceChip(
                label: const Text('Mingguan'),
                selected: _recurrence == RecurrenceMode.mingguan,
                onSelected: (_) {
                  setState(() => _recurrence = RecurrenceMode.mingguan);
                  _scheduleCheck();
                },
              ),
              ChoiceChip(
                label: const Text('Bulanan'),
                selected: _recurrence == RecurrenceMode.bulanan,
                onSelected: (_) {
                  setState(() => _recurrence = RecurrenceMode.bulanan);
                  _scheduleCheck();
                },
              ),
            ],
          ),
          if (_recurrence != RecurrenceMode.tidak) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: DateTimeUtils.toWib(_recurrenceUntil),
                  firstDate: DateTimeUtils.toWib(_mulai),
                  lastDate: DateTimeUtils.toWib(_mulai)
                      .add(const Duration(days: 180)),
                  locale: const Locale('id', 'ID'),
                );
                if (picked != null) {
                  setState(() {
                    _recurrenceUntil = DateTimeUtils.fromWib(
                      picked.year,
                      picked.month,
                      picked.day,
                      23,
                      59,
                    );
                  });
                  _scheduleCheck();
                }
              },
              icon: const Icon(Icons.event_repeat_rounded),
              label: Text(
                'Sampai tanggal: ${DateTimeUtils.formatDate(_recurrenceUntil)} (${occurrences.length}x)',
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildStep2Kegiatan(BuildContext context, Room room) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Detail Kegiatan', style: textTheme.titleMedium),
        const SizedBox(height: 12),
        TextField(
          controller: _judulCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Judul Kegiatan *',
            hintText: 'Contoh: Rapat Koordinasi Pokja Mutasi',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _deskripsiCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Deskripsi / Agenda Singkat',
            hintText: 'Opsional: ringkasan agenda kegiatan',
          ),
        ),
        const SizedBox(height: 16),

        // Stepper jumlah peserta +/- (G5.3)
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Jumlah Peserta', style: textTheme.titleMedium),
                      Text(
                        'Maksimal ${room.kapasitas} orang',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton.outlined(
                  tooltip: 'Kurangi peserta',
                  onPressed: _jumlahPeserta > 1
                      ? () {
                          setState(() => _jumlahPeserta--);
                          _scheduleCheck();
                        }
                      : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                SizedBox(
                  width: 48,
                  child: Text(
                    '$_jumlahPeserta',
                    textAlign: TextAlign.center,
                    style: textTheme.titleLarge,
                  ),
                ),
                IconButton.outlined(
                  tooltip: 'Tambah peserta',
                  onPressed: _jumlahPeserta < room.kapasitas
                      ? () {
                          setState(() => _jumlahPeserta++);
                          _scheduleCheck();
                        }
                      : null,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        Text('Kebutuhan Tambahan (opsional)', style: textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _kebutuhanOptions.map((item) {
            final sel = _kebutuhan.contains(item);
            return FilterChip(
              label: Text(item),
              selected: sel,
              onSelected: (v) {
                setState(() {
                  if (v) {
                    _kebutuhan.add(item);
                  } else {
                    _kebutuhan.remove(item);
                  }
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 16),

        // Lampiran surat (PDF / gambar, opsional)
        Text('Lampiran Surat / Undangan (opsional)',
            style: textTheme.titleMedium),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _uploadingAttachment ? null : _pickAttachment,
          icon: const Icon(Icons.attach_file_rounded),
          label: Text(
            _uploadingAttachment
                ? 'Mengunggah lampiran...'
                : (_lampiranName ??
                    (_lampiranUrl != null
                        ? 'Lampiran terunggah (ketuk untuk ganti)'
                        : 'Pilih berkas PDF atau gambar (maks. 5 MB)')),
          ),
        ),
        if (_lampiranUrl != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() {
                _lampiranUrl = null;
                _lampiranName = null;
              }),
              child: Text(
                'Hapus lampiran',
                style: TextStyle(color: scheme.error),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStep3Tinjau(BuildContext context, Room room) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final occurrences = _generateOccurrences();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Ringkasan Permohonan', style: textTheme.titleMedium),
        const SizedBox(height: 10),
        if (_submitError != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: scheme.errorContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _submitError!,
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onErrorContainer,
              ),
            ),
          ),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SummaryRow(label: 'Ruangan', value: '${room.nama} (${room.kode})'),
                _SummaryRow(
                  label: 'Waktu',
                  value: DateTimeUtils.formatDateTimeRange(_mulai, _selesai),
                ),
                if (occurrences.length > 1)
                  _SummaryRow(
                    label: 'Pengulangan',
                    value: '${occurrences.length} kali (${_recurrence.name})',
                  ),
                _SummaryRow(
                  label: 'Judul',
                  value: _judulCtrl.text.trim().isEmpty
                      ? '-'
                      : _judulCtrl.text.trim(),
                ),
                if (_deskripsiCtrl.text.trim().isNotEmpty)
                  _SummaryRow(
                    label: 'Deskripsi',
                    value: _deskripsiCtrl.text.trim(),
                  ),
                _SummaryRow(
                  label: 'Peserta',
                  value: '$_jumlahPeserta orang',
                ),
                if (_kebutuhan.isNotEmpty)
                  _SummaryRow(
                    label: 'Kebutuhan',
                    value: _kebutuhan.join(', '),
                  ),
                if (_lampiranUrl != null)
                  _SummaryRow(
                    label: 'Lampiran',
                    value: _lampiranName ?? 'Terlampir',
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill({
    required this.index,
    required this.current,
    required this.label,
  });

  final int index;
  final int current;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = index == current;
    final done = index < current;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: active
              ? scheme.primary
              : (done
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: active || done ? FontWeight.w700 : FontWeight.w500,
                color: active
                    ? scheme.onPrimary
                    : (done
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant),
              ),
        ),
      ),
    );
  }
}

class _DateTimePickerCard extends StatelessWidget {
  const _DateTimePickerCard({
    required this.label,
    required this.dateText,
    required this.timeText,
    required this.onTap,
  });

  final String label;
  final String dateText;
  final String timeText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: textTheme.bodySmall),
              const SizedBox(height: 6),
              Text(
                dateText,
                style: textTheme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 15, color: scheme.primary),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      timeText,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
