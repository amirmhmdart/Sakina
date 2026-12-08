import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Surah {
  Surah(this.n, this.name, this.meccan, this.ayat);
  final int n;
  final String name;
  final bool meccan;
  final List<String> ayat;
}

/// Uthmani text bundled offline (CC BY-SA 4.0, see assets/quran/LICENSE.txt).
class Quran {
  static List<Surah>? _cache;

  static Future<List<Surah>> load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString('assets/quran/quran.json');
    final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    _cache = [for (final s in list) Surah(s['n'] as int, s['name'] as String, s['t'] == 'm', (s['v'] as List).cast<String>())];
    return _cache!;
  }
}

/// Madinah mushaf layout: where each of the 604 pages, 30 juz and 240 hizb quarters starts.
class QuranMeta {
  static List<(int, int)> pages = [], juzs = [], quarters = [];

  static Future<void> load() async {
    if (pages.isNotEmpty) return;
    final j = jsonDecode(await rootBundle.loadString('assets/quran/meta.json')) as Map<String, dynamic>;
    List<(int, int)> read(String k) => [for (final r in (j[k] as List)) ((r as List)[0] as int, r[1] as int)];
    pages = read('p');
    juzs = read('j');
    quarters = read('h');
  }

  static int _cmp((int, int) a, (int, int) b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2;

  static int _indexOf(List<(int, int)> starts, int s, int a) {
    var i = 0;
    for (var k = 0; k < starts.length; k++) {
      if (_cmp(starts[k], (s, a)) <= 0) {
        i = k;
      } else {
        break;
      }
    }
    return i;
  }

  static int pageOf(int s, int a) => _indexOf(pages, s, a) + 1;
  static int juzOf(int s, int a) => _indexOf(juzs, s, a) + 1;
  static int hizbOf(int s, int a) => _indexOf(quarters, s, a) ~/ 4 + 1;
  /// 0..3: which quarter of its hizb (none, ¼, ½, ¾).
  static int quarterOf(int s, int a) => _indexOf(quarters, s, a) % 4;

  /// The ayat on a page (1-based page), as (surah, ayah) pairs in reading order.
  static List<(int, int)> ayatOn(int page, List<Surah> all) {
    final start = pages[page - 1];
    final end = page < pages.length ? pages[page] : (115, 1);
    final out = <(int, int)>[];
    var s = start.$1, a = start.$2;
    while (_cmp((s, a), end) < 0 && s <= 114) {
      out.add((s, a));
      a++;
      if (a > all[s - 1].ayat.length) {
        s++;
        a = 1;
      }
    }
    return out;
  }
}

/// Numbers in the interface are written 0–9 (times, counts, pages, ayah numbers in labels).
String arabicDigits(int n) => n.toString();

/// «دقيقة» as said after a number: 3–10 take «دقايق», the rest «دقيقة».
String minWord(int n) => n >= 3 && n <= 10 ? 'دقايق' : 'دقيقة';

/// A count with its noun the way Arabic says it: 1 → «ساعة»، 2 → «ساعتين»، 3–10 → «3 ساعات»، 11+ → «11 ساعة».
String countAr(int n, String one, String two, String few) => switch (n) {
      1 => one,
      2 => two,
      <= 10 => '$n $few',
      _ => '$n $one',
    };

/// Inside the mushaf only (the ayah ornament and the page number, as printed): 0–9.
String mushafDigits(int n) {
  const d = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return n.toString().split('').map((c) => d[int.parse(c)]).join();
}

/// Where the reader stopped: the exact ayah, saved while reading (surah reader and mushaf).
/// «آية اليوم» (Today and the home-screen widget): complete ayat, chosen for calm and hope.
const ayahPicks = [
  (13, 28), (94, 5), (94, 6), (2, 152), (93, 5), (93, 3), (3, 139), (2, 153), (2, 45), (14, 7), (20, 25),
  (33, 41), (55, 13), (3, 8), (2, 201), (29, 69), (65, 3), (40, 60), (39, 53), (25, 74), (20, 46), (2, 186),
];

/// The day's pick (the same all day, a new one each day).
int ayahPickOf(DateTime day) => day.difference(DateTime(day.year)).inDays % ayahPicks.length;

/// The stop you set by hand («علّم وقفتي هنا» on an ayah): it stays put while you read or look
/// around elsewhere, until you move it or take it off. «كمّل» and the «وقفت هنا» ribbon follow it
/// when it's there; the khatma keeps counting from [ReadMark] (where you actually read).
class StopPin {
  static final notifier = ValueNotifier<ReadMark?>(null);
  static const key = 'read.pin';

