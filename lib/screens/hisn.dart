import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/adhkar.dart';
import '../data/settings.dart';
import '../data/supplication_audio.dart';
import '../services/float.dart';
import '../services/audio.dart';
import '../services/notify.dart';
import '../services/wear.dart';
import '../theme.dart';
import '../widgets/backdrop.dart';
import '../widgets/ico.dart';
import '../widgets/living_bg.dart';
import 'home.dart';
import 'local_voice_list.dart';
import 'features.dart' show DuaScreen;
import 'settings_screen.dart';

/// The owner's own adhkar («أذكاري»), as Dhikr items. They carry no hadith source: they're personal.
List<Dhikr> myAdhkar() => [for (final m in Settings.I.myAdhkar) Dhikr(m['t'] as String, (m['n'] as int?) ?? 1, 'من أذكاري')];

// Chapters keep their bookmarks; searches and favourites open the selected supplication.
String _duaKey(Chapter chapter, int index) {
  final dua = chapter.items[index];
  return '${dua.source}\n${dua.text}';
}

String _searchText(String text) => text
    .replaceAll(RegExp(r'[ـً-ٰٟۖ-ۭ]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .trim();

const _situations = {
  'الهم والحزن': 'قلق خوف دين قضاء الدين ضيق',
  'للمريض': 'مرض عياده شفاء الم',
  'المصيبة والعزاء': 'وفاه فقد تعزيه',
  'الرجوع من السفر': 'عوده رجوع سفر',
  'زيارة المقابر': 'مقابر قبر دفن',
};

Future<void> openChapter(BuildContext context, Chapter c, {int start = 0, bool resume = true}) async {
  // «أذكاري» can follow the morning and evening adhkar
  final daily = c.title == 'أذكار الصباح' || c.title == 'أذكار المساء';
  final mine = myAdhkar();
  final chapter = daily && Settings.I.myAdhkarInDaily && mine.isNotEmpty ? Chapter(c.title, c.icon, c.group, [...c.items, ...mine], audio: c.audio) : c;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => AdhkarReader(chapter: chapter, start: start, resume: resume)));
}

class HisnTab extends StatefulWidget {
  const HisnTab({super.key});
  @override
  State<HisnTab> createState() => _HisnTabState();
}

