import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:local_auth/local_auth.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/env.dart';
import '../../app/providers.dart';
import '../../core/money.dart';
import '../../data/ai_service.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';
import 'data_tools.dart';

/// "More" tab (spec §9.8).
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String? _busy;

  Future<void> _export() async {
    final s = S.of(context);
    setState(() => _busy = s.exporting);
    try {
      final file = await exportAll(
        repo: ref.read(repoProvider),
        storage: ref.read(storageProvider),
        categories: ref.read(categoryMapProvider),
        accounts: ref.read(accountMapProvider),
      );
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'MeFinon export'));
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _recalc() async {
    final s = S.of(context);
    setState(() => _busy = s.recalculating);
    try {
      await ref.read(aiServiceProvider).recomputeStats();
      if (mounted) showSnack(context, s.recalculated);
    } catch (e) {
      if (mounted) showSnack(context, describeFunctionsError(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _toggleLock(bool v) async {
    final s = S.of(context);
    if (v) {
      final auth = LocalAuthentication();
      final supported = await auth.isDeviceSupported();
      if (!supported) {
        if (mounted) showSnack(context, s.lockUnsupported);
        return;
      }
      final ok = await auth.authenticate(localizedReason: s.lockReason);
      if (!ok) return;
    }
    await ref.read(settingsProvider.notifier).setAppLock(v);
  }

  Future<void> _deleteEverything() async {
    final s = S.of(context);
    if (!await confirmDialog(context, title: s.deleteAllTitle, message: s.deleteAllMessage, destructive: true, confirmLabel: s.deleteAll)) return;
    if (!mounted) return;
    if (!await confirmDialog(context, title: s.areYouSure, destructive: true, confirmLabel: s.deleteAll)) return;
    setState(() => _busy = s.deleting);
    try {
      await ref.read(aiServiceProvider).deleteMyData();
      final user = ref.read(authProvider).currentUser;
      try {
        await user?.delete();
      } catch (_) {
        // Requires recent login; the data is gone either way, so just sign out.
      }
      await ref.read(authProvider).signOut();
    } catch (e) {
      if (mounted) showSnack(context, describeFunctionsError(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final settings = ref.watch(settingsProvider);
    final profile = ref.watch(profileProvider).value;
    final user = ref.watch(authStateProvider).value;
    final lang = settings.locale?.languageCode;

    return Scaffold(
      appBar: AppBar(title: Text(s.more)),
      body: Stack(children: [
        ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          ListTile(
            leading: CircleAvatar(
              backgroundImage: user?.photoURL == null ? null : NetworkImage(user!.photoURL!),
              child: user?.photoURL == null ? const Icon(Icons.person) : null,
            ),
            title: Text(user?.displayName ?? user?.email ?? ''),
            subtitle: Text(user?.email ?? ''),
          ),
          SectionHeader(s.money),
          ListTile(leading: const Icon(Icons.account_balance_wallet_outlined), title: Text(s.accounts), onTap: () => context.push('/more/accounts')),
          ListTile(leading: const Icon(Icons.handshake_outlined), title: Text(s.debts), subtitle: Text(s.debtsHint), onTap: () => context.push('/more/debts')),
          ListTile(leading: const Icon(Icons.category_outlined), title: Text(s.categories), onTap: () => context.push('/more/categories')),
          ListTile(leading: const Icon(Icons.autorenew), title: Text(s.recurring), onTap: () => context.push('/more/recurring')),
          ListTile(leading: const Icon(Icons.bar_chart), title: Text(s.reports), onTap: () => context.push('/more/reports')),
          ListTile(leading: const Icon(Icons.rule), title: Text(s.merchantRules), onTap: () => context.push('/more/rules')),
          ListTile(
            leading: const Icon(Icons.currency_exchange),
            title: Text(s.baseCurrency),
            subtitle: Text(s.baseCurrencyLocked),
            trailing: Text('${profile?.baseCurrency ?? 'VND'} ${Money.symbol(profile?.baseCurrency ?? 'VND')}'),
          ),
          SectionHeader(s.preferences),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(s.language),
            trailing: DropdownButton<String?>(
              value: lang,
              underline: const SizedBox.shrink(),
              items: [
                DropdownMenuItem(value: null, child: Text(s.systemDefault)),
                const DropdownMenuItem(value: 'vi', child: Text('Tiếng Việt')),
                const DropdownMenuItem(value: 'en', child: Text('English')),
              ],
              onChanged: (v) {
                ref.read(settingsProvider.notifier).setLocale(v == null ? null : Locale(v));
                if (v != null) ref.read(repoProvider).updateProfile(locale: v == 'vi' ? 'vi-VN' : 'en-US');
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.dark_mode_outlined),
            title: Text(s.theme),
            trailing: DropdownButton<ThemeMode>(
              value: settings.themeMode,
              underline: const SizedBox.shrink(),
              items: [
                DropdownMenuItem(value: ThemeMode.system, child: Text(s.systemDefault)),
                DropdownMenuItem(value: ThemeMode.light, child: Text(s.light)),
                DropdownMenuItem(value: ThemeMode.dark, child: Text(s.dark)),
              ],
              onChanged: (v) => ref.read(settingsProvider.notifier).setThemeMode(v ?? ThemeMode.system),
            ),
          ),
          SectionHeader(s.security),
          SwitchListTile(secondary: const Icon(Icons.fingerprint), title: Text(s.appLock), subtitle: Text(s.appLockHint), value: settings.appLock, onChanged: _toggleLock),
          SwitchListTile(
            secondary: const Icon(Icons.visibility_off_outlined),
            title: Text(s.hideAmounts),
            subtitle: Text(s.hideAmountsHint),
            value: settings.hideAmounts,
            onChanged: (v) => ref.read(settingsProvider.notifier).setHideAmounts(v),
          ),
          SectionHeader(s.yourData),
          ListTile(leading: const Icon(Icons.upload_file), title: Text(s.importCsv), onTap: () => context.push('/more/import')),
          ListTile(leading: const Icon(Icons.download), title: Text(s.exportAll), subtitle: Text(s.exportAllHint), onTap: _busy == null ? _export : null),
          ListTile(leading: const Icon(Icons.calculate_outlined), title: Text(s.recalculate), subtitle: Text(s.recalculateHint), onTap: _busy == null ? _recalc : null),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(s.signOut),
            onTap: () async {
              if (await confirmDialog(context, title: s.signOutConfirm, confirmLabel: s.signOut)) await ref.read(authProvider).signOut();
            },
          ),
          ListTile(
            leading: Icon(Icons.delete_forever, color: Theme.of(context).colorScheme.error),
            title: Text(s.deleteAll, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            onTap: _busy == null ? _deleteEverything : null,
          ),
          SectionHeader(s.about),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('MeFinon'),
            subtitle: Text('${s.aboutText}\n${Env.isDev ? 'ENV: dev (emulators)' : 'ENV: prod'}'),
            isThreeLine: true,
          ),
        ]),
        if (_busy != null)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black38,
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [const CircularProgressIndicator(), const SizedBox(width: 16), Text(_busy!)]),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
