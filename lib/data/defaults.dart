import 'models.dart';

/// Seed data created on first sign-in (F-LED-4). Names follow the chosen language.
class DefaultCategory {
  const DefaultCategory(this.key, this.en, this.vi, this.kind, this.icon, this.color);
  final String key;
  final String en;
  final String vi;
  final CategoryKind kind;
  final String icon;
  final int color;
}

const defaultCategories = <DefaultCategory>[
  DefaultCategory('food', 'Food & Drinks', 'Ăn uống', CategoryKind.expense, 'restaurant', 0xFFE65100),
  DefaultCategory('groceries', 'Groceries', 'Đi chợ / Siêu thị', CategoryKind.expense, 'shopping_basket', 0xFF558B2F),
  DefaultCategory('transport', 'Transport', 'Di chuyển', CategoryKind.expense, 'directions_car', 0xFF1565C0),
  DefaultCategory('shopping', 'Shopping', 'Mua sắm', CategoryKind.expense, 'shopping_bag', 0xFFAD1457),
  DefaultCategory('bills', 'Bills & Utilities', 'Hóa đơn & Tiện ích', CategoryKind.expense, 'receipt_long', 0xFF6A1B9A),
  DefaultCategory('housing', 'Housing & Rent', 'Nhà ở', CategoryKind.expense, 'home', 0xFF4E342E),
  DefaultCategory('health', 'Health', 'Sức khỏe', CategoryKind.expense, 'local_hospital', 0xFFC62828),
  DefaultCategory('entertainment', 'Entertainment', 'Giải trí', CategoryKind.expense, 'movie', 0xFF00838F),
  DefaultCategory('education', 'Education', 'Giáo dục', CategoryKind.expense, 'school', 0xFF283593),
  DefaultCategory('subscriptions', 'Subscriptions', 'Dịch vụ định kỳ', CategoryKind.expense, 'autorenew', 0xFF5D4037),
  DefaultCategory('family', 'Family & Gifts', 'Gia đình & Quà tặng', CategoryKind.expense, 'card_giftcard', 0xFFD84315),
  DefaultCategory('travel', 'Travel', 'Du lịch', CategoryKind.expense, 'flight', 0xFF0277BD),
  DefaultCategory('personal', 'Personal care', 'Chăm sóc cá nhân', CategoryKind.expense, 'spa', 0xFF8E24AA),
  DefaultCategory('other_expense', 'Other', 'Khác', CategoryKind.expense, 'more_horiz', 0xFF757575),
  DefaultCategory('salary', 'Salary', 'Lương', CategoryKind.income, 'payments', 0xFF2E7D32),
  DefaultCategory('bonus', 'Bonus', 'Thưởng', CategoryKind.income, 'star', 0xFF9E9D24),
  DefaultCategory('freelance', 'Side income', 'Thu nhập phụ', CategoryKind.income, 'work', 0xFF00695C),
  DefaultCategory('investment_income', 'Investment income', 'Lãi đầu tư', CategoryKind.income, 'trending_up', 0xFF1B5E20),
  DefaultCategory('other_income', 'Other income', 'Thu nhập khác', CategoryKind.income, 'savings', 0xFF33691E),
];

/// Material icon names available in pickers, mapped in ui/icons.dart.
const categoryIconNames = [
  'restaurant', 'shopping_basket', 'directions_car', 'shopping_bag', 'receipt_long', 'home', 'local_hospital',
  'movie', 'school', 'autorenew', 'card_giftcard', 'flight', 'spa', 'more_horiz', 'payments', 'star', 'work',
  'trending_up', 'savings', 'local_cafe', 'pets', 'fitness_center', 'phone_iphone', 'child_care', 'local_gas_station',
  'sports_esports', 'category',
];

const accountIconNames = ['wallet', 'account_balance', 'credit_card', 'phone_iphone', 'savings', 'trending_up', 'payments'];

const paletteColors = [
  0xFFE65100, 0xFF558B2F, 0xFF1565C0, 0xFFAD1457, 0xFF6A1B9A, 0xFF4E342E, 0xFFC62828, 0xFF00838F,
  0xFF283593, 0xFF5D4037, 0xFFD84315, 0xFF0277BD, 0xFF8E24AA, 0xFF757575, 0xFF2E7D32, 0xFF00695C,
];
