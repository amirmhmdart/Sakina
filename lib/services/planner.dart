import 'package:hijri/hijri_calendar.dart';

import '../data/adhkar.dart';
import '../data/prayer.dart';
import '../data/quran.dart' show countAr;
import '../data/settings.dart';

/// What kind of reminder. The order is the priority when a day has more than the cap.
enum PingKind { occasion, morning, evening, kahf, salawat, wird, fridayHour, whiteDays }

/// One calm, non-adhan reminder the planner decided to send.
class Ping {
  Ping(this.kind, this.when, this.title, this.body, {this.big, required this.payload, this.actions = const []});
  final PingKind kind;
  DateTime when;
  final String title;
  final String body;
  /// The full text for the expanded notification (and the watch, which shows it whole).
  final String? big;
  final String payload;
  /// (id, label) buttons, handled in the background.
  final List<(String, String)> actions;

  /// How long it stays in the shade before it leaves by itself.
  Duration get life => switch (kind) {
        PingKind.occasion || PingKind.whiteDays => const Duration(hours: 6),
        PingKind.fridayHour => const Duration(minutes: 50),
        _ => const Duration(hours: 3),
      };
}

/// The khatma's state for the day, so the wird reminder is skipped once it's read.
class WirdState {
  const WirdState({required this.active, required this.leftToday, required this.target});
  final bool active;
  final int leftToday;
  final int target;
}

/// The one place that decides which reminders go out and when. Rules:
/// - nothing but the adhan between [Settings.quietFrom] and Fajr;
/// - at most [Settings.dailyCap] reminders a day, by priority (occasions first);
/// - never two reminders within 30 minutes of each other, or within 10 minutes of an adhan;
/// - nothing already done today (adhkar read, wird finished);
/// - each category has its own switch.
class Planner {
  static const gap = Duration(minutes: 30);

  static List<Ping> plan({required DateTime now, int days = 10, Settings? settings, WirdState? wird}) {
    final s = settings ?? Settings.I;
    final out = <Ping>[];
    for (var d = 0; d < days; d++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      out.addAll(_day(day, now, s, d == 0 ? wird : (wird == null ? null : WirdState(active: wird.active, leftToday: wird.target, target: wird.target))));
    }
    return out;
  }

