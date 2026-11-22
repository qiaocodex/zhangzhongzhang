import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/biometric_service.dart';
import '../core/l10n.dart';
import 'common.dart';

class AppLockGate extends StatefulWidget {
  final Widget child;

  const AppLockGate({super.key, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  bool unlocked = false;
  bool checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_unlockIfNeeded());
    });
  }

  Future<void> _unlockIfNeeded() async {
    if (!mounted || unlocked || checking) return;
    final store = context.read<AppStore>();
    if (!store.settings.requireBiometric) return;
    setState(() => checking = true);
    try {
      final service = context.read<BiometricService>();
      final l10n = L10n.of(context);
      final ok = await service.unlock(l10n.t('biometric_reason'));
      if (mounted) setState(() => unlocked = ok);
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    if (!store.settings.requireBiometric || unlocked) {
      return widget.child;
    }
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SurfaceCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const AppLogo(size: 64),
                    const SizedBox(height: 18),
                    Text(
                      l10n.t('biometric_lock_title'),
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.t('biometric_lock_desc'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.6,
                        ),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: checking ? null : _unlockIfNeeded,
                      icon: const Icon(Icons.fingerprint_rounded, size: 20),
                      label: Text(l10n.t('biometric_unlock')),
                    ),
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
