import 'dart:async';

import 'package:flutter/services.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart' show openAppSettings;
import 'package:share_plus/share_plus.dart';

import '../data/adhkar.dart';
import '../data/prayer.dart';
import '../data/prayer_reflections.dart';
import '../data/quran.dart' show arabicDigits, Quran, Surah, ayahPicks, ayahPickOf;
import '../widgets/quran_text.dart';
import '../data/settings.dart';
import '../services/notify.dart';
import 'tour.dart' show TourScreen;
import '../services/wear.dart';
import '../widgets/sky_scenes.dart';
import '../widgets/live_sky.dart';
import '../theme.dart';
import '../widgets/ico.dart';
import 'features.dart';
import 'hisn.dart';
import 'home.dart';
import 'more.dart' show MonthlyScreen;
import 'profile.dart';
import 'quran_screens.dart';
import 'settings_screen.dart';

class TodayTab extends StatefulWidget {
  const TodayTab({super.key, required this.onGo});

  /// The clock Today reads (previews set it to show a given moment).
  static DateTime Function() clock = DateTime.now;
  final void Function(int tab) onGo;
  @override
  State<TodayTab> createState() => _TodayTabState();
}

class _TodayTabState extends State<TodayTab> with TabRevisit {
  @override
  void onRevisit() {
    setState(() => now = TodayTab.clock());
    _checkReminders();
  }

  Timer? timer;
  DateTime now = TodayTab.clock();
  int dayOffset = 0; // browse other days with the arrows
  bool remindersOk = true;
  bool notesOff = false; // the phone blocks Sakina's notifications (new installs on Android 13+)
  static bool _asked = false; // asked once per launch, by itself
  late final _life = AppLifecycleListener(onResume: _checkReminders); // back from the phone's settings

