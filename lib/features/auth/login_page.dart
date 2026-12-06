import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/validators.dart';
import '../../data/repositories/auth_repo.dart';
import '../settings/theme_settings_sheet.dart';

/// Layar Login memakai NIP sesuai G3(1) dan G5.3:
/// - Latar #F6FBFB (Teal Sejuk), logo di atas, judul & subjudul instansi.
/// - Kolom NIP dan Kata sandi (ikon mata), tombol Masuk penuh lebar.
/// - Scroll + padding aman sehingga keyboard tidak menutupi tombol.
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  static const _demoAccounts = [
    ('Superadmin', '198001012005011001', 'Password123!'),
    ('Admin', '198202022006042002', 'Password123!'),
    ('Pemohon 1', '199003032015031003', 'Password123!'),
    ('Pemohon 2', '199204042018012004', 'Password123!'),
    ('Layar TV', 'tvfrontoffice', 'DisplayTV123!'),
  ];

  final _formKey = GlobalKey<FormState>();
  final _nipController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // Isi otomatis akun Superadmin demo agar siap langsung klik Masuk (keperluan demo/tugas).
    _nipController.text = _demoAccounts.first.$2;
    _passwordController.text = _demoAccounts.first.$3;
  }

  void _fillDemoAccount(String nip, String password) {
    setState(() {
      _nipController.text = nip;
      _passwordController.text = password;
      _errorMessage = null;
    });
  }

  @override
  void dispose() {
    _nipController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorMessage = null);

    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);
    try {
      final user = await ref.read(authRepoProvider).signInWithNip(
            nip: _nipController.text.trim(),
            password: _passwordController.text,
          );
      HapticFeedback.lightImpact();
      if (!mounted) return;
      if (user.role.isDisplay) {
        context.go('/papan');
      } else {
        context.go('/ruangan');
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Gagal terhubung ke layanan autentikasi. Coba beberapa saat lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  24,
                  32,
                  24,
                  24 + MediaQuery.viewInsetsOf(context).bottom * 0.25,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: scheme.primary.withValues(alpha: 0.14),
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: Image.asset(
                              'assets/images/logo_bkn.png',
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => ColoredBox(
                                color: scheme.primary,
                                child: Icon(
                                  Icons.meeting_room_rounded,
                                  size: 44,
                                  color: scheme.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Jadwal Ruangan',
                        textAlign: TextAlign.center,
                        style: textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Kantor Regional II BKN Surabaya',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 32),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Masuk dengan NIP',
                                  style: textTheme.titleLarge,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Gunakan NIP dan kata sandi yang diberikan Pranata Komputer.',
                                  style: textTheme.bodySmall,
                                ),
                                const SizedBox(height: 20),
                                if (_errorMessage != null) ...[
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: scheme.errorContainer,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          Icons.error_outline_rounded,
                                          color: scheme.onErrorContainer,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            _errorMessage!,
                                            style: textTheme.bodySmall?.copyWith(
                                              color: scheme.onErrorContainer,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                ],
                                TextFormField(
                                  controller: _nipController,
                                  keyboardType: TextInputType.text,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.username],
                                  validator: AppValidators.validateNip,
                                  decoration: const InputDecoration(
                                    labelText: 'NIP / ID Akun',
                                    hintText: 'Contoh: 199001012015031001',
                                    prefixIcon: Icon(Icons.badge_outlined),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _passwordController,
                                  obscureText: _obscurePassword,
                                  textInputAction: TextInputAction.done,
                                  autofillHints: const [AutofillHints.password],
                                  validator: AppValidators.validatePassword,
                                  onFieldSubmitted: (_) => _submit(),
                                  decoration: InputDecoration(
                                    labelText: 'Kata Sandi',
                                    prefixIcon:
                                        const Icon(Icons.lock_outline_rounded),
                                    suffixIcon: IconButton(
                                      tooltip: _obscurePassword
                                          ? 'Tampilkan kata sandi'
                                          : 'Sembunyikan kata sandi',
                                      onPressed: () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 24),
                                FilledButton(
                                  onPressed: _submitting ? null : _submit,
                                  child: _submitting
                                      ? SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: scheme.onPrimary,
                                          ),
                                        )
                                      : const Text('Masuk'),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Menu cepat login (isi otomatis ID & kata sandi):',
                                  style: textTheme.bodySmall,
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: _demoAccounts.map((acc) {
                                    final selected =
                                        _nipController.text.trim() == acc.$2;
                                    return ChoiceChip(
                                      label: Text(acc.$1),
                                      selected: selected,
                                      onSelected: (_) =>
                                          _fillDemoAccount(acc.$2, acc.$3),
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 8),
                                Builder(
                                  builder: (_) {
                                    final active = _demoAccounts
                                        .where(
                                          (a) =>
                                              a.$2 ==
                                              _nipController.text.trim(),
                                        )
                                        .firstOrNull;
                                    if (active == null) {
                                      return const SizedBox.shrink();
                                    }
                                    return Text(
                                      'ID: ${active.$2}  •  Sandi: ${active.$3}',
                                      style: textTheme.bodySmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                        fontSize: 12,
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Lupa kata sandi? Hubungi Subbag Umum / Pranata Komputer untuk reset akun.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                tooltip: 'Ubah tema & mode',
                onPressed: () => showThemeSettingsSheet(context),
                icon: const Icon(Icons.palette_outlined),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