class _HisnTabState extends State<HisnTab> {
  int cat = 0;
  String q = '';
  static const cats = ['يومي', 'الصلاة', 'أحوال', 'أدعية', 'القرآن', 'المفضلة'];

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    final searching = q.isNotEmpty;
    final favorites = cats[cat] == 'المفضلة';
    final terms = _searchText(q).split(RegExp(r'\s+')).where((term) => term.isNotEmpty).toList();
    final results = [
      if (searching || favorites)
        for (final chapter in chapters)
          for (var i = 0; i < chapter.items.length; i++)
            if (searching
                ? terms.isNotEmpty && terms.every((term) => _searchText('${chapter.title} ${_situations[chapter.title] ?? ''} ${chapter.items[i].text}').contains(term))
                : s.favouriteDuas.contains(_duaKey(chapter, i)))
              (chapter, i),
    ];
    final list = searching ? <Chapter>[] : chapters.where((c) => favorites ? s.favourites.contains(c.title) : c.group == cats[cat]).toList();
    return TabPage(
      image: 'assets/bg/adhkar.jpg',
      sheet: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('الأذكار', style: SK.t(26, w: FontWeight.w300))),
          IconButton(tooltip: 'إعدادات الأذكار', icon: const Ico('gear'), onPressed: () => openSettingsPage(context, const CustomizeSettings(section: CustomizeSection.adhkar))),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _daily(chapters[0])),
          const SizedBox(width: 10),
          Expanded(child: _daily(chapters[1])),
        ]),
        const SizedBox(height: 12),
        Glass(
          radius: 14,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            const Ico('search', size: 18, color: SK.text3),
            const SizedBox(width: 8),
            Expanded(child: TextField(onChanged: (v) => setState(() => q = v.trim()), style: SK.t(15), decoration: InputDecoration(border: InputBorder.none, hintText: 'دوّر: نوم، سفر، كرب…', hintStyle: SK.t(15, c: SK.text3)))),
          ]),
        ),
        if (!searching) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: GlassButton('المفضّلة', onTap: () => setState(() => cat = cats.length - 1))),
            const SizedBox(width: 6),
            Expanded(child: GlassButton('الدعاء', onTap: () => openSettingsPage(context, const DuaScreen()))),
            const SizedBox(width: 6),
            Expanded(child: GlassButton('التسبيح', onTap: () => openSettingsPage(context, const TasbihScreen()))),
          ]),
        ],
        if (cat == 0 && q.isEmpty) ...[
          const SizedBox(height: 12),
          _daily(ruqyahChapter),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 10),
        SizedBox(
          height: 38,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (var i = 0; i < cats.length; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  label: Text(cats[i], style: SK.t(13.5, w: cat == i ? FontWeight.w600 : FontWeight.w400)),
                  selected: cat == i,
                  showCheckmark: false,
                  selectedColor: kGlassOn,
                  backgroundColor: Colors.white.withValues(alpha: 0.06),
                  color: WidgetStateProperty.resolveWith((states) =>
                      Colors.white.withValues(alpha: states.contains(WidgetState.selected) ? 0.17 : 0.06)),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
                  shape: const StadiumBorder(),
                  onSelected: (_) => setState(() => cat = i),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        for (final (chapter, index) in results)
          ListTile(
            title: Text(chapter.items[index].text, maxLines: 2, overflow: TextOverflow.ellipsis, style: SK.t(14)),
            subtitle: Text('${chapter.title} · ${chapter.items[index].source}', style: SK.t(12, c: SK.text3)),
            onTap: () async {
              await openChapter(context, chapter, start: index, resume: false);
              if (mounted) setState(() {});
            },
          ),
        if (results.isEmpty || list.isNotEmpty)
        Glass(
          radius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: list.isEmpty
              ? Padding(padding: const EdgeInsets.all(20), child: Text(searching ? 'مفيش نتيجة بالكلمات دي' : 'اضغط النجمة جنب الدعاء أو الباب عشان يظهر هنا', style: SK.t(13, c: SK.text3), textAlign: TextAlign.center))
              : Column(children: [
                  for (var i = 0; i < list.length; i++)
                    Container(
                      decoration: BoxDecoration(border: i < list.length - 1 ? const Border(bottom: BorderSide(color: SK.sep)) : null),
                      child: Row(children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => openChapter(context, list[i]),
                            child: SizedBox(
                              height: 56,
                              child: Row(children: [
                                Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: SK.lilac.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(11)), child: Ico(list[i].icon, size: 17, color: SK.lilac)),
                                const SizedBox(width: 12),
                                Expanded(child: Text(list[i].title, style: SK.t(15))),
                                Text('${list[i].items.length}', style: SK.t(12, c: SK.text3)),
                              ]),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: s.favourites.contains(list[i].title) ? 'شيل من المفضلة' : 'ضيف للمفضلة',
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            s.favourites.contains(list[i].title) ? s.favourites.remove(list[i].title) : s.favourites.add(list[i].title);
                            s.save();
                            setState(() {});
                          },
                          icon: Ico('star', size: 18, color: s.favourites.contains(list[i].title) ? SK.candle : SK.text3, fill: s.favourites.contains(list[i].title) ? 'x' : 'none'),
                        ),
                      ]),
                    ),
                ]),
        ),
      ]),
    );
  }

  Widget _daily(Chapter c) => GestureDetector(
        onTap: () => openChapter(context, c),
        child: Glass(
          radius: 22,
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            LilacGlass(radius: 12, padding: const EdgeInsets.all(8), child: Ico(c.icon, size: 18, color: SK.lilacSoft)),
            const SizedBox(width: 10),
            Expanded(child: Text(c.title, style: SK.t(14.5, w: FontWeight.w500))),
          ]),
        ),
      );
}

/// One dhikr at a time with a tap counter; tapping anywhere on the card counts, and it moves on by itself.
class AdhkarReader extends StatefulWidget {
  const AdhkarReader({super.key, required this.chapter, this.start = 0, this.resume = true});
  final Chapter chapter;
  final bool resume;
  final int start; // the dhikr it opens on
  @override
  State<AdhkarReader> createState() => _AdhkarReaderState();
}

class _AdhkarReaderState extends State<AdhkarReader> {
  late int i = widget.start;
  late List<int> counts = List.filled(widget.chapter.items.length, 0);
  int taps = 0;
  int _target(int index) {
    final dhikr = widget.chapter.items[index];
    return identical(dhikr, salawatDhikr) && Settings.I.salawatTenTarget ? 10 : dhikr.count;
  }

  String get _progressKey => 'adhkar.progress.${widget.chapter.title}';
  String get _today => DateTime.now().toLocal().toIso8601String().substring(0, 10);

