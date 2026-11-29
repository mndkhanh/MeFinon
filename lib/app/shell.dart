import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:local_auth/local_auth.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../features/capture/capture_service.dart';
import '../features/capture/capture_sheet.dart';
import '../l10n/strings.dart';
import 'env.dart';
import 'providers.dart';

/// Bottom navigation with the capture button in the middle, plus app-wide background duties:
/// offline queue flushing, push token registration, share-sheet intake and the app lock.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _conn;
  StreamSubscription<List<SharedMediaFile>>? _share;
  StreamSubscription<RemoteMessage>? _openedMsg;
  bool _locked = false;
  bool _authenticating = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = ref.read(settingsProvider).appLock;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_locked) _unlock();
      _setup();
    });
  }

  void _setup() {
    // Retry queued captures whenever connectivity returns.
    _conn = Connectivity().onConnectivityChanged.listen((r) async {
      if (r.any((c) => c != ConnectivityResult.none)) {
        await ref.read(captureServiceProvider.notifier).flush();
      }
    });
    unawaited(ref.read(captureServiceProvider.notifier).flush());
    unawaited(_registerPush());
    _listenShare();
  }

  Future<void> _registerPush() async {
    if (Env.isDev) return; // FCM is not emulated.
    try {
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      // getToken/onTokenRefresh are deprecated in favour of FID-based register(), but the Admin SDK's
      // sendEachForMulticast (functions/src/lib/notify.ts) still targets registration tokens.
      // ignore: deprecated_member_use
      final token = await fm.getToken();
      if (token != null) await ref.read(repoProvider).addFcmToken(token);
      // ignore: deprecated_member_use
      fm.onTokenRefresh.listen((t) => ref.read(repoProvider).addFcmToken(t));
      final initial = await fm.getInitialMessage();
      if (initial != null) _openRoute(initial.data['route']);
      _openedMsg = FirebaseMessaging.onMessageOpenedApp.listen((m) => _openRoute(m.data['route']));
      FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        if (n != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(n.title ?? n.body ?? ''),
            action: m.data['route'] == null ? null : SnackBarAction(label: S.of(context).view, onPressed: () => _openRoute(m.data['route'])),
          ));
        }
      });
    } catch (e) {
      debugPrint('push setup failed: $e');
    }
  }

  void _openRoute(Object? route) {
    if (route is String && route.startsWith('/') && mounted) context.push(route);
  }

  /// "Share to MeFinon" from gallery/banking apps (F-CAP-8): images become screenshot imports,
  /// text goes to quick add.
  void _listenShare() {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    Future<void> handle(List<SharedMediaFile> files) async {
      if (files.isEmpty || !mounted) return;
      final images = files.where((f) => f.type == SharedMediaType.image).map((f) => File(f.path)).where((f) => f.existsSync()).toList();
      final text = files.where((f) => f.type == SharedMediaType.text || f.type == SharedMediaType.url).map((f) => f.path).join(' ').trim();
      unawaited(ReceiveSharingIntent.instance.reset());
      if (images.isNotEmpty) {
        final r = await ref.read(captureServiceProvider.notifier).capture(images.take(5).toList(), kind: 'screenshot');
        if (!mounted) return;
        if (r.receiptId != null) {
          context.push('/review/${r.receiptId}');
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.of(context).savedOffline)));
        }
      } else if (text.isNotEmpty) {
        context.push('/quick-add?text=${Uri.encodeComponent(text)}');
      }
    }

    try {
      ReceiveSharingIntent.instance.getInitialMedia().then(handle);
      _share = ReceiveSharingIntent.instance.getMediaStream().listen(handle);
    } catch (e) {
      debugPrint('share intent unavailable: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lockOn = ref.read(settingsProvider).appLock;
    if (state == AppLifecycleState.paused) _pausedAt = DateTime.now();
    if (state == AppLifecycleState.resumed && lockOn && !_authenticating) {
      // Re-lock after 60 s in the background.
      if (_pausedAt != null && DateTime.now().difference(_pausedAt!) > const Duration(seconds: 60)) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_authenticating) return;
    _authenticating = true;
    try {
      final ok = await LocalAuthentication().authenticate(localizedReason: S.of(context).lockReason);
      if (ok && mounted) setState(() => _locked = false);
    } catch (_) {
      // Device has no credential anymore: don't trap the user.
      if (mounted) setState(() => _locked = false);
    } finally {
      _authenticating = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _conn?.cancel();
    _share?.cancel();
    _openedMsg?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final idx = widget.shell.currentIndex;
    // Slot 2 is the capture button, not a branch.
    int toNav(int branch) => branch >= 2 ? branch + 1 : branch;
    int toBranch(int nav) => nav > 2 ? nav - 1 : nav;

    final scaffold = Scaffold(
      body: Column(children: [
        const SafeArea(bottom: false, child: PendingCapturesBanner()),
        Expanded(child: widget.shell),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: toNav(idx),
        onDestinationSelected: (i) {
          if (i == 2) {
            showCaptureSheet(context);
            return;
          }
          final b = toBranch(i);
          widget.shell.goBranch(b, initialLocation: b == idx);
        },
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: s.home),
          NavigationDestination(icon: const Icon(Icons.receipt_long_outlined), selectedIcon: const Icon(Icons.receipt_long), label: s.transactions),
          NavigationDestination(
            icon: CircleAvatar(
              radius: 22,
              backgroundColor: Theme.of(context).colorScheme.primary,
              child: Icon(Icons.add, color: Theme.of(context).colorScheme.onPrimary),
            ),
            label: s.add,
          ),
          NavigationDestination(icon: const Icon(Icons.pie_chart_outline), selectedIcon: const Icon(Icons.pie_chart), label: s.plan),
          NavigationDestination(icon: const Icon(Icons.menu), label: s.more),
        ],
      ),
    );

    if (!_locked) return scaffold;
    return Stack(children: [
      scaffold,
      Positioned.fill(
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.lock_outline, size: 64, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text(s.locked, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: _unlock, icon: const Icon(Icons.fingerprint), label: Text(s.unlock)),
            ]),
          ),
        ),
      ),
    ]);
  }
}
