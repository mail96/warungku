import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_links.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoginMode = true;
  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isLoading) return;

    setState(() => _isLoading = true);
    final auth = Supabase.instance.client.auth;
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    try {
      if (_isLoginMode) {
        await auth.signInWithPassword(email: email, password: password);
      } else {
        final res = await auth.signUp(email: email, password: password);
        if (!mounted) return;
        if (res.session == null) {
          _showMessage(
            'Pendaftaran berhasil. Periksa email konfirmasi sebelum masuk.',
          );
          setState(() => _isLoginMode = true);
        }
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      _showMessage(_mapAuthError(e.message), isError: true);
    } catch (_) {
      if (!mounted) return;
      _showMessage(
        'Gagal terhubung ke server. Periksa koneksi internet Anda.',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _mapAuthError(String rawMessage) {
    final msg = rawMessage.toLowerCase();
    if (msg.contains('invalid login credentials')) {
      return 'Email atau kata sandi salah.';
    }
    if (msg.contains('user already registered')) {
      return 'Email ini sudah terdaftar. Silakan masuk.';
    }
    if (msg.contains('password should be at least')) {
      return 'Kata sandi minimal 6 karakter.';
    }
    return rawMessage;
  }

  void _showMessage(String text, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: isError ? AppColors.signalRed : AppColors.ink,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.asset(
                          'assets/logo_warung.jpg',
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          color: AppColors.signalRed,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'SISTEM OPERASIONAL WARUNG',
                          style: AppTheme.sectionLabel,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _isLoginMode ? 'Masuk\nAkun Toko.' : 'Daftar\nAkun Baru.',
                      style: const TextStyle(
                        fontSize: 36,
                        height: 1.05,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.2,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Kontrol stok sembako kritis dan hitung laba bersih harian secara presisi.',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: AppColors.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Divider(color: AppColors.ink, thickness: 1.5),
                    const SizedBox(height: 24),
                    Text('EMAIL PEMILIK', style: AppTheme.sectionLabel),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'contoh@warung.id',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Email wajib diisi';
                        }
                        if (!value.contains('@')) {
                          return 'Format email tidak valid';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 18),
                    Text('KATA SANDI', style: AppTheme.sectionLabel),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: 'Minimal 6 karakter',
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(
                                () => _obscurePassword = !_obscurePassword);
                          },
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Kata sandi wajib diisi';
                        }
                        if (value.length < 6) {
                          return 'Minimal 6 karakter';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _isLoading ? null : _submit,
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.surface,
                              ),
                            )
                          : Text(_isLoginMode ? 'MASUK KE KASIR' : 'BUAT AKUN'),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: _isLoading
                          ? null
                          : () {
                              setState(() => _isLoginMode = !_isLoginMode);
                            },
                      child: Text(
                        _isLoginMode
                            ? 'BELUM PUNYA AKUN? DAFTAR'
                            : 'SUDAH PUNYA AKUN? MASUK',
                      ),
                    ),
                    if (kIsWeb) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _isLoading
                            ? null
                            : () async {
                                final opened =
                                    await AppLinks.openLatestApkRelease();
                                if (!opened && mounted) {
                                  _showMessage(
                                    'Gagal membuka tautan unduhan APK.',
                                    isError: true,
                                  );
                                }
                              },
                        icon: const Icon(Icons.download_sharp, size: 18),
                        label: const Text('UNDUH APLIKASI ANDROID (.APK)'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