  @override
  void initState() {
    super.initState();
    if (widget.start != 0 || !widget.resume) return;
    SharedPreferences.getInstance().then((prefs) {
      final data = prefs.getStringList(_progressKey);
      if (!mounted || taps > 0 || data == null || data.length < 3 || data.first != _today) return;
      final index = int.tryParse(data[1]);
      if (index == null || index < 0 || index >= counts.length) return;
      setState(() {
        i = index;
        counts[i] = (int.tryParse(data[2]) ?? 0).clamp(0, (_target(i) - 1).clamp(0, 9999));
      });
    });
  }

  void _savePlace(int index, int count) {
    final day = _today;
    SharedPreferences.getInstance().then((prefs) => prefs.setStringList(_progressKey, [day, '$index', '$count']));
  }

  void tap() {
    final target = _target(i);
    if (counts[i] >= target) return;
    setState(() {
      counts[i]++;
      taps++;
    });
    if (counts[i] >= target) {
      _savePlace(i < widget.chapter.items.length - 1 ? i + 1 : 0, 0);
      HapticFeedback.mediumImpact();
      // finishing the morning / evening adhkar silences today's reminder for them
      if (i == widget.chapter.items.length - 1) {
        final w = widget.chapter.title == 'أذكار الصباح' ? 'morning' : widget.chapter.title == 'أذكار المساء' ? 'evening' : null;
        if (w != null && !Settings.I.adhkarRead(w)) {
          Settings.I.markAdhkar(w);
          Notify.rescheduleAll().catchError((_) {});
        }
      }
      if (i < widget.chapter.items.length - 1) {
        Future.delayed(const Duration(milliseconds: 700), () {
          if (mounted) setState(() => i++);
        });
      }
    } else {
      _savePlace(i, counts[i]);
      HapticFeedback.selectionClick();
    }
  }

  final _sc = ScrollController();
  /// The virtue is further down than the eye reaches: a small «فضله» key shows the way to it.
  final _virtueBelow = ValueNotifier(false);
  final _virtueKey = GlobalKey();

  void _checkBelow() {
    final d = widget.chapter.items[i];
    final ctx = _virtueKey.currentContext;
    if (d.virtue == null || !Settings.I.showVirtue || ctx == null || !_sc.hasClients) {
      _virtueBelow.value = false;
      return;
    }
    final box = ctx.findRenderObject() as RenderBox?;
    final view = _sc.position.context.notificationContext?.findRenderObject() as RenderBox?;
    if (box == null || view == null || !box.attached || !view.attached) return;
    final y = box.localToGlobal(Offset.zero, ancestor: view).dy;
    _virtueBelow.value = y > view.size.height - 40;
  }

