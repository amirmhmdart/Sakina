import 'dart:math' as math;

import 'package:adhan/adhan.dart' as ad;
import 'package:hijri/hijri_calendar.dart';

import 'settings.dart';

/// Prayer times computed on the device (no network), from the user's settings.
class DayTimes {
  DayTimes(this.date, this.times);
  final DateTime date;
  final Map<Prayer, DateTime> times;
}

class PrayerEngine {
  static final _cache = <String, DayTimes>{};
  static String _sig = '';

  static ad.CalculationParameters _params(Settings s, DateTime day) {
    final m = ad.CalculationMethod.values.firstWhere((e) => e.name == s.method, orElse: () => ad.CalculationMethod.egyptian);
    final p = m.getParameters();
    if (m == ad.CalculationMethod.egyptian) {
      // Matched to AlMosaly (the most trusted Egyptian app) to the minute, checked against it on
      // 28 Nov 2026 in Badrashin: Fajr at 20° (not the textbook 19.5°), Isha 17.5°, and no extra
      // minute on Dhuhr (the adhan package adds +1). Times are rounded to the nearest minute.
      p.fajrAngle = 20;
      p.ishaAngle = 17.5;
      p.methodAdjustments = ad.PrayerAdjustments();
    }
    p.madhab = s.hanafiAsr ? ad.Madhab.hanafi : ad.Madhab.shafi;
    if (s.fajrAngle != null) p.fajrAngle = s.fajrAngle!;
    if (s.ishaAngle != null) {
      p.ishaAngle = s.ishaAngle;
      p.ishaInterval = 0;
    }
    if (s.ishaInterval > 0) p.ishaInterval = s.ishaInterval;
    // Umm al-Qura: isha is 120 minutes after maghrib during Ramadan
    if (s.method == 'umm_al_qura' && s.ramadanIsha && HijriCalendar.fromDate(day).hMonth == 9 && p.ishaInterval > 0) p.ishaInterval = 120;
    final lat = s.lat.abs();
    p.highLatitudeRule = switch (s.highLat) {
      'seventh' => ad.HighLatitudeRule.seventh_of_the_night,
      'twilight' => ad.HighLatitudeRule.twilight_angle,
      'middle' => ad.HighLatitudeRule.middle_of_the_night,
      _ => lat > 48 ? ad.HighLatitudeRule.seventh_of_the_night : ad.HighLatitudeRule.middle_of_the_night,
    };
    if (p.highLatitudeRule == ad.HighLatitudeRule.twilight_angle) p.ishaAngle ??= 17;
    return p;
  }

  static ad.PrayerTimes _raw(DateTime day, Settings s) =>
      ad.PrayerTimes(ad.Coordinates(s.lat, s.lng), ad.DateComponents.from(day), _params(s, day));

  static DayTimes forDate(DateTime day, [Settings? settings]) {
    final s = settings ?? Settings.I;
    final sig = '${s.lat},${s.lng},${s.method},${s.hanafiAsr},${s.offsets},${s.highLat},${s.fajrAngle},${s.ishaAngle},${s.ishaInterval},${s.ramadanIsha},${s.dstShift}';
    if (sig != _sig) {
      _cache.clear();
      _sig = sig;
    }
    final key = '${day.year}-${day.month}-${day.day}';
    final hit = _cache[key];
    if (hit != null) return hit;
    final pt = _raw(day, s);
    DateTime adj(DateTime t, Prayer p) => t.toLocal().add(Duration(minutes: (s.offsets[p.name] ?? 0) + s.dstShift * 60));
    final r = DayTimes(DateTime(day.year, day.month, day.day), {
      Prayer.fajr: adj(pt.fajr, Prayer.fajr),
      Prayer.sunrise: adj(pt.sunrise, Prayer.sunrise),
      Prayer.dhuhr: adj(pt.dhuhr, Prayer.dhuhr),
      Prayer.asr: adj(pt.asr, Prayer.asr),
      Prayer.maghrib: adj(pt.maghrib, Prayer.maghrib),
      Prayer.isha: adj(pt.isha, Prayer.isha),
    });
    if (_cache.length > 90) _cache.clear();
    _cache[key] = r;
    return r;
  }

