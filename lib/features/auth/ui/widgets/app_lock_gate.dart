import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../provider/auth_provider.dart';
import '../../provider/biometric_provider.dart';
import '../pages/lock_screen.dart';

/// Envolve a aplicação e apresenta o bloqueio biométrico quando necessário.
class AppLockGate extends ConsumerStatefulWidget {
  /// Cria o gate de bloqueio em torno de [child].
  const AppLockGate({required this.child, super.key});

  /// Conteúdo da aplicação protegido pelo bloqueio.
  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  bool _wasUnauthenticated = false;
  bool _hasPromptedForCurrentLock = false;
  bool _isInBackground = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    final auth = ref.read(authControllerProvider);
    final bio = ref.read(biometricLockProvider);

    if (state == AppLifecycleState.paused) {
      _isInBackground = true;
      if (auth.isAuthenticated && bio.isEnabled && !bio.isAuthenticating) {
        ref.read(biometricLockProvider.notifier).lock();
        _hasPromptedForCurrentLock = false;
      }
      return;
    }

    if (state == AppLifecycleState.resumed) {
      _isInBackground = false;
      if (auth.isAuthenticated &&
          bio.isEnabled &&
          bio.isLocked &&
          !bio.isAuthenticating &&
          !_hasPromptedForCurrentLock) {
        _hasPromptedForCurrentLock = true;
        _scheduleUnlockPrompt();
      }
    }
  }

  void _scheduleUnlockPrompt() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(biometricLockProvider.notifier).unlock());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (next.status == AuthStatus.unauthenticated) {
        _wasUnauthenticated = true;
        _hasPromptedForCurrentLock = false;
        ref.read(biometricLockProvider.notifier).resetLock();
      } else if (next.status == AuthStatus.authenticated &&
          _wasUnauthenticated) {
        _wasUnauthenticated = false;
        ref.read(biometricLockProvider.notifier).resetLock();
      }
    });

    ref.listen<BiometricLockState>(biometricLockProvider, (previous, next) {
      if (!next.isLocked) {
        _hasPromptedForCurrentLock = false;
      }
    });

    final authState = ref.watch(authControllerProvider);
    final bioState = ref.watch(biometricLockProvider);

    final showLoadingOverlay = authState.isAuthenticated && bioState.isLoading;
    final showLockOverlay = authState.isAuthenticated &&
        !bioState.isLoading &&
        bioState.isEnabled &&
        bioState.isLocked;

    if (!_isInBackground &&
        showLockOverlay &&
        !bioState.isAuthenticating &&
        !_hasPromptedForCurrentLock) {
      _hasPromptedForCurrentLock = true;
      _scheduleUnlockPrompt();
    }

    return Stack(
      children: [
        ExcludeSemantics(
          excluding: showLoadingOverlay || showLockOverlay,
          child: IgnorePointer(
            ignoring: showLoadingOverlay || showLockOverlay,
            child: widget.child,
          ),
        ),
        if (showLoadingOverlay)
          const Positioned.fill(
            child: Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
          ),
        if (showLockOverlay)
          const Positioned.fill(
            child: LockScreen(),
          ),
      ],
    );
  }
}