  /// Swipe the text sideways to move on, like turning a page (right: the next one, as in the mushaf).
  void _swipe(DragEndDetails e) {
    final v = e.primaryVelocity ?? 0;
    final n = widget.chapter.items.length;
    if (v > 300 && i < n - 1) {
      HapticFeedback.selectionClick();
      setState(() => i++);
    } else if (v < -300 && i > 0) {
      HapticFeedback.selectionClick();
      setState(() => i--);
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final s = Settings.I;
    final d = widget.chapter.items[i];
    final target = _target(i);
    final done = counts[i] >= target;
    final allDone = i == widget.chapter.items.length - 1 && done;
    // «التخصيص»: the morning adhkar on paper, the evening ones on a deeper night (flat colours, no blur)
    final day = widget.chapter.title == 'أذكار الصباح' && s.adhkarDayLight;
    final night = widget.chapter.title == 'أذكار المساء' && s.adhkarNightDark;
    final ink = day ? _Day.ink : SK.pearl;
    final sub = day ? _Day.sub : SK.text3;
    final sub2 = day ? _Day.sub : SK.text2;
    final ring = day ? _Day.line : Colors.white12;
    final gold = day ? _Day.candle : SK.candle;
    Widget card({required Widget child}) => day
        ? Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(26), border: Border.all(color: _Day.line)), child: child)
        : Glass(radius: 26, padding: const EdgeInsets.all(18), tint: night ? const Color(0x0DFFFFFF) : const Color(0x11FFFFFF), child: child);
    Widget sheet({required Widget child}) => !(day || night)
        ? Sheet(padding: const EdgeInsets.fromLTRB(16, 10, 16, 20), child: child)
        : Container(
            decoration: BoxDecoration(
              color: day ? _Day.paper : const Color(0xFF0A0710),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
              border: Border(top: BorderSide(color: day ? _Day.line : Colors.white.withValues(alpha: 0.12))),
            ),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 36, height: 5, margin: const EdgeInsets.only(bottom: 14), decoration: BoxDecoration(color: day ? _Day.line : Colors.white24, borderRadius: BorderRadius.circular(3)))),
              child,
            ]),
          );
    Widget button(String label, VoidCallback? onTap, {bool primary = false}) => !day
        ? (primary ? PearlButton(label, onTap: onTap, height: 50) : GlassButton(label, onTap: onTap, height: 50))
        : SizedBox(
            height: 50,
            child: primary
                ? OutlinedButton(style: OutlinedButton.styleFrom(backgroundColor: _Day.ink.withValues(alpha: 0.08), foregroundColor: _Day.ink, side: const BorderSide(color: _Day.ink, width: 1.2), shape: const StadiumBorder(), textStyle: SK.t(16, w: FontWeight.w600)), onPressed: onTap, child: Text(label))
                : OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: _Day.ink, disabledForegroundColor: _Day.sub.withValues(alpha: 0.35), side: const BorderSide(color: _Day.line), shape: const StadiumBorder(), textStyle: SK.t(15)), onPressed: onTap, child: Text(label)),
          );
    // a round side key in the thumb zone, either side of the counter
    Widget side(Widget icon, String label, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: 64,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              day
                  ? Container(width: 48, height: 48, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.72), border: Border.all(color: _Day.line)), child: icon)
                  : Glass(radius: 999, child: SizedBox(width: 48, height: 48, child: Center(child: icon))),
              const SizedBox(height: 5),
              Text(label, style: SK.t(11, c: sub)),
            ]),
          ),
        );
    final virtue = s.showVirtue ? d.virtue : null;
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _checkBelow() : null);
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: LivingBackground(image: 'assets/bg/adhkar.jpg', pulse: taps, orbAt: top + 70)),
        Positioned.fill(
          // a short band of sky up top; the reading starts high so long adhkar aren't cut
          top: top + 120,
          child: sheet(
            child: Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Text(widget.chapter.title, style: SK.t(20, w: FontWeight.w300, c: ink)),
                  const Spacer(),
                  Text('${i + 1} / ${widget.chapter.items.length}', style: SK.t(12, c: sub)),
                ]),
                const SizedBox(height: 6),
                ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(value: (i + (done ? 1 : 0)) / widget.chapter.items.length, minHeight: 3, color: day ? SK.lilacDeep : SK.lilac, backgroundColor: ring)),
                const SizedBox(height: 12),
                // the reading: the whole area counts a tap, and a sideways swipe moves on
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: tap,
                    onHorizontalDragEnd: _swipe,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (_) {
                        _checkBelow();
                        return false;
                      },
                      child: Stack(children: [
                        Positioned.fill(
                          child: SingleChildScrollView(
                      key: ValueKey(i),
                      controller: _sc,
                      child: card(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(
                            d.text,
                            textAlign: TextAlign.center,
                            // Qur'an in the Uthmani script (the ruqyah) needs marks UthmanTN lacks, so it's set whole in Naskh rather than mixing two fonts
                            style: TextStyle(fontFamily: d.text.contains('\u0671') ? SK.naskh : SK.dhikr, fontFamilyFallback: const [SK.naskh], fontSize: s.dhikrSize * (d.text.length > 220 ? 0.92 : 1), fontWeight: s.dhikrBold ? FontWeight.w700 : FontWeight.w400, height: s.dhikrLine, color: ink),
                          ),
                          // its virtue: a block of its own in candle gold, so nobody misses it
                          if (virtue != null) ...[
                            const SizedBox(height: 16),
                            Container(
                              key: _virtueKey,
                              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                              decoration: BoxDecoration(
                                color: gold.withValues(alpha: day ? 0.08 : 0.07),
                                borderRadius: BorderRadius.circular(16),
                                border: BorderDirectional(start: BorderSide(color: gold.withValues(alpha: 0.7), width: 2.5)),
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('فضله', style: SK.t(12.5, w: FontWeight.w600, c: gold)),
                                const SizedBox(height: 4),
                                Text(virtue, style: SK.t(15.5, c: day ? _Day.ink : const Color(0xFFF1E2C8), h: 1.75)),
                              ]),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(children: [
                            Flexible(
                              child: day
                                  ? Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: SK.lilacDeep.withValues(alpha: 0.12)), child: Text(d.source, style: SK.t(11.5, c: SK.lilacDeep)))
                                  : LilacGlass(radius: 999, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), child: Text(d.source, style: SK.t(11.5, c: SK.lilacSoft))),
                            ),
                            const SizedBox(width: 8),
                            Text('× $target', style: SK.t(12, c: sub)),
                            const Spacer(),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'حفظ الدعاء في المفضلة',
                              onPressed: () {
                                final key = _duaKey(widget.chapter, i);
                                if (!s.favouriteDuas.remove(key)) s.favouriteDuas.add(key);
                                s.save();
                                setState(() {});
                              },
                              icon: Ico('star', size: 18, color: s.favouriteDuas.contains(_duaKey(widget.chapter, i)) ? SK.candle : sub2, fill: s.favouriteDuas.contains(_duaKey(widget.chapter, i)) ? 'x' : 'none'),
                            ),
                          ]),
                        ]),
                      ),
                          ),
                        ),
                        // «فضله ↓»: the virtue is below the fold
                        Positioned(
                          bottom: 10,
                          left: 0,
                          right: 0,
                          child: ValueListenableBuilder<bool>(
                            valueListenable: _virtueBelow,
                            builder: (_, below, _) => IgnorePointer(
                              ignoring: !below,
                              child: AnimatedOpacity(
                                opacity: below ? 1 : 0,
                                duration: const Duration(milliseconds: 220),
                                child: Center(
                                  child: GestureDetector(
                                    onTap: () {
                                      final c = _virtueKey.currentContext;
                                      if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic, alignment: 0.1);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(999),
                                        color: day ? _Day.paper : const Color(0xF0241830),
                                        border: Border.all(color: gold.withValues(alpha: 0.55)),
                                      ),
                                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                                        Text('فضله', style: SK.t(13, w: FontWeight.w600, c: gold)),
                                        const SizedBox(width: 6),
                                        RotatedBox(quarterTurns: 1, child: Ico('back', size: 13, color: gold)),
                                      ]),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(height: 16, child: Center(child: taps == 0 ? Text('المس أي مكان عشان تعدّ، واسحب يمين وشمال تنقل', style: SK.t(11.5, c: sub)) : null)),
                const SizedBox(height: 10),
                // the thumb zone: the counter and its two keys, all within reach of one hand
                Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  side(Text('Aa', style: SK.t(17, w: FontWeight.w600, c: ink)), 'الخط', () => _style(day: day)),
                  Expanded(
                    child: Center(
                      child: GestureDetector(
                        onTap: tap,
                        child: SizedBox(
                          width: 140,
                          height: 140,
                          child: Stack(alignment: Alignment.center, children: [
                            SizedBox(width: 140, height: 140, child: CircularProgressIndicator(value: counts[i] / target, strokeWidth: 5, color: gold, backgroundColor: ring, strokeCap: StrokeCap.round)),
                            day
                                ? Container(width: 127, height: 127, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.72), border: Border.all(color: _Day.line)))
                                : Glass(radius: 999, child: SizedBox(width: 127, height: 127)),
                            Column(mainAxisSize: MainAxisSize.min, children: [
                              TweenAnimationBuilder<double>(
                                key: ValueKey(taps),
                                tween: Tween(begin: 0.86, end: 1),
                                duration: const Duration(milliseconds: 320),
                                curve: Curves.easeOutBack,
                                builder: (_, v, c) => Transform.scale(scale: v, child: c),
                                child: Text('${counts[i]}', style: SK.t(46, w: FontWeight.w200, c: ink).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                              ),
                              Text(allDone ? 'تقبّل الله' : (done ? 'جاي اللي بعده' : 'من $target'), style: SK.t(12, c: allDone ? gold : sub)),
                            ]),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  side(Ico('share', size: 19, color: ink), 'مشاركة', () => SharePlus.instance.share(ShareParams(text: '${d.text}\n\n${d.virtue != null ? '${d.virtue}\n\n' : ''}${d.source}\n— من تطبيق سكينة'))),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: button('السابق', i > 0 ? () => setState(() => i--) : null)),
                  const SizedBox(width: 10),
                  Expanded(child: button('التالي', i < widget.chapter.items.length - 1 ? () => setState(() => i++) : () => Navigator.pop(context), primary: true)),
                ]),
              ]),
            ),
          ),
        ),
        Positioned(
          top: top + 10,
          left: 16,
          right: 16,
          child: Row(children: [
            HeaderChip(onTap: () => Navigator.pop(context), child: const Ico('back', size: 18)),
            const Spacer(),
            if (widget.chapter.title == ruqyahChapter.title)
              HeaderChip(
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => Sheet(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                    child: Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('مشغّل الرقية الشرعية', style: SK.t(19)),
                            const SizedBox(height: 8),
                            Text('اختار قارئ للاستماع عبر الإنترنت، أو شغّل تسجيل من جهازك.',
                              style: SK.t(13, c: SK.text2)),
                            LocalVoiceList(
                              voices: Settings.I.ruqyahVoices,
                              ready: ruqyahRecordings,
                              onChange: Settings.I.save,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                child: Text('مشغّل الرقية', style: SK.t(13)),
              ),
            if (widget.chapter.audio)
              ValueListenableBuilder<String?>(
                valueListenable: Listen.now,
                builder: (_, now, _) {
                  final on = now == 'hisn:${widget.chapter.title}';
                  return HeaderChip(
                    onTap: () async {
                      if (on) return Listen.stop();
                      final url = await HisnAudio.urlFor(widget.chapter.title);
                      if (url != null) {
                        Listen.toggle('hisn:${widget.chapter.title}', url);
                      } else if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('الصوت محتاج إنترنت', style: SK.t(13))));
                      }
                    },
                    child: Row(mainAxisSize: MainAxisSize.min, children: [Ico(on ? 'pause' : 'headphones', size: 17, color: SK.lilac), const SizedBox(width: 6), Text(on ? 'إيقاف' : 'استمع', style: SK.t(13))]),
                  );
                },
              ),
          ]),
        ),
      ]),
    );
  }

  /// «Aa»: the adhkar's size, weight and spacing, and the virtue on or off, seen live as you change them.
  Future<void> _style({required bool day}) => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black26,
        isScrollControlled: true,
        builder: (_) => DhikrStyleSheet(onChanged: () => setState(() {})),
      );

  @override
  void dispose() {
    _sc.dispose();
    _virtueBelow.dispose();
    if (Listen.now.value?.startsWith('hisn:') ?? false) Listen.stop();
    super.dispose();
  }
}

