import 'package:flutter/material.dart';

const Map<String, IconData> kIconRegistry = {
  'wallet': Icons.account_balance_wallet_outlined,
  'briefcase': Icons.work_outline_rounded,
  'bank': Icons.account_balance_outlined,
  'cash': Icons.payments_outlined,
  'credit_card': Icons.credit_card,
  'savings': Icons.savings_outlined,
  'crypto': Icons.currency_bitcoin,
  'food': Icons.restaurant_outlined,
  'breakfast': Icons.free_breakfast_outlined,
  'lunch': Icons.lunch_dining_outlined,
  'dinner': Icons.dinner_dining_outlined,
  'takeout': Icons.takeout_dining_outlined,
  'coffee': Icons.local_cafe_outlined,
  'grocery': Icons.local_grocery_store_outlined,
  'transport': Icons.directions_bus_outlined,
  'metro': Icons.subway_outlined,
  'taxi': Icons.local_taxi_outlined,
  'fuel': Icons.local_gas_station_outlined,
  'parking': Icons.local_parking_outlined,
  'shopping': Icons.shopping_bag_outlined,
  'daily': Icons.shopping_basket_outlined,
  'clothes': Icons.checkroom_outlined,
  'digital': Icons.devices_outlined,
  'supermarket': Icons.storefront_outlined,
  'housing': Icons.home_outlined,
  'rent': Icons.apartment_outlined,
  'utilities': Icons.bolt_outlined,
  'property': Icons.domain_outlined,
  'furniture': Icons.chair_outlined,
  'entertainment': Icons.movie_outlined,
  'movies': Icons.theaters_outlined,
  'games': Icons.sports_esports_outlined,
  'travel': Icons.flight_takeoff_outlined,
  'fitness': Icons.fitness_center_outlined,
  'medical': Icons.local_hospital_outlined,
  'medicine': Icons.medication_outlined,
  'clinic': Icons.medical_services_outlined,
  'checkup': Icons.monitor_heart_outlined,
  'education': Icons.school_outlined,
  'books': Icons.menu_book_outlined,
  'courses': Icons.cast_for_education_outlined,
  'social': Icons.card_giftcard_outlined,
  'redpacket': Icons.redeem_outlined,
  'gift': Icons.cake_outlined,
  'other': Icons.more_horiz,
  'salary': Icons.work_outline,
  'bonus': Icons.workspace_premium_outlined,
  'sidejob': Icons.north_east_outlined,
  'investment': Icons.trending_up_outlined,
  'refund': Icons.replay_outlined,
  'other_income': Icons.add_circle_outline,
  'pet': Icons.pets_outlined,
  'phone': Icons.phone_iphone_outlined,
  'music': Icons.music_note_outlined,
  'star': Icons.star_outline,
  'heart': Icons.favorite_outline,
  'home': Icons.house_outlined,
  'receipt': Icons.receipt_long_outlined,
  'label': Icons.label_outline,
  'child': Icons.child_care_outlined,
  'water': Icons.water_drop_outlined,
};

IconData iconFor(String? key, {IconData fallback = Icons.circle_outlined}) {
  if (key == null) return fallback;
  return kIconRegistry[key] ?? fallback;
}

const List<String> kIconPickerKeys = [
  'food',
  'coffee',
  'grocery',
  'takeout',
  'transport',
  'metro',
  'taxi',
  'fuel',
  'shopping',
  'daily',
  'clothes',
  'digital',
  'supermarket',
  'housing',
  'rent',
  'utilities',
  'furniture',
  'entertainment',
  'movies',
  'games',
  'travel',
  'fitness',
  'medical',
  'medicine',
  'education',
  'books',
  'courses',
  'social',
  'redpacket',
  'gift',
  'salary',
  'bonus',
  'sidejob',
  'investment',
  'refund',
  'pet',
  'phone',
  'music',
  'star',
  'heart',
  'home',
  'receipt',
  'label',
  'child',
  'water',
  'cash',
  'bank',
  'credit_card',
  'savings',
  'crypto',
  'other',
];

const List<int> kColorPalette = [
  0xFF0E9F87,
  0xFF3B82F6,
  0xFF8B5CF6,
  0xFFF59E0B,
  0xFFEF4444,
  0xFFEC4899,
  0xFF10B981,
  0xFF06B6D4,
  0xFF6366F1,
  0xFF84CC16,
  0xFFF97316,
  0xFF64748B,
];

Color colorOf(int value) => Color(value);

Color tint(Color c, double opacity) => c.withValues(alpha: opacity);

DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month);

DateTime addMonths(DateTime d, int months) =>
    DateTime(d.year, d.month + months);

bool sameMonth(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month;

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

int daysInMonth(DateTime d) => DateTime(d.year, d.month + 1, 0).day;

String monthKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

DateTime? parseDateLoose(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final iso = DateTime.tryParse(text);
  if (iso != null) return iso;
  final m = RegExp(r'(\d{4})[-/年](\d{1,2})[-/月](\d{1,2})').firstMatch(text);
  if (m != null) {
    return DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }
  final md = RegExp(r'^(\d{1,2})[-/月](\d{1,2})日?$').firstMatch(text);
  if (md != null) {
    return DateTime(
      DateTime.now().year,
      int.parse(md.group(1)!),
      int.parse(md.group(2)!),
    );
  }
  return null;
}