  static Future<ReadMark?> load() async {
    final v = (await SharedPreferences.getInstance()).getString(key);
    if (v == null) return notifier.value = null;
    final p = v.split(':').map(int.parse).toList();
    return notifier.value = ReadMark(p[0], p[1], DateTime.fromMillisecondsSinceEpoch(p[2]));
  }

  static Future<void> set(int s, int a) async {
    final m = ReadMark(s, a, DateTime.now());
    notifier.value = m;
    await (await SharedPreferences.getInstance()).setString(key, '$s:$a:${m.at.millisecondsSinceEpoch}');
  }

  static Future<void> clear() async {
    notifier.value = null;
    await (await SharedPreferences.getInstance()).remove(key);
  }

  static bool isAt(int s, int a) => notifier.value?.s == s && notifier.value?.a == a;
}

class ReadMark {
  ReadMark(this.s, this.a, this.at);
  final int s;
  final int a;
  final DateTime at;

  static final notifier = ValueNotifier<ReadMark?>(null);
  static const _key = 'read.mark';

  static Future<ReadMark?> load() async {
    final sp = await SharedPreferences.getInstance();
    final v = sp.getString(_key);
    if (v == null) {
      // Older builds only kept the surah.
      final s = sp.getInt('quran.last');
      notifier.value = s == null ? null : ReadMark(s, 1, DateTime.now());
      return notifier.value;
    }
    final p = v.split(':').map(int.tryParse).toList();
    if (p.length != 3 || p.any((value) => value == null)) return notifier.value = null;
    return notifier.value = ReadMark(p[0]!, p[1]!, DateTime.fromMillisecondsSinceEpoch(p[2]!));
  }

  static void Function()? onSaved;

  static Future<void> save(int s, int a, {DateTime? at}) async {
    final m = ReadMark(s, a, at ?? DateTime.now());
    notifier.value = m;
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_key, '$s:$a:${m.at.millisecondsSinceEpoch}');
    await sp.setInt('quran.last', s);
    onSaved?.call();
  }

  static Future<bool> applyWearPosition(String payload) async {
    final parts = payload.split(':').map(int.tryParse).toList();
    if (parts.length != 3 || parts.any((p) => p == null)) return false;
    final (s, a, epoch) = (parts[0]!, parts[1]!, parts[2]!);
    if (s < 1 || s > 114 || a < 1 || epoch <= 0) return false;
    if (a > (await Quran.load())[s - 1].ayat.length) return false;
    await QuranMeta.load();
    if (notifier.value == null) await load();
    final at = DateTime.fromMillisecondsSinceEpoch(epoch);
    final current = notifier.value;
    if (current != null && !at.isAfter(current.at)) return false;
    await save(s, a, at: at);
    await (await SharedPreferences.getInstance()).setInt('mushaf.last', QuranMeta.pageOf(s, a));
    return true;
  }

  /// "من شوية" / "من 3 ساعات" / "امبارح" / "من 4 أيام".
  String get ago {
    final d = DateTime.now().difference(at);
    if (d.inMinutes < 10) return 'من شوية';
    if (d.inHours < 1) return 'من ${arabicDigits(d.inMinutes)} ${minWord(d.inMinutes)}';
    if (d.inHours < 24) return 'من ${countAr(d.inHours, 'ساعة', 'ساعتين', 'ساعات')}';
    if (d.inDays == 1) return 'امبارح';
    return 'من ${countAr(d.inDays, 'يوم', 'يومين', 'أيام')}';
  }
}

