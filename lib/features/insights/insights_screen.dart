import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../data/ai_service.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';

/// Insights feed (F-AI-3/4/5): weekly digests, budget alerts, anomalies, recurring suggestions.
class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  bool _generating = false;

  Future<void> _generate() async {
    final s = S.of(context);
    setState(() => _generating = true);
    try {
      await ref.read(aiServiceProvider).generateDigestNow();
      if (mounted) showSnack(context, s.digestReady);
    } catch (e) {
      if (mounted) showSnack(context, describeFunctionsError(e));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.insights), actions: [
        IconButton(
          tooltip: s.generateDigest,
          icon: _generating ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
          onPressed: _generating ? null : _generate,
        ),
      ]),
      body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        Card(
          margin: const EdgeInsets.all(16),
          color: Theme.of(context).colorScheme.tertiaryContainer,
          child: ListTile(
            leading: const Icon(Icons.forum_outlined),
            title: Text(s.askMeFinon, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(s.askMeFinonHint),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/insights/ask'),
          ),
        ),
        AsyncView(
          value: ref.watch(insightsProvider),
          data: (list) => list.isEmpty
              ? EmptyState(icon: Icons.lightbulb_outline, title: s.noInsights, message: s.noInsightsHint)
              : Column(children: [for (final i in list) _InsightCard(insight: i)]),
        ),
      ]),
    );
  }
}

class _InsightCard extends ConsumerStatefulWidget {
  const _InsightCard({required this.insight});
  final Insight insight;

  @override
  ConsumerState<_InsightCard> createState() => _InsightCardState();
}

class _InsightCardState extends ConsumerState<_InsightCard> {
  @override
  void initState() {
    super.initState();
    if (widget.insight.readAt == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(repoProvider).markInsightRead(widget.insight.id).ignore());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final i = widget.insight;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final (icon, color) = switch (i.kind) {
      'budget' => (Icons.pie_chart, Colors.orange.shade700),
      'anomaly' => (Icons.warning_amber, expenseColor),
      'subscription' => (Icons.autorenew, Colors.purple),
      _ => (Icons.auto_awesome, Theme.of(context).colorScheme.primary),
    };
    final txId = i.data['txId'] as String?;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(i.title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
            if (i.readAt == null) Icon(Icons.circle, size: 8, color: Theme.of(context).colorScheme.primary),
          ]),
          const SizedBox(height: 8),
          if (i.kind == 'digest') _MarkdownLite(i.body) else Text(i.body),
          Row(children: [
            Expanded(child: Text(Dates.dateTime(i.createdAt, locale), style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis)),
            if (txId != null) TextButton(onPressed: () => context.push('/transactions/$txId'), child: Text(s.view)),
            if (i.kind == 'budget') TextButton(onPressed: () => context.go('/plan'), child: Text(s.budgets)),
            IconButton(
              tooltip: s.useful,
              icon: Icon(i.rating == 1 ? Icons.thumb_up : Icons.thumb_up_outlined, size: 18),
              onPressed: () => ref.read(repoProvider).rateInsight(i.id, i.rating == 1 ? 0 : 1),
            ),
            IconButton(
              tooltip: s.notUseful,
              icon: Icon(i.rating == -1 ? Icons.thumb_down : Icons.thumb_down_outlined, size: 18),
              onPressed: () => ref.read(repoProvider).rateInsight(i.id, i.rating == -1 ? 0 : -1),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Renders the tiny markdown subset the digest uses: **bold**, "- " / "• " bullets, "#" headings.
class _MarkdownLite extends StatelessWidget {
  const _MarkdownLite(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final raw in lines)
        Builder(builder: (_) {
          var l = raw.trim();
          final heading = l.startsWith('#');
          final bullet = RegExp(r'^([-*•]\s+)').hasMatch(l);
          l = l.replaceFirst(RegExp(r'^#+\s*'), '').replaceFirst(RegExp(r'^[-*•]\s+'), '');
          final spans = <TextSpan>[];
          final parts = l.split('**');
          for (var k = 0; k < parts.length; k++) {
            spans.add(TextSpan(text: parts[k], style: k.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null));
          }
          final rich = Text.rich(TextSpan(children: spans), style: heading ? t.titleSmall : t.bodyMedium);
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: bullet ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('•  '), Expanded(child: rich)]) : rich,
          );
        }),
    ]);
  }
}