/// Free tasbih with presets and rounds of 33.
class TasbihScreen extends StatefulWidget {
  const TasbihScreen({super.key});
  @override
  State<TasbihScreen> createState() => _TasbihScreenState();
}

class _TasbihScreenState extends State<TasbihScreen> {
  Future<void> _float() async {
    final on = !Settings.I.floatOn;
    final asked = on && !await Float.canDraw();
    final shown = await Float.set(on);
    if (!mounted) return;
    setState(() {});
    if (asked || (on && !shown)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 5),
        backgroundColor: SK.plum,
        content: Text('فعّل «الظهور فوق التطبيقات» لسكينة، وارجع دوس تاني', style: SK.t(13)),
      ));
    } else if (shown) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 5),
        backgroundColor: SK.plum,
        content: Text('دوس على الدايرة تسبّح، ودوسة طويلة للذكر والهدف، واسحبها لتحت على ✕ تقفلها', style: SK.t(13)),
      ));
    }
  }

  static const fixed = ['سُبْحَانَ اللهِ', 'الْحَمْدُ لِلَّهِ', 'اللهُ أَكْبَرُ', 'لَا إِلَهَ إِلَّا اللهُ', 'أَسْتَغْفِرُ اللهَ', 'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ'];
  int p = 0, n = 0, target = 33;
  static const rounds = [33, 100, 1000];

  /// The six, then the phrases you wrote yourself («ذكر من عندك»).
  List<String> get presets => [...fixed, for (final m in Settings.I.tasbihMine) m['t'] as String];

  /// «ذكر من عندك»: write any dhikr, pick its round, and count it like the others (kept for next time).
  Future<void> _addMine() async {
    final text = TextEditingController();
    var round = 33;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Sheet(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('ذكر من عندك', style: SK.t(18, w: FontWeight.w300)),
              const SizedBox(height: 10),
              Glass(
                radius: 18,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: TextField(
                  controller: text,
                  autofocus: true,
                  maxLines: 3,
                  minLines: 1,
                  style: TextStyle(fontFamily: SK.dhikr, fontSize: 18, color: SK.pearl),
                  decoration: InputDecoration(border: InputBorder.none, hintText: 'مثلًا: سبحان الله وبحمده', hintStyle: SK.t(14, c: SK.text3)),
                ),
              ),
              const SizedBox(height: 12),
              Text('الدورة كام؟', style: SK.t(12, c: SK.text3)),
              const SizedBox(height: 6),
              Row(children: [
                for (final r in [33, 100, 1000])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: SizedBox(width: double.infinity, child: Text('$r', textAlign: TextAlign.center, style: SK.t(14, c: round == r ? SK.ink : SK.pearl))),
                        selected: round == r,
                        showCheckmark: false,
                        selectedColor: kGlassOn,
                        backgroundColor: Colors.white.withValues(alpha: 0.06),
                        shape: const StadiumBorder(),
                        onSelected: (_) => set(() => round = r),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 14),
              PearlButton('ابدأ العدّ', onTap: () => Navigator.pop(ctx, true)),
            ]),
          ),
        ),
      ),
    );
    final t = text.text.trim();
    if (ok != true || t.isEmpty || !mounted) return;
    Settings.I.tasbihMine.add({'t': t, 'n': round});
    Settings.I.save();
    Wear.sync(); // the watch's tasbih gets it too
    setState(() {
      p = presets.length - 1;
      n = 0;
      target = round;
    });
  }

  /// A long press on one of your own phrases takes it off the list.
  Future<void> _removeMine(int i) async {
    final mine = i - fixed.length;
    if (mine < 0) return;
    HapticFeedback.mediumImpact();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SK.plum,
        title: Text('تشيل الذكر ده؟', style: SK.t(17)),
        content: Text(presets[i], style: TextStyle(fontFamily: SK.dhikr, fontSize: 17, color: SK.pearl)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('لأ', style: SK.t(14, c: SK.text2))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('شيله', style: SK.t(14, c: SK.candle))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Settings.I.tasbihMine.removeAt(mine);
    Settings.I.save();
    Wear.sync();
    setState(() {
      if (p >= presets.length || p == i) p = 0;
      n = 0;
    });
  }

  void tap() {
    setState(() => n++);
    Settings.I.tasbihTotal++;
    if (n % target == 0) {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.selectionClick();
    }
    if (n % 10 == 0) Settings.I.save();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final inRound = n == 0 ? 0 : ((n - 1) % target) + 1;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: LivingBackground(image: 'assets/bg/adhkar.jpg', pulse: n, orbAt: top + 95)),
        Positioned.fill(
          top: math.max(top + 64, Backdrop.horizonY(MediaQuery.sizeOf(context))),
          child: Sheet(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            child: Expanded(
              child: Column(children: [
                Row(children: [Text('التسبيح', style: SK.t(22, w: FontWeight.w300)), const Spacer(), Text('النهارده ${Settings.I.tasbihTotal}', style: SK.t(12, c: SK.text3))]),
                const SizedBox(height: 10),
                SizedBox(
                  height: 40,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    // first, so it's seen without scrolling
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ActionChip(
                        avatar: const Ico('plus', size: 15, color: SK.candle),
                        label: Text('ذكر من عندك', style: SK.t(14, c: SK.candle)),
                        backgroundColor: Colors.white.withValues(alpha: 0.06),
                        side: BorderSide(color: SK.candle.withValues(alpha: 0.4)),
                        shape: const StadiumBorder(),
                        onPressed: _addMine,
                      ),
                    ),
                    for (var i = 0; i < presets.length; i++)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: GestureDetector(
                          onLongPress: i >= fixed.length ? () => _removeMine(i) : null,
                          child: ChoiceChip(
                          label: Text(presets[i], style: TextStyle(fontFamily: SK.dhikr, fontSize: 15, color: p == i ? SK.ink : SK.pearl)),
                          selected: p == i,
                          showCheckmark: false,
                          selectedColor: kGlassOn,
                          backgroundColor: Colors.white.withValues(alpha: 0.06),
                          shape: const StadiumBorder(),
                          onSelected: (_) => setState(() {
                            p = i;
                            n = 0;
                            if (i >= fixed.length) target = (Settings.I.tasbihMine[i - fixed.length]['n'] as int?) ?? 33;
                          }),
                        ),
                        ),
                      ),
                  ]),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: tap,
                    child: Center(
                      child: SizedBox(
                        width: 240,
                        height: 240,
                        child: Stack(alignment: Alignment.center, children: [
                          SizedBox(width: 240, height: 240, child: CircularProgressIndicator(value: inRound / target, strokeWidth: 5, color: SK.candle, backgroundColor: Colors.white12, strokeCap: StrokeCap.round)),
                          Glass(radius: 999, child: SizedBox(width: 224, height: 224)),
                          Column(mainAxisSize: MainAxisSize.min, children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              child: Text(presets[p], textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: SK.dhikr, fontSize: presets[p].length > 24 ? 16 : 19, color: SK.text2)),
                            ),
                            TweenAnimationBuilder<double>(
                              key: ValueKey(n),
                              tween: Tween(begin: 0.86, end: 1),
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeOutBack,
                              builder: (_, v, c) => Transform.scale(scale: v, child: c),
                              child: Text('$inRound', style: SK.t(64, w: FontWeight.w200)),
                            ),
                            Text('من $target · الدورة ${n == 0 ? 1 : ((n - 1) ~/ target) + 1}', style: SK.t(12, c: SK.text3)),
                          ]),
                        ]),
                      ),
                    ),
                  ),
                ),
                Text('المس أي مكان', style: SK.t(12, c: SK.text3)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: GlassButton('صفّر', onTap: () => setState(() => n = 0), height: 46)),
                  const SizedBox(width: 10),
                  Expanded(child: GlassButton('الهدف $target', onTap: () => setState(() => target = rounds[(rounds.indexOf(target) + 1) % rounds.length]), height: 46)),
                ]),
                const SizedBox(height: 10),
                // «السبحة العائمة»: the moon over any app
                GlassButton(Settings.I.floatOn ? 'اقفل السبحة العائمة' : 'سبّح فوق أي تطبيق', onTap: _float, height: 46),
              ]),
            ),
          ),
        ),
        Positioned(top: top + 10, right: 16, child: HeaderChip(onTap: () => Navigator.pop(context), child: const Ico('back', size: 18))),
      ]),
    );
  }
}


