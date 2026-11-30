import 'dart:convert';

import 'package:http/http.dart' as http;

/// Today's price of a gram of 24-karat gold in the owner's currency, for «حاسبة الزكاة».
/// The world price (gold-api.com, an ounce in dollars) turned into the local currency at today's
/// rate (open.er-api.com). Both are free and keyless; nothing about the owner is sent.
class Gold {
  static const _ounce = 31.1034768;

  /// (price per gram, currency code), or null when offline.
  static Future<double?> gramPrice(String currency) async {
    try {
      final g = await http.get(Uri.parse('https://api.gold-api.com/price/XAU')).timeout(const Duration(seconds: 10));
      final usdOunce = (jsonDecode(g.body)['price'] as num).toDouble();
      var rate = 1.0;
      if (currency != 'USD') {
        final r = await http.get(Uri.parse('https://open.er-api.com/v6/latest/USD')).timeout(const Duration(seconds: 10));
        rate = ((jsonDecode(r.body)['rates'] as Map)[currency] as num).toDouble();
      }
      return usdOunce / _ounce * rate;
    } catch (_) {
      return null;
    }
  }

  /// The currency where the owner is (from the prayer-times location; rough boxes, small countries first).
  static String currencyAt(double lat, double lng) {
    bool box(double a, double b, double c, double d) => lat >= a && lat <= b && lng >= c && lng <= d;
    if (box(25.5, 26.4, 50.3, 50.9)) return 'BHD';
    if (box(24.4, 26.2, 50.7, 51.7)) return 'QAR';
    if (box(28.5, 30.1, 46.5, 48.5)) return 'KWD';
    if (box(22.6, 26.1, 51.5, 56.4)) return 'AED';
    if (box(29.1, 33.4, 34.9, 39.3)) return 'JOD';
    if (box(31.2, 33.4, 34.2, 35.6)) return 'ILS';
    if (box(33, 34.7, 35.1, 36.6)) return 'LBP';
    if (box(32.3, 37.3, 35.7, 42.4)) return 'SYP';
    if (box(22, 31.7, 24.7, 36.9)) return 'EGP';
    if (box(16.6, 26.4, 52, 59.9)) return 'OMR';
    if (box(12, 19, 42.5, 54)) return 'YER';
    if (box(16, 32.2, 34.5, 55.7)) return 'SAR';
    if (box(29, 37.4, 38.8, 48.6)) return 'IQD';
    if (box(35.8, 42.2, 25.6, 44.8)) return 'TRY';
    if (box(8.7, 22, 21.8, 38.6)) return 'SDG';
    if (box(19.5, 33.2, 9.3, 24.7)) return 'LYD';
    if (box(30.2, 37.6, 7.5, 11.6)) return 'TND';
    if (box(19, 37.1, -8.7, 12)) return 'DZD';
    if (box(27.6, 35.9, -13.2, -1)) return 'MAD';
    if (box(23.5, 37.1, 60.8, 77.9)) return 'PKR';
    if (box(-11, 6, 95, 141)) return 'IDR';
    if (box(0.8, 7.4, 99.6, 119.3)) return 'MYR';
    if (box(49.9, 58.7, -8.2, 1.8)) return 'GBP';
    if (box(36, 60, -10, 25)) return 'EUR';
    if (box(42, 70, -141, -52)) return 'CAD';
    return 'USD';
  }

  static const names = {
    'EGP': 'جنيه', 'SAR': 'ريال', 'AED': 'درهم', 'KWD': 'دينار', 'QAR': 'ريال', 'BHD': 'دينار', 'OMR': 'ريال',
    'JOD': 'دينار', 'ILS': 'شيكل', 'LBP': 'ليرة', 'SYP': 'ليرة', 'YER': 'ريال', 'IQD': 'دينار', 'TRY': 'ليرة',
    'SDG': 'جنيه', 'LYD': 'دينار', 'TND': 'دينار', 'DZD': 'دينار', 'MAD': 'درهم', 'PKR': 'روبية', 'IDR': 'روبية',
    'MYR': 'رينغيت', 'GBP': 'جنيه إسترليني', 'EUR': 'يورو', 'CAD': 'دولار كندي', 'USD': 'دولار',
  };
}