  static List<Ping> _day(DateTime day, DateTime now, Settings s, WirdState? wird) {
    final t = PrayerEngine.forDate(day, s).times;
    final fajr = t[Prayer.fajr]!, dhuhr = t[Prayer.dhuhr]!, asr = t[Prayer.asr]!, maghrib = t[Prayer.maghrib]!, isha = t[Prayer.isha]!;
    final today = Settings.dayKey(day) == Settings.dayKey(now);
    final c = <Ping>[];

    if (s.occasionReminder) c.addAll(_occasions(day, s, fajr, dhuhr, maghrib));

    if (s.morningReminder && !(today && s.adhkarRead('morning'))) {
      c.add(Ping(PingKind.morning, fajr.add(const Duration(minutes: 25)), 'أذكار الصباح', 'ابدأ يومك بذكر الله',
          big: adhkarDigest(chapters[0]), payload: 'adhkar:morning', actions: const [('read_morning', 'قريت ✓')]));
    }
    if (s.eveningReminder && !(today && s.adhkarRead('evening'))) {
      c.add(Ping(PingKind.evening, asr.add(const Duration(minutes: 30)), 'أذكار المساء', 'قبل المغرب، دقايق مع ذكر الله',
          big: adhkarDigest(chapters[1]), payload: 'adhkar:evening', actions: const [('read_evening', 'قريت ✓')]));
    }
    if (isFriday(day) && s.kahfReminder) {
      c.add(Ping(PingKind.kahf, dhuhr.subtract(const Duration(hours: 2)), 'سورة الكهف', 'الجمعة · اقرأ سورة الكهف قبل الصلاة',
          big: '«من قرأ سورة الكهف في يوم الجمعة أضاء له من النور ما بين الجمعتين»\nرواه الحاكم والبيهقي، وصحّحه الألباني', payload: 'quran:18'));
    }
    // the salawat: once a day if chosen, and twice on Friday (morning and after asr)
    const salawatBig = 'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ';
    if (isFriday(day) && s.salawatFriday) {
      const big = '$salawatBig\n\n«إنّ من أفضل أيامكم يوم الجمعة… فأكثروا عليّ من الصلاة فيه، فإن صلاتكم معروضة عليّ»\nرواه أبو داود والنسائي وابن ماجه، وصحّحه الألباني';
      c.add(Ping(PingKind.salawat, fajr.add(const Duration(hours: 3)), 'الصلاة على النبي ﷺ', 'يوم الجمعة، أكثِر من الصلاة على النبي', big: big, payload: 'salawat'));
      c.add(Ping(PingKind.salawat, asr.add(const Duration(minutes: 45)), 'الصلاة على النبي ﷺ', 'ما زال في الجمعة وقت للصلاة على النبي', big: big, payload: 'salawat'));
    } else if (s.salawatDaily) {
      c.add(Ping(PingKind.salawat, dhuhr.add(const Duration(minutes: 90)), 'الصلاة على النبي ﷺ', 'صلِّ على النبي، يصلِّ الله عليك بها عشرًا',
          big: '$salawatBig\n\n«من صلّى عليّ واحدةً صلّى الله عليه بها عشرًا»\nرواه مسلم', payload: 'salawat'));
    }
    if (isFriday(day) && s.fridayHour) {
      c.add(Ping(PingKind.fridayHour, maghrib.subtract(const Duration(minutes: 50)), 'آخر ساعة من الجمعة', 'ساعة يُرجى فيها الإجابة، ادعُ بما تحب',
          big: '«يوم الجمعة ثنتا عشرة ساعة… فالتمسوها آخر ساعة بعد العصر»\nرواه أبو داود والنسائي', payload: 'dua'));
    }
    if (s.wirdReminder && wird != null && wird.active && wird.leftToday > 0) {
      c.add(Ping(PingKind.wird, isha.add(const Duration(minutes: 25)), 'وِردك من الختمة', 'فاضل ${countAr(wird.leftToday, 'صفحة', 'صفحتين', 'صفحات')} النهارده',
          payload: 'khatma'));
    }

    // quiet hours: from quietFrom until this day's Fajr, and before Fajr itself
    final quietStart = DateTime(day.year, day.month, day.day).add(Duration(minutes: s.quietFrom));
    bool quiet(DateTime w) => w.isBefore(fajr) || !w.isBefore(quietStart);
    // keep away from the adhan itself
    final adhans = [fajr, dhuhr, asr, maghrib, isha];
    DateTime clear(DateTime w) {
      for (final a in adhans) {
        if (w.difference(a).inMinutes.abs() < 10) return a.add(const Duration(minutes: 10));
      }
      return w;
    }

    final kept = <Ping>[];
    c.sort((a, b) => a.kind.index.compareTo(b.kind.index));
    for (final p in c) {
      if (kept.length >= s.dailyCap) break;
      p.when = clear(p.when);
      // spread: move after any reminder already kept that is too close
      for (var tries = 0; tries < 4; tries++) {
        final clash = kept.where((k) => k.when.difference(p.when).abs() < gap).toList();
        if (clash.isEmpty) break;
        p.when = clear(clash.first.when.add(gap));
      }
      if (quiet(p.when) || !p.when.isAfter(now)) continue;
      kept.add(p);
    }
    kept.sort((a, b) => a.when.compareTo(b.when));
    return kept;
  }

