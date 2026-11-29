import '../../core/text.dart';
import '../../data/models.dart';

/// Search & filter (F story 11): merchant/note text, category, account, type, amount range, tag.
class TxFilter {
  const TxFilter({this.query = '', this.categoryId, this.accountId, this.type, this.minMinor, this.maxMinor, this.tag});
  final String query;
  final String? categoryId;
  final String? accountId;
  final TxType? type;
  final int? minMinor;
  final int? maxMinor;
  final String? tag;

  bool get isEmpty =>
      query.trim().isEmpty && categoryId == null && accountId == null && type == null && minMinor == null && maxMinor == null && tag == null;

  int get activeCount => [categoryId, accountId, type, minMinor, maxMinor, tag].where((e) => e != null).length;

  bool matches(Txn t, {required Map<String, Category> categories}) {
    if (type != null && t.type != type) return false;
    if (categoryId != null && t.categoryId != categoryId) return false;
    if (accountId != null && t.accountId != accountId && t.toAccountId != accountId) return false;
    if (minMinor != null && t.amountMinor < minMinor!) return false;
    if (maxMinor != null && t.amountMinor > maxMinor!) return false;
    if (tag != null && !t.tags.contains(tag)) return false;
    final q = query.trim();
    if (q.isEmpty) return true;
    return TextUtil.fuzzyContains(t.merchant, q) ||
        TextUtil.fuzzyContains(t.note, q) ||
        TextUtil.fuzzyContains(categories[t.categoryId]?.name, q) ||
        t.tags.any((g) => TextUtil.fuzzyContains(g, q)) ||
        t.lineItems.any((li) => TextUtil.fuzzyContains(li.name, q));
  }

  TxFilter copyWith({
    String? query,
    String? categoryId,
    String? accountId,
    TxType? type,
    int? minMinor,
    int? maxMinor,
    String? tag,
    bool clearCategory = false,
    bool clearAccount = false,
    bool clearType = false,
    bool clearAmounts = false,
    bool clearTag = false,
  }) =>
      TxFilter(
        query: query ?? this.query,
        categoryId: clearCategory ? null : categoryId ?? this.categoryId,
        accountId: clearAccount ? null : accountId ?? this.accountId,
        type: clearType ? null : type ?? this.type,
        minMinor: clearAmounts ? null : minMinor ?? this.minMinor,
        maxMinor: clearAmounts ? null : maxMinor ?? this.maxMinor,
        tag: clearTag ? null : tag ?? this.tag,
      );
}

/// Groups transactions (already sorted desc) by local day.
List<({DateTime day, List<Txn> items})> groupByDay(List<Txn> list) {
  final out = <({DateTime day, List<Txn> items})>[];
  for (final t in list) {
    final d = DateTime(t.occurredAt.year, t.occurredAt.month, t.occurredAt.day);
    if (out.isEmpty || out.last.day != d) {
      out.add((day: d, items: [t]));
    } else {
      out.last.items.add(t);
    }
  }
  return out;
}
