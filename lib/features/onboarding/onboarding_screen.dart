import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';

/// First run: language, base currency and starting accounts. Seeds default categories.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _StarterAccount {
  _StarterAccount(this.name, this.type, {this.enabled = true});
  final TextEditingController name;
  final AccountType type;
  final TextEditingController opening = TextEditingController();
  bool enabled;
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  String _currency = 'VND';
  late String _lang;
  bool _busy = false;
  List<_StarterAccount>? _accounts;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _lang = ref.read(settingsProvider).locale?.languageCode ?? (Localizations.localeOf(context).languageCode == 'vi' ? 'vi' : 'en');
    final s = S.of(context);
    _accounts ??= [
      _StarterAccount(TextEditingController(text: s.defaultCashName), AccountType.cash),
      _StarterAccount(TextEditingController(text: s.defaultBankName), AccountType.bank),
      _StarterAccount(TextEditingController(text: 'MoMo'), AccountType.ewallet),
      _StarterAccount(TextEditingController(text: s.defaultCardName), AccountType.creditCard, enabled: false),
    ];
  }

  @override
  void dispose() {
    for (final a in _accounts ?? const <_StarterAccount>[]) {
      a.name.dispose();
      a.opening.dispose();
    }
    super.dispose();
  }

  Future<String> _deviceTimezone() async {
    try {
      return (await FlutterTimezone.getLocalTimezone()).identifier;
    } catch (_) {
      return 'Asia/Ho_Chi_Minh';
    }
  }

  Future<void> _finish() async {
    final s = S.of(context);
    final chosen = _accounts!.where((a) => a.enabled && a.name.text.trim().isNotEmpty).toList();
    if (chosen.isEmpty) {
      showSnack(context, s.onboardingNeedAccount);
      return;
    }
    final parsed = <({String name, AccountType type, int openingMinor})>[];
    for (final a in chosen) {
      final text = a.opening.text.trim();
      final minor = text.isEmpty ? 0 : Money.parse(text.replaceFirst('-', ''), _currency);
      if (minor == null) {
        showSnack(context, s.invalidAmount);
        return;
      }
      final negative = text.startsWith('-') || a.type == AccountType.creditCard;
      parsed.add((name: a.name.text.trim(), type: a.type, openingMinor: negative ? -minor : minor));
    }
    setState(() => _busy = true);
    try {
      await ref.read(settingsProvider.notifier).setLocale(Locale(_lang));
      final user = ref.read(authStateProvider).value;
      await ref.read(repoProvider).onboard(
            baseCurrency: _currency,
            locale: _lang == 'vi' ? 'vi-VN' : 'en-US',
            timezone: await _deviceTimezone(),
            displayName: user?.displayName,
            accounts: parsed,
          );
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.onboardingTitle)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(s.onboardingIntro, style: t.textTheme.bodyLarge),
        const SizedBox(height: 24),
        Text(s.language, style: t.textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'vi', label: Text('Tiếng Việt')),
            ButtonSegment(value: 'en', label: Text('English')),
          ],
          selected: {_lang},
          onSelectionChanged: (v) {
            setState(() => _lang = v.first);
            ref.read(settingsProvider.notifier).setLocale(Locale(v.first));
          },
        ),
        const SizedBox(height: 24),
        Text(s.baseCurrency, style: t.textTheme.titleSmall),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _currency,
          items: [for (final c in Money.commonCurrencies) DropdownMenuItem(value: c, child: Text('$c  ${Money.symbol(c)}'))],
          onChanged: (v) => setState(() => _currency = v ?? 'VND'),
        ),
        const SizedBox(height: 24),
        Text(s.onboardingAccounts, style: t.textTheme.titleSmall),
        Text(s.onboardingAccountsHint, style: t.textTheme.bodySmall),
        const SizedBox(height: 8),
        for (final a in _accounts!)
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 8),
              child: Row(children: [
                Checkbox(value: a.enabled, onChanged: (v) => setState(() => a.enabled = v ?? false)),
                Expanded(
                  flex: 3,
                  child: TextField(controller: a.name, maxLength: 60, enabled: a.enabled, decoration: InputDecoration(labelText: s.accountTypeLabel(a.type))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: a.opening,
                    enabled: a.enabled,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: InputDecoration(labelText: a.type == AccountType.creditCard ? s.amountOwed : s.currentBalance, hintText: '0'),
                  ),
                ),
              ]),
            ),
          ),
        const SizedBox(height: 24),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _busy ? null : _finish,
          child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(s.getStarted),
        ),
      ]),
    );
  }
}