  @override
  void initState() {
    super.initState();
    _checkReminders();
    _life;
    // the page itself only rebuilds once a minute; the seconds tick inside [_Countdown]
    timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!Sky.foreground.value) return; // away: nothing to redraw
      final n = TodayTab.clock();
      if (n.minute != now.minute) setState(() => now = n);
    });
  }

  @override
  void dispose() {
    _life.dispose();
    timer?.cancel();
    super.dispose();
  }

  /// Like WeMuslim's "fix problems for prayer reminder": warn when Android may delay the adhan.
  Future<void> _checkReminders() async {
    try {
      var notes = await Notify.notificationsOk();
      // a fresh install starts with notifications blocked: ask by itself (once), no hunting in settings
      if (!notes && !_asked && Settings.I.tourSeen && !TourScreen.open) {
        _asked = true;
        await Future.delayed(const Duration(milliseconds: 1200));
        notes = await Notify.requestNotifications();
      }
      final ok = notes && await Notify.batteryOk() && await Notify.exactOk();
      if (mounted) {
        setState(() {
          notesOff = !notes;
          remindersOk = ok;
        });
      }
    } catch (_) {}
  }

  /// One tap fixes what it can, in order: notifications, exact time, battery.
  Future<void> _fixReminders() async {
    if (!await Notify.notificationsOk() && !await Notify.requestNotifications()) {
      await openAppSettings(); // refused before: Android only lets the switch be flipped there
      await _checkReminders();
      return;
    }
    if (!await Notify.exactOk()) await Notify.requestExactAlarms();
    if (!await Notify.batteryOk()) await Notify.requestBattery();
    await _checkReminders();
    if (!remindersOk && mounted) _push(const AlertsSettings(section: AdhanSection.diagnosis));
  }

  void _share(DayTimes day) {
    final s = Settings.I;
    final lines = [for (final p in Prayer.values) '${prayerLabel(p, day.date)}: ${fmtTime(day.times[p]!)}'];
    SharePlus.instance.share(ShareParams(text: 'مواقيت الصلاة · ${s.city}\n${weekday(day.date)} ${gregorianFull(day.date)} · ${hijriLabel(day.date, adjust: s.hijriAdjust)}\n\n${lines.join('\n')}\n\nمن تطبيق سكينة'));
  }

  void _push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    final viewDay = DateTime(now.year, now.month, now.day).add(Duration(days: dayOffset));
    final day = PrayerEngine.forDate(viewDay);
    final (next, at) = PrayerEngine.next(now);
    final left = at.difference(now);
    final nearness = 1 - (left.inSeconds.clamp(0, 3600) / 3600);
    final (mid, lastThird) = PrayerEngine.night(viewDay);
    final recent = PrayerEngine.current(now);
    final currentTimes = dayOffset == 0 ? day.times : null;
    final recentAt = recent == null ? null : currentTimes?[recent];
    final reflection = dayOffset != 0 ? null
        : recent != null && recentAt != null && now.difference(recentAt) < const Duration(minutes: 15)
            ? prayerReflectionFor(recent, recentAt)
            : prayerReflectionFor(next, at);

    return TabPage(
      image: 'assets/bg/${next.name}.jpg',
      nearness: nearness,
      header: Row(children: [
        IconButton(
          tooltip: 'الإعدادات',
          onPressed: () => _push(const SettingsHome()),
          icon: Ico('gear', size: 20, color: SK.lilacSoft),
        ),
        GestureDetector(
          onTap: () => _push(const ProfileScreen()),
          child: Glass(radius: 999, tint: const Color(0x5C120A1C), border: const Color(0x29FFFFFF), padding: const EdgeInsets.all(8), child: Ico('user', size: 18, color: SK.lilacSoft)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: HeaderChip(
              onTap: () => _push(const LocationSettings()),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Ico('pin', size: 15, color: SK.lilac), const SizedBox(width: 6), Flexible(child: Text(s.city, overflow: TextOverflow.ellipsis, style: SK.t(13, w: FontWeight.w500)))]),
            ),
          ),
        ),
        // «السما»: tap for the next scene, hold to choose from all of them
        GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            Sky.next();
            Wear.sync();
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              duration: const Duration(seconds: 3),
              persist: false, // it has an action, which would otherwise keep it up until tapped
              backgroundColor: SK.plum,
              content: Text('السما: ${SkyScene.choiceName()}', style: SK.t(13)),
              action: SnackBarAction(label: 'كل الأشكال', textColor: SK.candle, onPressed: () => _push(const CustomizeSettings())),
            ));
          },
          onLongPress: () => _push(const CustomizeSettings()),
          child: Glass(
            radius: 999,
            tint: const Color(0x5C120A1C),
            border: const Color(0x29FFFFFF),
            padding: const EdgeInsets.all(8),
            child: Ico('wand', size: 18, color: SK.lilacSoft),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => showMuteSheet(context).then((_) => setState(() {})),
          child: Glass(
            radius: 999,
            tint: s.muted ? SK.lilac.withValues(alpha: 0.25) : const Color(0x5C120A1C),
            border: const Color(0x29FFFFFF),
            padding: const EdgeInsets.all(8),
            child: Ico(s.muted ? 'bellOff' : 'bell', size: 18, color: s.muted ? SK.candle : SK.lilacSoft),
          ),
        ),
      ]),
      sheet: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(next == Prayer.dhuhr && isFriday(at) ? 'صلاة الجمعة بعد' : 'الصلاة القادمة', style: SK.t(12.5, c: SK.text3)),
              Text(prayerLabel(next, at), style: SK.t(26, w: FontWeight.w300, h: 1.3)),
            ]),
          ),
          Semantics(
            button: true,
            label: 'حالة الأذان القادم',
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _push(const AlertsSettings(section: AdhanSection.diagnosis)),
              child: LilacGlass(radius: 999, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text('الأذان ${fmtTime(at)}', style: SK.t(12.5, c: SK.lilacSoft))),
            ),
          ),
        ]),
        _Countdown(at: at),
        _Since(now: now),
        if (reflection != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text.rich(
              TextSpan(text: reflection.text, children: [
                if (reflection.source case final source?) TextSpan(text: ' · $source', style: SK.t(11, c: SK.text3)),
              ]),
              style: SK.t(12.5, c: SK.text2, h: 1.5),
            ),
          ),
        if (s.muted)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('الأذان صامت لحد ${gregorianLabel(s.muteUntilTime!)} ${fmtTime(s.muteUntilTime!)}', style: SK.t(12, c: SK.candle)),
          ),
        if (!remindersOk) ...[
          const SizedBox(height: 10),
          GestureDetector(
            onTap: _fixReminders,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: SK.candle.withValues(alpha: 0.10),
                border: Border.all(color: SK.candle.withValues(alpha: 0.4)),
              ),
              child: Row(children: [
                const Ico('alarm', size: 18, color: SK.candle),
                const SizedBox(width: 10),
                Expanded(child: Text(notesOff ? 'الإشعارات مقفولة، فالأذان مش هيوصلك' : 'الأذان ممكن يتأخر على موبايلك', style: SK.t(13.5, c: SK.pearl))),
                Text(notesOff ? 'شغّلها' : 'ظبّطها', style: SK.t(13, w: FontWeight.w600, c: SK.candle)),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: GlassButton('كمّل قراءة', onTap: () => openMushaf(context))),
          const SizedBox(width: 8),
          Expanded(child: GlassButton('ورد الأذكار', onTap: () => openChapter(context, chapters[now.hour >= 15 || now.isBefore(day.times[Prayer.fajr]!) ? 1 : 0]))),
        ]),
        const SizedBox(height: 10),
        // date strip with day navigation (Gregorian + Hijri)
        Glass(
          radius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(children: [
            IconButton(onPressed: () => setState(() => dayOffset--), icon: const Ico('back', size: 16, color: SK.text2)),
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => dayOffset = 0),
                child: Column(children: [
                  Text('${weekday(viewDay)} · ${gregorianFull(viewDay)}', style: SK.t(13, w: FontWeight.w500)),
                  Text(hijriLabel(viewDay, adjust: s.hijriAdjust), style: SK.t(11.5, c: dayOffset == 0 ? SK.lilac : SK.candle)),
                ]),
              ),
            ),
            IconButton(onPressed: () => setState(() => dayOffset++), icon: const Ico('fwd', size: 16, color: SK.text2)),
          ]),
        ),
        const SizedBox(height: 10),
        Glass(
          radius: 26,
          padding: const EdgeInsets.all(6),
          child: Column(children: [for (final p in Prayer.values) _row(p, day, next, at)]),
        ),
        const SizedBox(height: 10),
        if (Duha.window(day.times) case (final start, final end)) ...[
          Glass(
            radius: 18,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              const Ico('sun', size: 18, color: SK.candle),
              const SizedBox(width: 8),
              Expanded(child: Text('وقت الضحى تقريبًا', style: SK.t(13))),
              Text('${fmtTime(start)} – ${fmtTime(end)}', style: SK.t(12, c: SK.text2)),
            ]),
          ),
          const SizedBox(height: 10),
        ],
        Row(children: [
          Expanded(child: _nightChip('منتصف الليل', mid)),
          const SizedBox(width: 8),
          Expanded(child: _nightChip('الثلث الأخير', lastThird)),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _share(day),
            child: Glass(radius: 999, padding: const EdgeInsets.all(10), child: Ico('share', size: 16, color: SK.lilacSoft)),
          ),
        ]),
        if (nextOccasion(now, s.hijriAdjust) case final o?) ...[
          const SizedBox(height: 10),
          OccasionChip(o),
        ],
        const SizedBox(height: 14),
        _context(context, next),
        const SizedBox(height: 14),
        // AlMosaly-style feature grid, in Sakina's glass
        Glass(
          radius: 26,
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
          child: GridView.count(
            crossAxisCount: 4,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 0.86,
            children: [
              _feat('quran', 'المصحف', () => openMushaf(context)),
              _feat('shield', 'الأذكار', () => widget.onGo(2)),
              _feat('beads', 'السبحة', () => _push(const TasbihScreen())),
              _feat('qibla', 'القبلة', () => widget.onGo(3)),
              _feat('hands', 'الدعاء', () => _push(const DuaScreen())),
              _feat('book', 'الختمة', () => _push(const KhatmaScreen())),
              _feat('check', 'طاعاتك', () => _push(const DeedsScreen())),
              _feat('cal', 'مواقيت الشهر', () => _push(const MonthlyScreen())),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const _AyahOfDay(),
      ]),
    );
  }

  Widget _nightChip(String label, DateTime t) => Glass(
        radius: 999,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(label, style: SK.t(12, c: SK.text2)),
          const SizedBox(width: 6),
          Text(fmtTime(t), style: SK.t(12.5, w: FontWeight.w500, c: SK.lilacSoft)),
        ]),
      );

  Widget _feat(String icon, String label, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          LilacGlass(radius: 16, padding: const EdgeInsets.all(12), child: Ico(icon, size: 22, color: SK.lilacSoft)),
          const SizedBox(height: 6),
          Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: SK.t(11.5)),
        ]),
      );

  Widget _row(Prayer p, DayTimes day, Prayer next, DateTime nextAt) {
    final s = Settings.I;
    final t = day.times[p]!;
    final isNext = p == next && t == nextAt;
    final passed = t.isBefore(now) && !isNext;
    final isSunrise = p == Prayer.sunrise;
    final today = dayOffset == 0;
    final prayed = s.prayedOn(p.name, day.date);
    final alert = s.alerts[p.name];

    final mode = alert?.mode ?? 3;
    // Sound mode beside the name (tap cycles: full adhan → short → beep → silent), as in WeMuslim.
    Widget? sound;
    // the sunrise alert, one tap away on its own row (people didn't find it in settings)
    if (isSunrise) {
      sound = GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          s.sunriseAlert = !s.sunriseAlert;
          s.save();
          Notify.rescheduleAll();
          setState(() {});
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            duration: const Duration(seconds: 3),
            persist: false,
            backgroundColor: SK.plum,
            content: Text(
              !s.sunriseAlert ? 'تنبيه الشروق اتقفل' : 'تنبيه الشروق على ${s.sunriseOnWatch ? 'الساعة' : 'الموبايل'}',
              style: SK.t(13),
            ),
          ));
        },
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 8, end: 4),
          child: Ico(s.sunriseAlert ? 'bell' : 'bellOff', size: 15, color: s.sunriseAlert ? SK.lilac : SK.text3),
        ),
      );
    }
    if (!isSunrise && alert != null) {
      const icons = ['bellOff', 'bell', 'sound', 'sound'];
      const tips = ['صامت', 'تنبيه بس', 'أذان قصير', 'أذان كامل'];
      sound = GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          alert.mode = (mode + 3) % 4; // 3 → 2 → 1 → 0 → 3
          s.save();
          Notify.rescheduleAll();
          setState(() {});
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            duration: const Duration(seconds: 3),
            persist: false,
            backgroundColor: SK.plum,
            content: Text('${prayerLabel(p, day.date)}: ${tips[alert.mode]}', style: SK.t(13)),
            // the «remind me before the adhan» setting people kept asking for, one tap away
            action: SnackBarAction(label: 'إعدادات الصلاة', textColor: SK.candle, onPressed: () => _push(AlertsSettings(section: AdhanSection.prayers, initialPrayer: p))),
          ));
        },
        onLongPress: () => _push(AlertsSettings(section: AdhanSection.prayers, initialPrayer: p)),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 8, end: 4),
          child: Opacity(opacity: mode == 2 ? 0.6 : 1, child: Ico(icons[mode], size: 16, color: mode == 0 ? SK.text3 : (isNext ? SK.candle : SK.lilac))),
        ),
      );
    }

    // "I prayed" check, always visible like WeMuslim; enabled once the time has come.
    Widget? action;
    if (!isSunrise) {
      final can = !t.isAfter(now);
      action = IconButton(
        tooltip: !can ? 'لسه وقتها مجاش' : (prayed ? 'إلغاء: صلّيت' : 'سجّل إنك صلّيت'),
        onPressed: can
            ? () {
                HapticFeedback.lightImpact();
                s.markPrayed(p.name, !prayed, date: day.date);
                setState(() {});
              }
            : null,
        icon: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: prayed ? SK.lilac : Colors.transparent,
            border: Border.all(color: prayed ? SK.lilac : (can ? SK.text2 : SK.text3.withValues(alpha: 0.35)), width: 1.6),
          ),
          child: prayed ? const Center(child: Ico('check', size: 13, color: SK.ink)) : null,
        ),
      );
    }

    final content = SizedBox(
      height: isSunrise ? 38 : 46,
      child: Row(children: [
        const SizedBox(width: 10),
        SizedBox(width: 26, child: Ico(_icon(p), size: 18, color: isNext ? SK.candle : SK.text3)),
        const SizedBox(width: 6),
        Text(prayerLabel(p, day.date), style: SK.t(isSunrise ? 13.5 : 15, w: isNext ? FontWeight.w500 : FontWeight.w400, c: isSunrise ? SK.text3 : (passed ? SK.text2 : SK.pearl))),
        ?sound,
        const Spacer(),
        Text(fmtTime(t), style: SK.t(isSunrise ? 13.5 : 15, w: isNext ? FontWeight.w500 : FontWeight.w400, c: isNext ? SK.candle : (isSunrise ? SK.text3 : (passed ? SK.text2 : SK.pearl)))),
        SizedBox(width: 44, child: action),
      ]),
    );
    return isNext && today ? LilacGlass(radius: 20, child: content) : content;
  }

  String _icon(Prayer p) => switch (p) {
        Prayer.fajr => 'dawn',
        Prayer.sunrise => 'sunrise',
        Prayer.dhuhr => 'sun',
        Prayer.asr => 'cloudSun',
        Prayer.maghrib => 'sunset',
        Prayer.isha => 'moon',
      };

  Widget _context(BuildContext context, Prayer next) {
    final friday = isFriday(now);
    final (String icon, String title, String sub, VoidCallback go) = switch (next) {
      Prayer.fajr => ('moon', 'أذكار المساء', 'قبل ما تنام', () => openChapter(context, chapters[1])),
      Prayer.dhuhr || Prayer.asr when friday => ('quran', 'سورة الكهف', 'الجمعة · 110 آيات', () => openSurah(context, 18)),
      Prayer.dhuhr || Prayer.asr => ('sun', 'أذكار الصباح', 'لو لسه ما قريتهاش', () => openChapter(context, chapters[0])),
      _ => ('moon', 'أذكار المساء', 'وقتها دلوقتي', () => openChapter(context, chapters[1])),
    };
    return GestureDetector(
      onTap: go,
      child: Glass(
        radius: 24,
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          LilacGlass(radius: 14, padding: const EdgeInsets.all(11), child: Ico(icon, size: 20, color: SK.lilacSoft)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('عمل اليوم والليلة · $title', style: SK.t(15, w: FontWeight.w500)), Text(sub, style: SK.t(12.5, c: SK.text3))])),
          const Ico('fwd', size: 18, color: SK.text3),
        ]),
      ),
    );
  }
}

