import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../home/home_shell.dart';
import '../store/models/store_access.dart';
import '../store/repositories/store_access_repository.dart';
import '../store/store_access_scope.dart';
import 'login_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;

    return StreamBuilder<AuthState>(
      initialData: AuthState(
        AuthChangeEvent.initialSession,
        auth.currentSession,
      ),
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final session = snapshot.data?.session;
        if (session != null) {
          return const _StoreAccessGate();
        }

        return const LoginScreen();
      },
    );
  }
}

class _StoreAccessGate extends StatefulWidget {
  const _StoreAccessGate();

  @override
  State<_StoreAccessGate> createState() => _StoreAccessGateState();
}

class _StoreAccessGateState extends State<_StoreAccessGate> {
  final _repository = StoreAccessRepository();
  StoreAccess? _access;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadAccess();
  }

  Future<void> _loadAccess() async {
    setState(() {
      _access = null;
      _errorMessage = null;
    });

    try {
      final access = await _repository.fetchAccess();
      if (!mounted) return;
      setState(() => _access = access);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    if (access != null) {
      return StoreAccessScope(
        access: access,
        child: HomeShell(access: access),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_sharp,
                    size: 48,
                    color: AppColors.signalRed,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Akses warung belum tersedia.\n$_errorMessage',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: _loadAccess,
                    child: const Text('COBA LAGI'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Supabase.instance.client.auth.signOut(),
                    child: const Text('KELUAR'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(color: AppColors.ink),
      ),
    );
  }
}
