import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../data/ai_service.dart';
import '../../data/defaults.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';

/// Ask MeFinon (F-AI-2, F-AI-6): Q&A and what-if planning. Numbers come from server-side tools.
class AskScreen extends ConsumerStatefulWidget {
  const AskScreen({super.key, this.chatId, this.initialQuestion});
  final String? chatId;
  final String? initialQuestion;

  @override
  ConsumerState<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends ConsumerState<AskScreen> {
  late String? _chatId = widget.chatId;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  String? _pending; // question sent, awaiting answer
  bool _sending = false;
  int _lastCount = 0;

  @override
  void initState() {
    super.initState();
    final q = widget.initialQuestion;
    if (q != null && q.isNotEmpty) _input.text = q;
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? text]) async {
    final msg = (text ?? _input.text).trim();
    if (msg.isEmpty || _sending) return;
    _input.clear();
    setState(() {
      _sending = true;
      _pending = msg;
    });
    _toBottom();
    try {
      final r = await ref.read(aiServiceProvider).ask(msg, chatId: _chatId);
      if (mounted) setState(() => _chatId = r.chatId);
    } catch (e) {
      if (mounted) {
        showSnack(context, describeFunctionsError(e));
        _input.text = msg;
      }
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _pending = null;
        });
        _toBottom();
      }
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  void _openHistory() => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (c) => Consumer(builder: (c, ref, _) {
          final s = S.of(c);
          final chats = ref.watch(chatsProvider).value ?? const [];
          return ListView(children: [
            ListTile(
              leading: const Icon(Icons.add_comment_outlined),
              title: Text(s.newChat),
              onTap: () {
                Navigator.pop(c);
                setState(() => _chatId = null);
              },
            ),
            for (final ch in chats)
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline),
                title: Text(ch.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                selected: ch.id == _chatId,
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await ref.read(repoProvider).deleteChat(ch.id);
                    if (ch.id == _chatId && mounted) setState(() => _chatId = null);
                  },
                ),
                onTap: () {
                  Navigator.pop(c);
                  setState(() => _chatId = ch.id);
                },
              ),
          ]);
        }),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final messages = _chatId == null ? const <ChatMessage>[] : (ref.watch(chatMessagesProvider(_chatId!)).value ?? const <ChatMessage>[]);
    // While waiting, show the question optimistically unless it is already persisted.
    final showPending = _pending != null && !(messages.isNotEmpty && messages.last.isUser && messages.last.text == _pending);
    final empty = messages.isEmpty && _pending == null;
    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      _toBottom();
    }

    return Scaffold(
      appBar: AppBar(title: Text(s.askMeFinon), actions: [
        IconButton(tooltip: s.history, icon: const Icon(Icons.history), onPressed: _openHistory),
        IconButton(tooltip: s.newChat, icon: const Icon(Icons.add_comment_outlined), onPressed: () => setState(() => _chatId = null)),
      ]),
      body: Column(children: [
        Expanded(
          child: empty
              ? ListView(padding: const EdgeInsets.all(16), children: [
                  const SizedBox(height: 24),
                  Icon(Icons.forum_outlined, size: 56, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(s.askIntro, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
                  const SizedBox(height: 24),
                  for (final q in s.askSuggestions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.all(14)),
                        onPressed: () => _send(q),
                        child: Text(q),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(s.notFinancialAdvice, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
                ])
              : ListView(controller: _scroll, padding: const EdgeInsets.all(12), children: [
                  for (final m in messages) _Bubble(message: m),
                  if (showPending) _Bubble(message: ChatMessage(id: 'pending', role: 'user', text: _pending!, createdAt: DateTime.now())),
                  if (_sending)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Align(alignment: Alignment.centerLeft, child: SizedBox(width: 48, child: LinearProgressIndicator())),
                    ),
                ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(hintText: s.askHint, border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(24)))),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(tooltip: s.send, onPressed: _sending ? null : _send, icon: const Icon(Icons.send)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final user = message.isUser;
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
        decoration: BoxDecoration(
          color: user ? c.primaryContainer : c.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText(message.text.replaceAll('**', '')),
          if (message.chart != null && message.chart!.series.isNotEmpty) ...[const SizedBox(height: 12), ChatChart(spec: message.chart!)],
        ]),
      ),
    );
  }
}

class ChatChart extends StatelessWidget {
  const ChatChart({super.key, required this.spec});
  final ChartSpec spec;

  @override
  Widget build(BuildContext context) {
    final series = spec.series;
    final maxV = series.fold<int>(0, (m, e) => e.valueMinor.abs() > m ? e.valueMinor.abs() : m);
    Color color(int i) => Color(paletteColors[i % paletteColors.length]);
    final chart = switch (spec.type) {
      'donut' => PieChart(PieChartData(
          centerSpaceRadius: 36,
          sectionsSpace: 2,
          sections: [
            for (var i = 0; i < series.length; i++)
              PieChartSectionData(value: series[i].valueMinor.abs().toDouble(), color: color(i), radius: 28, showTitle: false),
          ],
        )),
      'line' => LineChart(LineChartData(
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: _titles(series),
          lineBarsData: [
            LineChartBarData(
              isCurved: true,
              color: color(2),
              barWidth: 3,
              dotData: const FlDotData(show: true),
              spots: [for (var i = 0; i < series.length; i++) FlSpot(i.toDouble(), series[i].valueMinor.toDouble())],
            ),
          ],
        )),
      _ => BarChart(BarChartData(
          maxY: maxV == 0 ? 1 : maxV * 1.15,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: _titles(series),
          barGroups: [
            for (var i = 0; i < series.length; i++)
              BarChartGroupData(x: i, barRods: [BarChartRodData(toY: series[i].valueMinor.toDouble(), color: color(i), width: 14, borderRadius: BorderRadius.circular(3))]),
          ],
        )),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (spec.title.isNotEmpty) Text(spec.title, style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 8),
      SizedBox(height: 160, child: chart),
      if (spec.type == 'donut')
        Wrap(spacing: 10, children: [
          for (var i = 0; i < series.length; i++)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.circle, size: 10, color: color(i)),
              Text(' ${series[i].label} ${Money.compact(series[i].valueMinor, spec.currency)}', style: const TextStyle(fontSize: 12)),
            ]),
        ]),
    ]);
  }

  FlTitlesData _titles(List<ChartSeries> series) => FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 40,
            getTitlesWidget: (v, meta) => v == meta.max ? const SizedBox.shrink() : Text(Money.compact(v.round(), spec.currency), style: const TextStyle(fontSize: 9)),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            getTitlesWidget: (v, meta) {
              final i = v.toInt();
              if (i < 0 || i >= series.length || v != i.toDouble()) return const SizedBox.shrink();
              final label = series[i].label;
              return Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(label.length > 8 ? '${label.substring(0, 7)}…' : label, style: const TextStyle(fontSize: 9)),
              );
            },
          ),
        ),
      );
}