/// The ticking countdown, isolated so only these digits rebuild every second.
class _Countdown extends StatefulWidget {
  const _Countdown({required this.at});
  final DateTime at;
  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  late Timer t;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (Sky.foreground.value) setState(() {}); // the seconds tick only while the app is in front
    });
  }

  @override
  void dispose() {
    t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var left = widget.at.difference(TodayTab.clock());
    if (left.isNegative) left = Duration.zero;
    final hm = '${two(left.inHours)}:${two(left.inMinutes % 60)}';
    final ss = two(left.inSeconds % 60);
    const tab = [FontFeature.tabularFigures()];
    return RepaintBoundary(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(hm, style: SK.t(56, w: FontWeight.w200, h: 1.05, ls: -1.5).copyWith(fontFeatures: tab)),
          Text(':', style: SK.t(56, w: FontWeight.w200, c: SK.text3, h: 1.05)),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, -0.15), end: Offset.zero).animate(a), child: c)),
            child: Text(ss, key: ValueKey(ss), style: SK.t(56, w: FontWeight.w200, c: SK.candle.withValues(alpha: 0.85), h: 1.05).copyWith(fontFeatures: tab)),
          ),
        ]),
      ),
    );
  }
}

/// AlMosaly's "سكون": silence the adhan for a while, the way you choose.
Future<void> showMuteSheet(BuildContext context) {
  final s = Settings.I;
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      Future<void> pick(DateTime? until) async {
        HapticFeedback.mediumImpact();
        await Notify.muteUntil(until);
        if (ctx.mounted) Navigator.pop(ctx);
      }

      final now = DateTime.now();
      final (_, nextAt) = PrayerEngine.next(now);
      final endOfDay = DateTime(now.year, now.month, now.day, 23, 59);
      Widget opt(String label, DateTime? until) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GlassButton(label, onTap: () => pick(until)),
          );
      return Sheet(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Ico('bellOff', size: 30, color: SK.lilac)),
          const SizedBox(height: 8),
          Text('سكون', textAlign: TextAlign.center, style: SK.t(24, w: FontWeight.w300)),
          Text('اكتم صوت الأذان للمدة اللي تختارها. هيوصلك تنبيه هادي بدل الأذان.', textAlign: TextAlign.center, style: SK.t(13, c: SK.text2, h: 1.6)),
          const SizedBox(height: 16),
          opt('الصلاة القادمة فقط', nextAt.add(const Duration(minutes: 1))),
          opt('كل التنبيهات لنهاية اليوم', endOfDay),
          opt('كل التنبيهات لثلاثة أيام', now.add(const Duration(days: 3))),
          opt('كل التنبيهات لخمسة أيام', now.add(const Duration(days: 5))),
          if (s.muted) ...[const SizedBox(height: 4), PearlButton('رجّع الأذان دلوقتي', onTap: () => pick(null))],
        ]),
      );
    },
  );
}


