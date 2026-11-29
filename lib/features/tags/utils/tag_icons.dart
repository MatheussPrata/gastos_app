import 'package:flutter/material.dart';

import 'package:gastos_app/features/categories/utils/category_icons.dart';

/// Mapeia o nome do ícone salvo na tag para um [IconData] do Material.
IconData tagIcon(String name) {
  switch (name) {
    case 'sell':
      return Icons.sell;
    case 'account_balance_wallet':
      return Icons.account_balance_wallet;
    case 'beach_access':
      return Icons.beach_access;
    case 'luggage':
      return Icons.luggage;
    case 'card_travel':
      return Icons.card_travel;
    case 'local_offer':
      return Icons.local_offer;
    default:
      return categoryIcon(name);
  }
}

/// Ícones disponíveis no formulário de tag / centro de custo / viagem.
const List<String> kTagIcons = [
  'sell',
  'local_offer',
  'flight',
  'luggage',
  'card_travel',
  'beach_access',
  'work',
  'account_balance_wallet',
  'home',
  'restaurant',
  'directions_bus',
  'shopping_basket',
  'payments',
  'fitness_center',
  'school',
  'category',
];

/// Rótulo amigável para o tipo da tag.
String tagKindLabel(String kind) {
  switch (kind) {
    case 'cost_center':
      return 'Centro de custo';
    case 'trip':
      return 'Viagem';
    default:
      return 'Tag';
  }
}

/// Ícone padrão sugerido para cada tipo de tag.
IconData tagKindIcon(String kind) {
  switch (kind) {
    case 'cost_center':
      return Icons.account_balance_wallet;
    case 'trip':
      return Icons.flight;
    default:
      return Icons.sell;
  }
}
