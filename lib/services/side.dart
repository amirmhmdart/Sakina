import 'dart:convert';

import 'package:flutter/services.dart';

import '../data/adhkar.dart';
import '../data/prayer.dart';
import '../data/settings.dart';
import 'updates.dart' show kPlayStore;

/// «أذكار على جنب الشاشة»: builds what the native card shows (SideDhikr.kt) and when.
/// Every text is a sourced dhikr from the app (or one of the owner's own), with its source under it.
class Side {
  static const _ch = MethodChannel('sakina/side');

  /// The salawat line for the daily wird, with its source.
  static const salawat = 'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ\n«مَن صلّى عليَّ واحدةً صلّى الله عليه بها عشرًا» · رواه مسلم';

  static String _card(Dhikr d) => '${d.text}\n${d.source}';

  /// Short adhkar from the daily chapters (the long ones don't fit a side card).
  static List<String> pool() {
    final s = Settings.I;
    final short = <String>[];
    for (final c in chapters) {
      if (c.group != 'يومي') continue;
      for (final d in c.items) {
        if (d.text.length <= 110 && !short.contains(_card(d))) short.add(_card(d));
      }
    }
    final mine = [for (final m in s.myAdhkar) m['t'] as String];
    final out = <String>[];
    // the salawat every other card when its wird is on
    for (var i = 0; i < short.length; i++) {
      out.add(short[i]);
      if (s.sideSalawat && i.isOdd) out.add(salawat);
    }
    return [...mine, ...out];
  }

  static Map<String, dynamic> _config() {
    final s = Settings.I;
    final t = PrayerEngine.today().times;
    Map<String, dynamic>? window(String key, DateTime from, DateTime to, String chapter) {
      if (!s.sideDaily || s.adhkarRead(key)) return null;
      final c = chapters.firstWhere((c) => c.title == chapter);
      return {'from': from.millisecondsSinceEpoch, 'to': to.millisecondsSinceEpoch, 'items': [for (final d in c.items) if (d.text.length <= 260) _card(d)]};
    }

    return {
      'on': s.sideOn && !kPlayStore, // not in the Google Play build (no «display over other apps» there)
      'every': s.sideEvery,
      'from': s.sideFrom,
      'to': s.sideTo,
      'pool': pool(),
      'morning': window('morning', t[Prayer.fajr]!, t[Prayer.fajr]!.add(const Duration(hours: 3)), 'أذكار الصباح'),
      'evening': window('evening', t[Prayer.asr]!, t[Prayer.maghrib]!.add(const Duration(hours: 1)), 'أذكار المساء'),
    };
  }

  static Future<void> sync() async {
    try {
      await _ch.invokeMethod('configure', {'json': jsonEncode(_config())});
    } catch (_) {}
  }

  static Future<bool> canDraw() async {
    try {
      return await _ch.invokeMethod<bool>('canDraw') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> ask() async {
    try {
      await _ch.invokeMethod('ask');
    } catch (_) {}
  }

  static Future<void> preview() async {
    try {
      await _ch.invokeMethod('preview', {'json': jsonEncode({..._config(), 'on': true})});
      if (!Settings.I.sideOn) await sync(); // put the real (off) config back
    } catch (_) {}
  }
}