/// The day (paper) palette for the morning adhkar.
abstract final class _Day {
  static const paper = Color(0xFFF7F0E1);
  static const ink = Color(0xFF231629);
  static const sub = Color(0x99231629);
  static const line = Color(0x1F231629);
  static const candle = Color(0xFFB0702E);
}


/// «شكل الأذكار»: size, weight, line spacing and the virtue, with a live sample.
class DhikrStyleSheet extends StatefulWidget {
  const DhikrStyleSheet({super.key, required this.onChanged});
  final VoidCallback onChanged;
  @override
  State<DhikrStyleSheet> createState() => _DhikrStyleSheetState();
}

class _DhikrStyleSheetState extends State<DhikrStyleSheet> {
  void _set(void Function(Settings s) f) {
    HapticFeedback.selectionClick();
    setState(() => f(Settings.I));
    Settings.I.save();
    widget.onChanged();
  }

  Widget _seg(List<String> labels, int sel, ValueChanged<int> on) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => on(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: sel == i ? kGlassOn : Colors.transparent, borderRadius: BorderRadius.circular(10), border: Border.all(color: sel == i ? kGlassOnEdge : Colors.transparent)),
                  child: Text(labels[i], style: SK.t(13, w: sel == i ? FontWeight.w600 : FontWeight.w400, c: sel == i ? SK.pearl : SK.text2)),
                ),
              ),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    const lines = [1.7, 2.0, 2.4];
    final li = lines.indexWhere((x) => (x - s.dhikrLine).abs() < 0.05);
    return Sheet(
      padding: EdgeInsets.fromLTRB(18, 10, 18, 18 + MediaQuery.paddingOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('شكل الأذكار', style: SK.t(18, w: FontWeight.w300)),
        const SizedBox(height: 12),
        Glass(
          radius: 20,
          tint: const Color(0x11FFFFFF),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: SK.dhikr, fontFamilyFallback: const [SK.naskh], fontSize: s.dhikrSize, fontWeight: s.dhikrBold ? FontWeight.w700 : FontWeight.w400, height: s.dhikrLine, color: SK.pearl),
          ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Text('الحجم', style: SK.t(14)),
          const SizedBox(width: 10),
          // small «أ» where the slider makes it smaller, big «أ» where it grows (the slider runs right to left)
          Text('أ', style: TextStyle(fontFamily: SK.dhikr, fontSize: 15, color: SK.text3)),
          Expanded(
            child: Slider(
              value: s.dhikrSize.clamp(18, 40),
              min: 18,
              max: 40,
              divisions: 11,
              activeColor: SK.candle,
              inactiveColor: Colors.white12,
              onChanged: (v) => _set((s) => s.dhikrSize = v),
            ),
          ),
          Text('أ', style: TextStyle(fontFamily: SK.dhikr, fontSize: 26, color: SK.text2)),
        ]),
        const SizedBox(height: 6),
        _seg(['عادي', 'عريض'], s.dhikrBold ? 1 : 0, (i) => _set((s) => s.dhikrBold = i == 1)),
        const SizedBox(height: 10),
        _seg(['سطور متقاربة', 'عادية', 'واسعة'], li < 0 ? 1 : li, (i) => _set((s) => s.dhikrLine = lines[i])),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('فضل الذكر', style: SK.t(15)), Text('الحديث اللي جه فيه، تحت الذكر', style: SK.t(11.5, c: SK.text3))])),
          Switch(value: s.showVirtue, onChanged: (v) => _set((s) => s.showVirtue = v), activeTrackColor: SK.lilacDeep, activeThumbColor: Colors.white),
        ]),
      ]),
    );
  }
}
