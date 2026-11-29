/// Text helpers shared with the server (functions/src/lib/merchant.ts).
class TextUtil {
  TextUtil._();

  static const _groups = <String, String>{
    'a': 'àáạảãâầấậẩẫăằắặẳẵäåā',
    'e': 'èéẹẻẽêềếệểễëē',
    'i': 'ìíịỉĩïī',
    'o': 'òóọỏõôồốộổỗơờớợởỡöøō',
    'u': 'ùúụủũưừứựửữüū',
    'y': 'ỳýỵỷỹÿ',
    'd': 'đ',
    'c': 'ç',
    'n': 'ñ',
  };

  static final Map<int, String> _map = () {
    final m = <int, String>{};
    _groups.forEach((base, chars) {
      for (final r in chars.runes) {
        m[r] = base;
        final upper = String.fromCharCode(r).toUpperCase();
        if (upper.runes.length == 1) m[upper.runes.first] = base.toUpperCase();
      }
    });
    return m;
  }();

  static String removeDiacritics(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      // Strip combining marks (U+0300–U+036F) that may appear in decomposed input.
      if (r >= 0x300 && r <= 0x36f) continue;
      b.write(_map[r] ?? String.fromCharCode(r));
    }
    return b.toString();
  }

  /// "  Phở Hòa - Q.1 " -> "pho-hoa-q-1". Must stay identical to normalizeMerchant() on the server.
  static String? normalizeMerchant(String? name) {
    if (name == null) return null;
    var key = removeDiacritics(name).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    key = key.replaceAll(RegExp(r'^-+|-+$'), '');
    if (key.length > 80) key = key.substring(0, 80);
    return key.isEmpty ? null : key;
  }

  /// Case- and accent-insensitive "contains" for search.
  static bool fuzzyContains(String? haystack, String needle) {
    if (haystack == null) return false;
    return removeDiacritics(haystack).toLowerCase().contains(removeDiacritics(needle).toLowerCase());
  }
}
