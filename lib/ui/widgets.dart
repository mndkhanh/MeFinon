import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import 'icons.dart';

const incomeColor = Color(0xFF2E7D32);
const expenseColor = Color(0xFFC62828);

/// Formatted money that respects the "hide amounts" privacy setting.
class AmountText extends ConsumerWidget {
  const AmountText(this.minor, this.currency, {super.key, this.style, this.signed = false, this.colored = false, this.compact = false});
  final int minor;
  final String currency;
  final TextStyle? style;
  final bool signed;
  final bool colored;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hide = ref.watch(settingsProvider.select((s) => s.hideAmounts));
    final text = hide
        ? '••••••'
        : compact
            ? Money.compact(minor, currency)
            : Money.format(minor, currency, signed: signed);
    final color = colored && !hide ? (minor < 0 ? expenseColor : minor > 0 ? incomeColor : null) : null;
    return Text(text, style: (style ?? const TextStyle()).copyWith(color: color, fontFeatures: const [FontFeature.tabularFigures()]));
  }
}

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, this.category, this.size = 40, this.fallbackIcon = Icons.help_outline});
  final Category? category;
  final double size;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final color = category == null ? Theme.of(context).colorScheme.outline : Color(category!.color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
      child: Icon(category == null ? fallbackIcon : iconFor(category!.icon), color: color, size: size * 0.55),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 56, color: t.colorScheme.outline),
          const SizedBox(height: 16),
          Text(title, style: t.textTheme.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(message!, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant), textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      ),
    );
  }
}

/// Renders an AsyncValue with consistent loading and error states.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.value, required this.data});
  final AsyncValue<T> value;
  final Widget Function(T data) data;

  @override
  Widget build(BuildContext context) => value.when(
        data: data,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('${S.of(context).errorGeneric}\n$e', textAlign: TextAlign.center),
          ),
        ),
      );
}

class MonthSwitcher extends ConsumerWidget {
  const MonthSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(selectedMonthProvider);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final isCurrent = month == Dates.monthKey(DateTime.now());
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        tooltip: S.of(context).previousMonth,
        icon: const Icon(Icons.chevron_left),
        onPressed: () => ref.read(selectedMonthProvider.notifier).state = Dates.addMonths(month, -1),
      ),
      Flexible(
        child: Text(Dates.monthLabel(month, locale), style: Theme.of(context).textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      IconButton(
        tooltip: S.of(context).nextMonth,
        icon: const Icon(Icons.chevron_right),
        onPressed: isCurrent ? null : () => ref.read(selectedMonthProvider.notifier).state = Dates.addMonths(month, 1),
      ),
    ]);
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
        child: Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
          ?trailing,
        ]),
      );
}

Future<bool> confirmDialog(BuildContext context, {required String title, String? message, String? confirmLabel, bool destructive = false}) async {
  final s = S.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.cancel)),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirmLabel ?? s.ok),
        ),
      ],
    ),
  );
  return ok ?? false;
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Picks one of [categories] of the given kind.
Future<Category?> pickCategory(BuildContext context, List<Category> categories, CategoryKind kind, {String? selectedId}) {
  final list = categories.where((c) => c.kind == kind && !c.archived).toList();
  return showModalBottomSheet<Category>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (c, scroll) => GridView.builder(
        controller: scroll,
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 110, mainAxisExtent: 96),
        itemCount: list.length,
        itemBuilder: (c, i) {
          final cat = list[i];
          final selected = cat.id == selectedId;
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => Navigator.pop(c, cat),
            child: Container(
              decoration: selected
                  ? BoxDecoration(border: Border.all(color: Theme.of(c).colorScheme.primary, width: 2), borderRadius: BorderRadius.circular(12))
                  : null,
              padding: const EdgeInsets.all(6),
              child: Column(children: [
                CategoryAvatar(category: cat, size: 44),
                const SizedBox(height: 6),
                Text(cat.name, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: Theme.of(c).textTheme.bodySmall),
              ]),
            ),
          );
        },
      ),
    ),
  );
}
