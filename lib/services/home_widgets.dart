import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:hijri/hijri_calendar.dart';

import '../data/adhkar.dart';
import '../data/prayer.dart';
import '../data/quran.dart';
import '../data/settings.dart';
import '../screens/today.dart' show nextOccasion;
import '../theme.dart' show skyAccent;
import '../widgets/sky_scenes.dart';

/// Everything the ten home-screen widgets draw, handed to the native side in one JSON.
/// The widgets redraw themselves every minute from it, so it carries ten days ahead and keeps
/// working even if the app isn't opened for a while.
class HomeWidgets {
  static const _ch = MethodChannel('sakina/files');
  static String _last = '';

  /// Chapters the «ذكر الوقت» widget walks through, by time of day.
  static const _chapters = {'morning': 'أذكار الصباح', 'evening': 'أذكار المساء', 'after': 'الأذكار بعد السلام', 'sleep': 'أذكار النوم'};

  static Future<void> push() async {
    try {
      final json = jsonEncode(await _build());
      if (json == _last) return;
      _last = json;
      await _ch.invokeMethod('widgets', {'data': json});
    } catch (_) {
      // not on Android, or the widgets aren't placed: nothing to do
    }
  }

  static Future<Map<String, dynamic>> _build() async {
    final s = Settings.I;
    final now = DateTime.now();
    final days = <Map<String, dynamic>>[];
    for (var d = 0; d < 10; d++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      final t = PrayerEngine.forDate(day).times;
      final h = HijriCalendar.fromDate(day.add(Duration(days: s.hijriAdjust)));
      final occ = nextOccasion(day, s.hijriAdjust);
      days.add({
        'd': Settings.dayKey(day),
        'wd': weekday(day),
        'g': gregorianFull(day).replaceFirst(' ${day.year}', ''),
        'hd': h.hDay,
        'hm': hijriLabel(day, adjust: s.hijriAdjust).replaceFirst('${h.hDay} ', '').replaceFirst(' ${h.hYear}', ''),
        'hy': h.hYear,
        if (occ != null) 'occ': [occ.$1, occ.$2],
        'p': [
          for (final p in Prayer.values) [p.name, prayerLabel(p, day), t[p]!.millisecondsSinceEpoch],
        ],
      });
    }

    Map<String, dynamic>? read;
    // the stop you set by hand comes first, else where you last read
    final mark = StopPin.notifier.value ?? await StopPin.load() ?? ReadMark.notifier.value ?? await ReadMark.load();
    if (mark != null) {
      final all = await Quran.load();
      await QuranMeta.load();
      final surah = all[(mark.s - 1).clamp(0, 113)];
      final a = mark.a.clamp(1, surah.ayat.length);
      final page = QuranMeta.pageOf(surah.n, a);
      final plan = KhatmaPlan.notifier.value ?? await KhatmaPlan.load();
      read = {
        's': surah.n,
        'name': surah.name,
        'a': a,
        'page': page,
        'juz': QuranMeta.juzOf(surah.n, a),
        'text': surah.ayat[a - 1],
        if (plan != null) 'khatma': {'pct': plan.progress(page), 'left': plan.leftToday(page), 'juz': QuranMeta.juzOf(surah.n, a)},
      };
    }

    // «آية اليوم» for the next week (the widget shows the day's own)
    final quran = await Quran.load();
    final ayat = [
      for (var d = 0; d < 7; d++)
        () {
          final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
          final (sn, an) = ayahPicks[ayahPickOf(day)];
          final surah = quran[sn - 1];
          return {'d': Settings.dayKey(day), 's': sn, 'a': an, 'name': surah.name, 'text': surah.ayat[an - 1]};
        }(),
    ];

    return {
      'v': 2,
      'quranStreak': Settings.readingStreak(s.quranDays, now),
      'adhkarStreak': Settings.readingStreak(s.adhkarDays, now),
      'ayat': ayat,
      'city': s.city,
      'days': days,
      'prayed': {'day': Settings.dayKey(), 'map': s.prayedToday},
      // the app's own paintings behind the widgets: the one the owner fixed (a family or «سمايا»),
      // or, on «تلقائي», each family's first painting so the widget follows the time of day by itself
      'sky': {
        'fixed': s.skyScene == 0 ? 0 : SkyScene.current(null, 0),
        'fam': [for (final f in SkyScene.families) f.$2.first],
        'crest': {for (var i = 1; i <= 20; i++) '$i': SkyScene.all[i].crest ?? 0.41},
        'accent': skyAccent().toARGB32(),
      },
      'read': ?read,
      'adhkar': {
        for (final e in _chapters.entries)
          e.key: {
            'title': e.value,
            'items': [
              for (final d in chapters.firstWhere((c) => c.title == e.value).items) [d.text, d.count, d.source],
            ],
          },
      },
      // the tasbih after prayer (Sahih Muslim): 33 of each
      'tasbih': [
        ['سُبْحَانَ اللَّهِ', 33],
        ['الْحَمْدُ لِلَّهِ', 33],
        ['اللَّهُ أَكْبَرُ', 33],
      ],
    };
  }
}
