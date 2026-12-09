import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/theme.dart';
import 'features/auth/data/auth_notifier.dart';
import 'features/auth/presentation/login_screen.dart';
import 'features/auth/presentation/register_screen.dart';
import 'features/targets/presentation/screens/target_list_screen.dart';

class PulseCheckApp extends ConsumerStatefulWidget {
  const PulseCheckApp({super.key});

  @override
  ConsumerState<PulseCheckApp> createState() => _PulseCheckAppState();
}

class _PulseCheckAppState extends ConsumerState<PulseCheckApp> {
  bool _showRegister = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(authNotifierProvider.notifier).restoreSession());
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider);

    return MaterialApp(
      title: 'PulseCheck',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: _buildHome(auth),
    );
  }

  Widget _buildHome(AuthState auth) {
    switch (auth.status) {
      case AuthStatus.unauthenticated:
      case AuthStatus.authenticating:
      case AuthStatus.error:
        return _showRegister
            ? RegisterScreen(onGoToLogin: () => setState(() => _showRegister = false))
            : LoginScreen(onGoToRegister: () => setState(() => _showRegister = true));
      case AuthStatus.authenticated:
        return const TargetListScreen();
    }
  }
}
