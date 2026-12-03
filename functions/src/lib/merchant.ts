/**
 * Normalizes a merchant name into a stable key used for merchantRules and duplicate checks.
 * "  Highlands Coffee - Q.1 " => "highlands-coffee-q-1"
 * Vietnamese diacritics are stripped so "Phở Hòa" and "Pho Hoa" match.
 */
export function normalizeMerchant(name: string | null | undefined): string | null {
  if (!name) return null;
  const key = name
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'D')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 80);
  return key || null;
}
