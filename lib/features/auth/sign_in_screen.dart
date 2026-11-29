import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/env.dart';
import '../../app/providers.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';

/// Google (Android + iOS) and Apple (iOS) sign-in via Firebase Auth's native provider flows.
/// In dev builds an email sign-in against the Auth emulator is offered too.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on FirebaseAuthException catch (e) {
      if (mounted && e.code != 'web-context-canceled' && e.code != 'canceled') {
        showSnack(context, e.message ?? e.code);
      }
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() => _run(() async {
        final provider = GoogleAuthProvider()..addScope('email');
        await ref.read(authProvider).signInWithProvider(provider);
      });

  Future<void> _apple() => _run(() async {
        final provider = AppleAuthProvider()
          ..addScope('email')
          ..addScope('name');
        await ref.read(authProvider).signInWithProvider(provider);
      });

  Future<void> _devEmail() => _run(() async {
        final auth = ref.read(authProvider);
        const email = 'owner@mefinon.dev';
        const password = 'mefinon-dev';
        try {
          await auth.signInWithEmailAndPassword(email: email, password: password);
        } on FirebaseAuthException catch (e) {
          if (e.code == 'user-not-found' || e.code == 'invalid-credential' || e.code == 'INVALID_LOGIN_CREDENTIALS') {
            await auth.createUserWithEmailAndPassword(email: email, password: password);
          } else {
            rethrow;
          }
        }
      });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            const Spacer(),
            Icon(Icons.account_balance_wallet_rounded, size: 80, color: t.colorScheme.primary),
            const SizedBox(height: 16),
            Text('MeFinon', style: t.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(s.tagline, style: t.textTheme.bodyLarge, textAlign: TextAlign.center),
            const Spacer(),
            if (_busy) const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _busy ? null : _google,
              icon: const Icon(Icons.login),
              label: Text(s.signInWithGoogle),
            ),
            if (Platform.isIOS) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: _busy ? null : _apple,
                icon: const Icon(Icons.apple),
                label: Text(s.signInWithApple),
              ),
            ],
            if (Env.isDev) ...[
              const SizedBox(height: 12),
              TextButton(onPressed: _busy ? null : _devEmail, child: Text(s.signInDev)),
            ],
            const SizedBox(height: 24),
            Text(s.privacyNote, style: t.textTheme.bodySmall, textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}