  /// Middle of the night and the start of its last third (from maghrib to the next fajr).
  static (DateTime, DateTime) night(DateTime day) {
    final t = forDate(day).times;
    final nextFajr = forDate(day.add(const Duration(days: 1))).times[Prayer.fajr]!;
    final len = nextFajr.difference(t[Prayer.maghrib]!);
    return (t[Prayer.maghrib]!.add(len ~/ 2), t[Prayer.maghrib]!.add(len * 2 ~/ 3));
  }

  static DayTimes today() => forDate(DateTime.now());

  /// The next obligatory prayer (sunrise excluded) and its time; rolls over to tomorrow's Fajr.
  static (Prayer, DateTime) next([DateTime? now]) {
    final n = now ?? DateTime.now();
    final t = forDate(n).times;
    for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) {
      if (t[p]!.isAfter(n)) return (p, t[p]!);
    }
    final tm = forDate(n.add(const Duration(days: 1))).times;
    return (Prayer.fajr, tm[Prayer.fajr]!);
  }

  /// The prayer whose time has most recently started (null before Fajr).
  static Prayer? current([DateTime? now]) {
    final n = now ?? DateTime.now();
    final t = forDate(n).times;
    Prayer? cur;
    for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) {
      if (!t[p]!.isAfter(n)) cur = p;
    }
    return cur;
  }

  static double qibla([Settings? settings]) {
    final s = settings ?? Settings.I;
    return ad.Qibla(ad.Coordinates(s.lat, s.lng)).direction;
  }

  /// Great-circle distance to the Kaaba in km.
  static double distanceToMakkah([Settings? settings]) {
    final s = settings ?? Settings.I;
    const lat2 = 21.4225, lng2 = 39.8262;
    const r = 6371.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - s.lat), dLng = rad(lng2 - s.lng);
    final a = math.pow(math.sin(dLat / 2), 2) + math.cos(rad(s.lat)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.sqrt(a));
  }
}

String fmtTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'ص' : 'م'}';
}

String two(int n) => n.toString().padLeft(2, '0');

const _gMonths = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
const _wd = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const _hMonths = ['محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة', 'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة'];

String gregorianLabel(DateTime d) => '${_wd[d.weekday - 1]} ${d.day} ${_gMonths[d.month - 1]}';
String gregorianFull(DateTime d) => '${d.day} ${_gMonths[d.month - 1]} ${d.year}';
String weekday(DateTime d) => _wd[d.weekday - 1];

String hijriLabel(DateTime d, {int adjust = 0}) {
  final h = HijriCalendar.fromDate(d.add(Duration(days: adjust)));
  return '${h.hDay} ${_hMonths[h.hMonth - 1]} ${h.hYear}';
}

bool isFriday(DateTime d) => d.weekday == DateTime.friday;

String prayerLabel(Prayer p, DateTime day) => p == Prayer.dhuhr && isFriday(day) ? 'الجمعة' : prayerNames[p]!;

/// Approximate display window, with the sunrise and noon margins used in Egypt.
class Duha {
  static const afterSunrise = 25;
  static const beforeDhuhr = 5;

  static (DateTime, DateTime)? window(Map<Prayer, DateTime> times) {
    final start = times[Prayer.sunrise]!.add(const Duration(minutes: afterSunrise));
    final end = times[Prayer.dhuhr]!.subtract(const Duration(minutes: beforeDhuhr));
    return start.isBefore(end) ? (start, end) : null;
  }
}

/// The three times a voluntary prayer is forbidden (حديث عقبة بن عامر، صحيح مسلم): as the sun rises
/// until it is up, at its zenith until it passes, and as it sets. Their length is the common estimate.
class Nahy {
  static const afterSunrise = 15, beforeDhuhr = 10, beforeMaghrib = 15; // minutes

  /// The window [now] is in (its name and when it ends), or null.
  static (String, DateTime)? at(DateTime now) {
    final t = PrayerEngine.forDate(now).times;
    final sunrise = t[Prayer.sunrise]!, dhuhr = t[Prayer.dhuhr]!, maghrib = t[Prayer.maghrib]!;
    final w = [
      ('الشروق', sunrise, sunrise.add(const Duration(minutes: afterSunrise))),
      ('الزوال', dhuhr.subtract(const Duration(minutes: beforeDhuhr)), dhuhr),
      ('الغروب', maghrib.subtract(const Duration(minutes: beforeMaghrib)), maghrib),
    ];
    for (final (name, from, to) in w) {
      if (!now.isBefore(from) && now.isBefore(to)) return (name, to);
    }
    return null;
  }
}
