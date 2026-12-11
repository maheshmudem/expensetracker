import 'package:flutter/material.dart';

/// The single registry that maps a stored `categories.icon_key` to an icon.
///
/// Icons are stored as stable text keys, never as code points, so the
/// database stays valid when Flutter's icon font changes. Add new icons here;
/// never rename or remove an existing key.
abstract final class CategoryIcons {
  /// Icon used when a key is unknown (for example after a downgrade).
  static const IconData fallback = Icons.category_rounded;

  static const Map<String, IconData> _icons = {
    'restaurant': Icons.restaurant_rounded,
    'shopping_basket': Icons.shopping_basket_rounded,
    'local_cafe': Icons.local_cafe_rounded,
    'directions_car': Icons.directions_car_rounded,
    'directions_bus': Icons.directions_bus_rounded,
    'local_gas_station': Icons.local_gas_station_rounded,
    'shopping_bag': Icons.shopping_bag_rounded,
    'local_pharmacy': Icons.local_pharmacy_rounded,
    'favorite': Icons.favorite_rounded,
    'fitness_center': Icons.fitness_center_rounded,
    'play_circle': Icons.play_circle_rounded,
    'movie': Icons.movie_rounded,
    'sports_esports': Icons.sports_esports_rounded,
    'receipt_long': Icons.receipt_long_rounded,
    'bolt': Icons.bolt_rounded,
    'wifi': Icons.wifi_rounded,
    'phone_android': Icons.phone_android_rounded,
    'home': Icons.home_rounded,
    'flight': Icons.flight_rounded,
    'hotel': Icons.hotel_rounded,
    'school': Icons.school_rounded,
    'pets': Icons.pets_rounded,
    'child_care': Icons.child_care_rounded,
    'card_giftcard': Icons.card_giftcard_rounded,
    'savings': Icons.savings_rounded,
    'work': Icons.work_rounded,
    'payments': Icons.payments_rounded,
    'laptop': Icons.laptop_mac_rounded,
    'trending_up': Icons.trending_up_rounded,
    'account_balance': Icons.account_balance_rounded,
    'account_balance_wallet': Icons.account_balance_wallet_rounded,
    'swap_horiz': Icons.swap_horiz_rounded,
    'more_horiz': Icons.more_horiz_rounded,
    'category': Icons.category_rounded,
    'subscriptions': Icons.subscriptions_rounded,
    'beach_access': Icons.beach_access_rounded,
    'star': Icons.star_rounded,
    'flag': Icons.flag_rounded,
    'diamond': Icons.diamond_rounded,
    'shield': Icons.shield_rounded,
    'music_note': Icons.music_note_rounded,
    'coffee': Icons.coffee_rounded,
  };

  /// Every selectable key, in display order.
  static List<String> get keys => _icons.keys.toList(growable: false);

  /// Icon for [key], or [fallback] when the key is unknown.
  static IconData of(String? key) => _icons[key] ?? fallback;
}