/// The next occasion worth counting down to (Ramadan, Eid, Arafah, Ashura), within 120 days.
(String, int)? nextOccasion(DateTime now, int adjust) {
  final today = DateTime(now.year, now.month, now.day);
  for (var d = 0; d <= 120; d++) {
    final h = HijriCalendar.fromDate(today.add(Duration(days: d + adjust)));
    final name = switch ((h.hMonth, h.hDay)) {
      (9, 1) => 'رمضان',
      (10, 1) => 'عيد الفطر',
      (12, 9) => 'يوم عرفة',
      (12, 10) => 'عيد الأضحى',
      (1, 10) => 'عاشوراء',
      _ => null,
    };
    if (name != null) return (name, d);
  }
  return null;
}

class OccasionChip extends StatelessWidget {
  const OccasionChip(this.o, {super.key});
  final (String, int) o;
  @override
  Widget build(BuildContext context) {
    final (name, days) = o;
    final label = days == 0 ? 'النهارده $name' : (days == 1 ? 'بكره $name' : 'يوم على $name');
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(colors: [SK.candle.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0.03)]),
        border: Border.all(color: SK.candle.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        if (days > 1)
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: SK.candle),
            child: Text('$days', style: SK.t(15, w: FontWeight.w600, c: SK.ink)),
          )
        else
          Container(width: 40, height: 40, decoration: const BoxDecoration(shape: BoxShape.circle, color: SK.candle), child: const Center(child: Ico('moon', size: 18, color: SK.ink))),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: SK.t(14))),
        const Ico('moon', size: 16, color: SK.candle),
      ]),
    );
  }
}


