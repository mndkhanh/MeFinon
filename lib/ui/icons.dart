import 'package:flutter/material.dart';

/// Stored icon names -> Material icons (names are persisted, IconData is not).
const _icons = <String, IconData>{
  'restaurant': Icons.restaurant,
  'shopping_basket': Icons.shopping_basket,
  'directions_car': Icons.directions_car,
  'shopping_bag': Icons.shopping_bag,
  'receipt_long': Icons.receipt_long,
  'home': Icons.home,
  'local_hospital': Icons.local_hospital,
  'movie': Icons.movie,
  'school': Icons.school,
  'autorenew': Icons.autorenew,
  'card_giftcard': Icons.card_giftcard,
  'flight': Icons.flight,
  'spa': Icons.spa,
  'more_horiz': Icons.more_horiz,
  'payments': Icons.payments,
  'star': Icons.star,
  'work': Icons.work,
  'trending_up': Icons.trending_up,
  'savings': Icons.savings,
  'local_cafe': Icons.local_cafe,
  'pets': Icons.pets,
  'fitness_center': Icons.fitness_center,
  'phone_iphone': Icons.phone_iphone,
  'child_care': Icons.child_care,
  'local_gas_station': Icons.local_gas_station,
  'sports_esports': Icons.sports_esports,
  'category': Icons.category,
  'wallet': Icons.account_balance_wallet,
  'account_balance': Icons.account_balance,
  'credit_card': Icons.credit_card,
  'person': Icons.person_outline,
};

IconData iconFor(String name) => _icons[name] ?? Icons.category;