/// A khatma that follows your reading by itself: progress is the mushaf page of your last stop,
/// and each day gets a wird (pages) so you finish on time. No ticking boxes by hand.
class KhatmaPlan {
  KhatmaPlan({required this.days, required this.started, this.completed = 0, this.dayKey = '', this.dayStartPage = 1, this.dayTarget = 0, this.intent = '', this.celebrated = false, this.streak = 0, List<Map<String, dynamic>>? history})
      : history = history ?? [];
  int days;
  DateTime started;
  int completed;
  String dayKey;
  int dayStartPage;
  int dayTarget;
  /// The niyyah: "لروح جدتي", "بنية الشفاء لأمي"… shown on the card and at the celebration.
  String intent;
  bool celebrated;
  /// Days in a row the daily wird was finished.
  int streak;
  /// Finished khatmas: {'at': millis, 'days': n, 'intent': s}.
  final List<Map<String, dynamic>> history;

  static const _key = 'khatma.plan';
  static const pages = 604;
  static final notifier = ValueNotifier<KhatmaPlan?>(null);

  static String _today() {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }

  static Future<KhatmaPlan?> load() async {
    final v = (await SharedPreferences.getInstance()).getString(_key);
    if (v == null) return notifier.value = null;
    final j = jsonDecode(v) as Map<String, dynamic>;
    return notifier.value = KhatmaPlan(
      days: j['days'] ?? 30,
      started: DateTime.fromMillisecondsSinceEpoch(j['started'] ?? 0),
      completed: j['completed'] ?? 0,
      dayKey: j['dayKey'] ?? '',
      dayStartPage: j['dayStartPage'] ?? 1,
      dayTarget: j['dayTarget'] ?? 0,
      intent: j['intent'] ?? '',
      celebrated: j['celebrated'] ?? false,
      streak: j['streak'] ?? 0,
      history: [for (final h in (j['history'] as List? ?? [])) Map<String, dynamic>.from(h as Map)],
    );
  }

  Future<void> save() async {
    notifier.value = this;
    await (await SharedPreferences.getInstance()).setString(
      _key,
      jsonEncode({
        'days': days,
        'started': started.millisecondsSinceEpoch,
        'completed': completed,
        'dayKey': dayKey,
        'dayStartPage': dayStartPage,
        'dayTarget': dayTarget,
        'intent': intent,
        'celebrated': celebrated,
        'streak': streak,
        'history': history,
      }),
    );
  }

  /// Start (or restart) a khatma of [days] days from the first page.
  static Future<KhatmaPlan> start(int days, {String intent = ''}) async {
    final old = await load();
    final p = KhatmaPlan(days: days, started: DateTime.now(), completed: old?.completed ?? 0, intent: intent, history: old?.history, streak: old?.streak ?? 0);
    await ReadMark.save(1, 1);
    p._newDay(1);
    await p.save();
    return p;
  }

  int get daysLeft => (days - DateTime.now().difference(DateTime(started.year, started.month, started.day)).inDays).clamp(1, days);

  void _newDay(int page) {
    dayKey = _today();
    dayStartPage = page;
    dayTarget = ((pages - page + 1) / daysLeft).ceil().clamp(1, pages);
  }

  /// Adjust the deadline without moving the reading stop or changing today's starting page.
  Future<void> redistribute(int page, {int extraDays = 0}) async {
    await sync(page);
    days += extraDays;
    final alreadyRead = readToday(page);
    dayTarget = (alreadyRead + ((pages - page + 1) / daysLeft).ceil()).clamp(1, pages);
    await save();
  }

  /// Call with the page of your current stop; rolls the daily wird over at midnight.
  Future<void> sync(int page) async {
    if (dayKey != _today()) {
      // Yesterday's wird done? Keep the streak; a missed day resets it.
      if (dayKey.isNotEmpty) streak = page - dayStartPage >= dayTarget ? streak + 1 : 0;
      _newDay(page);
      await save();
    }
  }

  /// Records the finished khatma (once) for the history and the count.
  Future<void> markFinished() async {
    if (celebrated) return;
    celebrated = true;
    completed++;
    history.insert(0, {'at': DateTime.now().millisecondsSinceEpoch, 'days': DateTime.now().difference(started).inDays + 1, 'intent': intent});
    await save();
  }

  int readToday(int page) => (page - dayStartPage).clamp(0, pages);
  int leftToday(int page) => (dayTarget - readToday(page)).clamp(0, dayTarget);
  double progress(int page) => (page / pages).clamp(0, 1);
  bool finished(int page) => page >= pages;
}
