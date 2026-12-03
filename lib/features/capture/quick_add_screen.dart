import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../app/providers.dart';
import '../../data/ai_service.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';
import '../transactions/tx_form.dart';

/// Natural-language quick add, typed or spoken (F-CAP-5, F-CAP-7): "cà phê 45k sáng nay".
class QuickAddScreen extends ConsumerStatefulWidget {
  const QuickAddScreen({super.key, this.initialText});
  final String? initialText;

  @override
  ConsumerState<QuickAddScreen> createState() => _QuickAddScreenState();
}

class _QuickAddScreenState extends ConsumerState<QuickAddScreen> {
  late final _text = TextEditingController(text: widget.initialText ?? '');
  final _speech = SpeechToText();
  bool _listening = false;
  bool _parsing = false;
  bool _saving = false;
  TxFormData? _form;
  Draft? _original;
  List<String> _warnings = const [];
  int _formKey = 0;

  @override
  void initState() {
    super.initState();
    if ((widget.initialText ?? '').isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _parse());
  }

  @override
  void dispose() {
    _speech.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _toggleVoice() async {
    final s = S.of(context);
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    final lang = Localizations.localeOf(context).languageCode == 'vi' ? 'vi_VN' : 'en_US';
    final ok = await _speech.initialize(
      onStatus: (st) {
        if ((st == 'done' || st == 'notListening') && mounted && _listening) {
          setState(() => _listening = false);
          if (_text.text.trim().isNotEmpty) _parse();
        }
      },
      onError: (_) => mounted ? setState(() => _listening = false) : null,
    );
    if (!ok) {
      if (mounted) showSnack(context, s.voiceUnavailable);
      return;
    }
    if (!mounted) return;
    setState(() => _listening = true);
    await _speech.listen(
      listenOptions: SpeechListenOptions(localeId: lang, partialResults: true, listenMode: ListenMode.dictation),
      onResult: (r) => setState(() => _text.text = r.recognizedWords),
    );
  }

  Future<void> _parse() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _parsing = true);
    try {
      final r = await ref.read(aiServiceProvider).quickAdd(text);
      if (!mounted) return;
      setState(() {
        _original = r.draft;
        _warnings = r.warnings;
        _form = TxFormData.fromDraft(
          r.draft,
          source: TxSource.quickAdd,
          ai: AiMeta(model: r.model, promptVersion: r.promptVersion, confidence: r.draft.confidence),
        )..note = r.draft.note ?? '';
        _formKey++;
      });
    } catch (e) {
      if (!mounted) return;
      showSnack(context, describeFunctionsError(e));
      // Fall back to manual entry with the text as a note, so the input is not lost.
      setState(() {
        _form ??= TxFormData(currency: ref.read(baseCurrencyProvider), note: text);
        _formKey++;
      });
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  Future<void> _save() async {
    final s = S.of(context);
    final base = ref.read(baseCurrencyProvider);
    final f = _form!;
    final err = f.validate(s, base);
    if (err != null) {
      showSnack(context, err);
      return;
    }
    final o = _original;
    final corrected = o == null
        ? const <String>[]
        : [
            if (f.type != o.type) 'type',
            if (f.amountMinor != o.amountMinor) 'amount',
            if (f.categoryId != o.categoryId) 'categoryId',
            if (f.accountId != o.accountId) 'accountId',
            if (f.merchant.trim() != (o.merchant ?? '').trim()) 'merchant',
          ];
    setState(() => _saving = true);
    try {
      final repo = ref.read(repoProvider);
      if (f.pendingNewPersonFrom || f.pendingNewPersonTo) {
        final id = await repo.findOrCreatePerson(f.newPersonName!, currency: f.currency, existing: ref.read(accountsProvider).value ?? const []);
        if (f.pendingNewPersonFrom) {
          f.accountId = id;
        } else {
          f.toAccountId = id;
        }
      }
      await repo.saveTransaction(f.toTxn(base, correctedFields: corrected));
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.quickAdd)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _text,
          autofocus: widget.initialText == null,
          minLines: 1,
          maxLines: 3,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) => _parse(),
          decoration: InputDecoration(
            hintText: s.quickAddHint,
            border: const OutlineInputBorder(),
            suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: s.voice,
                icon: Icon(_listening ? Icons.stop_circle : Icons.mic_none, color: _listening ? expenseColor : null),
                onPressed: _toggleVoice,
              ),
              IconButton(tooltip: s.parse, icon: const Icon(Icons.auto_awesome), onPressed: _parsing ? null : _parse),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final ex in s.quickAddExamples)
            ActionChip(label: Text(ex), onPressed: () {
              _text.text = ex;
              _parse();
            }),
        ]),
        if (_listening) Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.listening, textAlign: TextAlign.center)),
        if (_parsing) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
        for (final w in _warnings)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(children: [
              Icon(Icons.warning_amber, color: Colors.orange.shade800),
              const SizedBox(width: 8),
              Expanded(child: Text(w)),
            ]),
          ),
        if (_form != null && !_parsing) ...[
          const SizedBox(height: 16),
          TxForm(key: ValueKey(_formKey), data: _form!, compact: true, onChanged: () => setState(() {})),
        ],
      ]),
      bottomNavigationBar: _form == null || _parsing
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _saving ? null : _save,
                  child: Text(s.save),
                ),
              ),
            ),
    );
  }
}