/// Under the countdown: «أذّن العصر من 5 دقايق» for the first half hour after an adhan, and between
/// Fajr and sunrise how long is left before the sun rises (when Fajr's time ends).
class _Since extends StatelessWidget {
  const _Since({required this.now});
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final t = PrayerEngine.forDate(now).times;
    final cur = PrayerEngine.current(now);
    final chips = <String>[];
    if (cur != null) {
      final m = now.difference(t[cur]!).inMinutes;
      if (m >= 0 && m < 30) chips.add(m == 0 ? 'أذّن ${prayerLabel(cur, now)} دلوقتي' : 'أذّن ${prayerLabel(cur, now)} من ${arabicDigits(m)} ${m <= 10 ? 'دقايق' : 'دقيقة'}');
    }
    final sunrise = t[Prayer.sunrise]!;
    if (now.isAfter(t[Prayer.fajr]!) && now.isBefore(sunrise)) {
      final l = sunrise.difference(now);
      chips.add('الشروق ${fmtTime(sunrise)} · باقي ${l.inHours > 0 ? '${arabicDigits(l.inHours)} س و' : ''}${arabicDigits(l.inMinutes % 60)} د على خروج وقت الفجر');
    }
    final nahy = Settings.I.nahyChip ? Nahy.at(now) : null;
    if (chips.isEmpty && nahy == null) return const SizedBox.shrink();
    Widget chip(String c) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: SK.candle.withValues(alpha: 0.10), border: Border.all(color: SK.candle.withValues(alpha: 0.35))),
          child: Text(c, style: SK.t(12, c: SK.candle)),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        if (nahy != null)
          GestureDetector(
            onTap: () => showNahySheet(context),
            child: chip('وقت نهي عن النافلة · يخلص بعد ${arabicDigits(nahy.$2.difference(now).inMinutes + 1)} د'),
          ),
        for (final c in chips) chip(c),
      ]),
    );
  }
}

