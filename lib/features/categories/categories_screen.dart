import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/defaults.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/icons.dart';
import '../../ui/widgets.dart';

/// Editable category tree (F-LED-4). Categories are archived, never deleted, so history stays intact.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.categories),
          bottom: TabBar(tabs: [Tab(text: s.expense), Tab(text: s.incomeType)]),
        ),
        floatingActionButton: Builder(
          builder: (c) => FloatingActionButton(
            tooltip: s.addCategory,
            onPressed: () => _edit(c, ref, null, DefaultTabController.of(c).index == 0 ? CategoryKind.expense : CategoryKind.income),
            child: const Icon(Icons.add),
          ),
        ),
        body: AsyncView(
          value: ref.watch(categoriesProvider),
          data: (all) => TabBarView(children: [
            for (final kind in CategoryKind.values) _list(context, ref, all, kind),
          ]),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, WidgetRef ref, List<Category> all, CategoryKind kind) {
    final s = S.of(context);
    final roots = all.where((c) => c.kind == kind && c.parentId == null).toList();
    final children = <String, List<Category>>{};
    for (final c in all.where((c) => c.kind == kind && c.parentId != null)) {
      children.putIfAbsent(c.parentId!, () => []).add(c);
    }
    Widget tile(Category c, {bool child = false}) => ListTile(
          contentPadding: EdgeInsets.only(left: child ? 56 : 16, right: 8),
          leading: CategoryAvatar(category: c, size: child ? 30 : 40),
          title: Text(c.name, style: c.archived ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
          subtitle: c.archived ? Text(s.archived) : null,
          trailing: const Icon(Icons.edit_outlined, size: 18),
          onTap: () => _edit(context, ref, c, kind),
        );
    return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
      for (final r in roots) ...[
        tile(r),
        for (final c in children[r.id] ?? const <Category>[]) tile(c, child: true),
      ],
    ]);
  }

  void _edit(BuildContext context, WidgetRef ref, Category? c, CategoryKind kind) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _CategoryEditor(category: c, kind: kind),
      );
}

class _CategoryEditor extends ConsumerStatefulWidget {
  const _CategoryEditor({this.category, required this.kind});
  final Category? category;
  final CategoryKind kind;

  @override
  ConsumerState<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends ConsumerState<_CategoryEditor> {
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  late String _icon = widget.category?.icon ?? 'category';
  late int _color = widget.category?.color ?? paletteColors.first;
  late String? _parentId = widget.category?.parentId;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save({bool? archived}) async {
    final s = S.of(context);
    final name = _name.text.trim();
    if (name.isEmpty) return showSnack(context, s.nameRequired);
    final c = widget.category;
    await ref.read(repoProvider).saveCategory(Category(
          id: c?.id ?? '',
          name: name,
          kind: widget.kind,
          parentId: _parentId,
          icon: _icon,
          color: _color,
          archived: archived ?? c?.archived ?? false,
          sortOrder: c?.sortOrder ?? 1000 + (ref.read(categoriesProvider).value?.length ?? 0),
        ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = widget.category;
    final parents = (ref.watch(categoriesProvider).value ?? const <Category>[])
        .where((p) => p.kind == widget.kind && p.parentId == null && p.id != c?.id && !p.archived)
        .toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(c == null ? s.addCategory : s.editCategory, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(controller: _name, maxLength: 40, autofocus: c == null, decoration: InputDecoration(labelText: s.name, border: const OutlineInputBorder())),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: parents.any((p) => p.id == _parentId) ? _parentId : null,
            decoration: InputDecoration(labelText: s.parentCategory, border: const OutlineInputBorder()),
            items: [DropdownMenuItem(value: null, child: Text(s.none)), for (final p in parents) DropdownMenuItem(value: p.id, child: Text(p.name))],
            onChanged: (v) => setState(() => _parentId = v),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final name in categoryIconNames)
              IconButton.filledTonal(
                isSelected: _icon == name,
                onPressed: () => setState(() => _icon = name),
                icon: Icon(iconFor(name), color: _icon == name ? Color(_color) : null),
              ),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final col in paletteColors)
              GestureDetector(
                onTap: () => setState(() => _color = col),
                child: CircleAvatar(radius: 14, backgroundColor: Color(col), child: _color == col ? const Icon(Icons.check, size: 16, color: Colors.white) : null),
              ),
          ]),
          const SizedBox(height: 20),
          Row(children: [
            if (c != null) TextButton(onPressed: () => _save(archived: !c.archived), child: Text(c.archived ? s.unarchive : s.archive)),
            const Spacer(),
            FilledButton(onPressed: _save, child: Text(s.save)),
          ]),
        ]),
      ),
    );
  }
}