  /// Hijri occasions, each with an authentic text and its source.
  static List<Ping> _occasions(DateTime day, Settings s, DateTime fajr, DateTime dhuhr, DateTime maghrib) {
    HijriCalendar h(DateTime d) => HijriCalendar.fromDate(d.add(Duration(days: s.hijriAdjust)));
    final today = h(day);
    final tomorrow = h(day.add(const Duration(days: 1)));
    final eve = maghrib.add(const Duration(minutes: 20));
    final morning = fajr.add(const Duration(minutes: 60));
    final out = <Ping>[];
    void add(DateTime w, String title, String body, String big, {PingKind k = PingKind.occasion}) =>
        out.add(Ping(k, w, title, body, big: big, payload: 'occasion'));

    final m = today.hMonth, d = today.hDay;
    if (m == 12 && d == 1) {
      add(morning, 'العشر من ذي الحجة', 'أحبّ أيام السنة للعمل الصالح بدأت',
          '«ما من أيامٍ العملُ الصالح فيهن أحبُّ إلى الله من هذه الأيام العشر»\nرواه أبو داود والترمذي، وأصله في صحيح البخاري');
    }
    if (tomorrow.hMonth == 12 && tomorrow.hDay == 9) {
      add(eve, 'بكرة يوم عرفة', 'صيامه يكفّر سنة فاتت وسنة جاية',
          '«صيام يوم عرفة أحتسب على الله أن يكفّر السنة التي قبله والسنة التي بعده»\nرواه مسلم');
    }
    if (m == 12 && d == 9) {
      add(dhuhr.add(const Duration(minutes: 60)), 'يوم عرفة', 'خير الدعاء دعاء يوم عرفة',
          '«خير الدعاء دعاء يوم عرفة، وخير ما قلتُ أنا والنبيون من قبلي: لا إله إلا الله وحده لا شريك له، له الملك وله الحمد، وهو على كل شيء قدير»\nرواه الترمذي وحسّنه الألباني');
    }
    if ((m == 12 && d == 10) || (m == 10 && d == 1)) {
      add(fajr.add(const Duration(minutes: 20)), m == 12 ? 'عيد الأضحى مبارك' : 'عيد الفطر مبارك', 'تقبّل الله منا ومنكم',
          'اللهُ أكبرُ، اللهُ أكبرُ، لا إلهَ إلا الله، واللهُ أكبرُ، اللهُ أكبرُ، ولله الحمد\nثابت عن ابن مسعود رضي الله عنه (مصنف ابن أبي شيبة)');
    }
    if (tomorrow.hMonth == 1 && tomorrow.hDay == 9) {
      add(eve, 'بكرة تاسوعاء', 'صيام التاسع مع عاشوراء سُنّة',
          '«لئن بقيتُ إلى قابلٍ لأصومنّ التاسع»\nرواه مسلم');
    }
    if (tomorrow.hMonth == 1 && tomorrow.hDay == 10) {
      add(eve, 'بكرة عاشوراء', 'صيامه يكفّر السنة اللي فاتت',
          '«صيام يوم عاشوراء أحتسب على الله أن يكفّر السنة التي قبله»\nرواه مسلم');
    }
    if (m == 9 && d == 1) {
      add(morning, 'رمضان كريم', 'أول يوم في رمضان، تقبّل الله صيامك',
          '«من صام رمضان إيمانًا واحتسابًا غُفر له ما تقدّم من ذنبه»\nمتفق عليه');
    }
    if (m == 9 && d == 20) {
      add(eve, 'العشر الأواخر', 'الليلة تبدأ العشر الأواخر، التمسوا ليلة القدر',
          'اللَّهُمَّ إِنَّكَ عَفُوٌّ تُحِبُّ الْعَفْوَ فَاعْفُ عَنِّي\nرواه ابن ماجه (3850)، والترمذي (3513) بزيادة «كريم»، وعلّمه النبي ﷺ لعائشة رضي الله عنها لليلة القدر');
    }
    // the white days (13, 14, 15), except Ramadan and Dhul-Hijjah (13 is a day of tashriq)
    if (tomorrow.hDay == 13 && tomorrow.hMonth != 9 && tomorrow.hMonth != 12) {
      add(eve, 'بكرة أول الأيام البيض', 'صيام 13 و14 و15 من الشهر',
          '«صيام ثلاثة أيام من كل شهر صيام الدهر، وأيام البيض صبيحة ثلاث عشرة وأربع عشرة وخمس عشرة»\nرواه النسائي (2420)',
          k: PingKind.whiteDays);
    }
    return out;
  }
}

/// As many whole adhkar of a chapter as fit in a notification (never cut mid-dhikr).
String adhkarDigest(Chapter c, {int limit = 3600}) {
  final b = StringBuffer();
  for (final d in c.items) {
    final line = '${d.text}${d.count > 1 ? ' (${countAr(d.count, 'مرة', 'مرتين', 'مرات')})' : ''}\n— ${d.source}\n\n';
    if (b.length + line.length > limit) break;
    b.write(line);
  }
  return b.toString().trim();
}

String arabicNum(int n) => n.toString(); // interface numbers are 0–9