/// «آية اليوم»: a short ayah for the day (the same all day); a tap brings another, a long press opens
/// it in the mushaf. Complete ayat only, chosen for calm and hope.
class _AyahOfDay extends StatefulWidget {
  const _AyahOfDay();
  @override
  State<_AyahOfDay> createState() => _AyahOfDayState();
}

class _AyahOfDayState extends State<_AyahOfDay> {
  static const picks = ayahPicks;
  late int i = ayahPickOf(DateTime.now());
  List<Surah>? all;

  @override
  void initState() {
    super.initState();
    Quran.load().then((v) => mounted ? setState(() => all = v) : null);
  }

  @override
  Widget build(BuildContext context) {
    final (s, a) = picks[i];
    final su = all?[s - 1];
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => i = (i + 1) % picks.length);
      },
      onLongPress: () => openSurah(context, s, ayah: a),
      child: Glass(
        radius: 24,
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('آية اليوم', style: SK.t(12, c: SK.lilac)),
            const Spacer(),
            Ico('loop', size: 14, color: SK.text3),
          ]),
          const SizedBox(height: 6),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            switchInCurve: Curves.easeOutCubic,
            transitionBuilder: (c, an) => FadeTransition(opacity: an, child: SlideTransition(position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(an), child: c)),
            child: su == null
                ? const SizedBox(height: 48)
                : SizedBox(
                    key: ValueKey(i),
                    width: double.infinity,
                    child: QuranAyah(s, a, fallback: su.ayat[a - 1], size: 23, height: 2, align: TextAlign.center, end: false),
                  ),
          ),
          Text(su == null ? '' : 'سورة ${su.name} · $a', style: SK.t(12, c: SK.text3)),
        ]),
      ),
    );
  }
}


/// What «وقت نهي» means, with its hadith and source, and what's commonly excepted (neutrally).
void showNahySheet(BuildContext context) {
  HapticFeedback.selectionClick();
  final t = PrayerEngine.forDate(DateTime.now()).times;
  String at(DateTime d) => fmtTime(d);
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => Sheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('أوقات النهي', style: SK.t(22, w: FontWeight.w300)),
          const SizedBox(height: 8),
          Text(
            '«ثلاث ساعات كان رسول الله ﷺ ينهانا أن نصلي فيهن، أو أن نقبر فيهن موتانا: حين تطلع الشمس بازغة حتى ترتفع، وحين يقوم قائم الظهيرة حتى تميل الشمس، وحين تضيّف الشمس للغروب حتى تغرب»',
            style: TextStyle(fontFamily: SK.dhikr, fontSize: 17, height: 1.8, color: SK.pearl),
          ),
          Text('عن عقبة بن عامر · صحيح مسلم', style: SK.t(12, c: SK.candle)),
          const SizedBox(height: 14),
          for (final (n, from, to) in [
            ('بعد الشروق', t[Prayer.sunrise]!, t[Prayer.sunrise]!.add(const Duration(minutes: Nahy.afterSunrise))),
            ('قبل الظهر', t[Prayer.dhuhr]!.subtract(const Duration(minutes: Nahy.beforeDhuhr)), t[Prayer.dhuhr]!),
            ('قبل المغرب', t[Prayer.maghrib]!.subtract(const Duration(minutes: Nahy.beforeMaghrib)), t[Prayer.maghrib]!),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [Text(n, style: SK.t(15)), const Spacer(), Text('${at(from)} ← ${at(to)}', style: SK.t(14, c: SK.text2))]),
            ),
          const SizedBox(height: 10),
          Text(
            'وكمان بعد صلاة الفجر لحد الشروق، وبعد صلاة العصر لحد المغرب (متفق عليه). المدد دي تقريبية. والنهي عن النافلة المطلقة؛ وقضاء الفريضة الفائتة جائز فيها عند جمهور العلماء، وفي ذوات الأسباب (زي تحية المسجد) خلاف بينهم.',
            style: SK.t(13, c: SK.text2, h: 1.6),
          ),
        ],
      ),
    ),
  );
}
