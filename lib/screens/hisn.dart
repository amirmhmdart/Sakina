import 'dart:ui' show FontFeature;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/adhkar.dart';
import '../data/settings.dart';
import '../services/audio.dart';
import '../services/notify.dart';
import '../theme.dart';
import '../widgets/ico.dart';
import '../widgets/living_bg.dart';
import 'home.dart';

void openChapter(BuildContext context, Chapter c) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => AdhkarReader(chapter: c)));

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
    var list = chapters.where((c) => cats[cat] == 'المفضلة' ? s.favourites.contains(c.title) : c.group == cats[cat]).toList();
    if (q.isNotEmpty) list = chapters.where((c) => c.title.contains(q) || c.items.any((d) => d.text.contains(q))).toList();
    return TabPage(
      image: 'assets/bg/adhkar.jpg',
      sheetTop: 170,
      sheet: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Text('الأذكار', style: SK.t(26, w: FontWeight.w300)), const Spacer(), Text('حصن المسلم · كل ذكر بمصدره', style: SK.t(11.5, c: SK.text3))]),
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
        const SizedBox(height: 10),
        SizedBox(
          height: 38,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (var i = 0; i < cats.length; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  label: Text(cats[i], style: SK.t(13.5, c: cat == i ? SK.ink : SK.pearl)),
                  selected: cat == i,
                  showCheckmark: false,
                  selectedColor: SK.pearl,
                  backgroundColor: Colors.white.withValues(alpha: 0.06),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
                  shape: const StadiumBorder(),
                  onSelected: (_) => setState(() => cat = i),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        Glass(
          radius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: list.isEmpty
              ? Padding(padding: const EdgeInsets.all(20), child: Text('اضغط على النجمة جنب أي باب عشان يظهر هنا', style: SK.t(13, c: SK.text3), textAlign: TextAlign.center))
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
  const AdhkarReader({super.key, required this.chapter});
  final Chapter chapter;
  @override
  State<AdhkarReader> createState() => _AdhkarReaderState();
}

class _AdhkarReaderState extends State<AdhkarReader> {
  int i = 0;
  late List<int> counts = List.filled(widget.chapter.items.length, 0);
  int taps = 0;

  void tap() {
    final d = widget.chapter.items[i];
    if (counts[i] >= d.count) return;
    setState(() {
      counts[i]++;
      taps++;
    });
    if (counts[i] >= d.count) {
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
      HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final d = widget.chapter.items[i];
    final done = counts[i] >= d.count;
    final allDone = i == widget.chapter.items.length - 1 && done;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: LivingBackground(image: 'assets/bg/adhkar.jpg', pulse: taps, orbAt: top + 95)),
        Positioned.fill(
          top: top + 150,
          child: Sheet(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            child: Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Text(widget.chapter.title, style: SK.t(20, w: FontWeight.w300)),
                  const Spacer(),
                  Text('${i + 1} / ${widget.chapter.items.length}', style: SK.t(12, c: SK.text3)),
                ]),
                const SizedBox(height: 6),
                ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(value: (i + (done ? 1 : 0)) / widget.chapter.items.length, minHeight: 3, color: SK.lilac, backgroundColor: Colors.white12)),
                const SizedBox(height: 12),
                Expanded(
                  // The whole area counts (not just the card), and the card hugs its text.
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: tap,
                    child: Column(children: [
                      Flexible(
                        child: Glass(
                      radius: 26,
                      padding: const EdgeInsets.all(18),
                      child: SingleChildScrollView(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(d.text, textAlign: TextAlign.center, style: TextStyle(fontFamily: SK.dhikr, fontFamilyFallback: const [SK.naskh], fontSize: Settings.I.dhikrSize * (d.text.length > 160 ? 0.9 : 1), height: 2.0, color: SK.pearl)),
                          if (d.virtue != null) ...[const SizedBox(height: 10), Text(d.virtue!, style: SK.t(13, c: SK.text2, h: 1.7))],
                          const SizedBox(height: 10),
                          Row(children: [
                            LilacGlass(radius: 999, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), child: Text(d.source, style: SK.t(11.5, c: SK.lilacSoft))),
                            const SizedBox(width: 8),
                            Text('× ${d.count}', style: SK.t(12, c: SK.text3)),
                            const Spacer(),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => SharePlus.instance.share(ShareParams(text: '${d.text}\n\n${d.source}\n— من تطبيق سكينة')),
                              icon: const Ico('share', size: 18, color: SK.text2),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                final s = Settings.I, t = widget.chapter.title;
                                s.favourites.contains(t) ? s.favourites.remove(t) : s.favourites.add(t);
                                s.save();
                                setState(() {});
                              },
                              icon: Ico('heart', size: 18, color: Settings.I.favourites.contains(widget.chapter.title) ? SK.candle : SK.text2, fill: Settings.I.favourites.contains(widget.chapter.title) ? 'x' : 'none'),
                            ),
                          ]),
                        ]),
                      ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (taps == 0) Text('اضغط في أي حتة عشان تعدّ', style: SK.t(12, c: SK.text3)),
                    ]),
                  ),
                ),
                const SizedBox(height: 14),
                Center(
                  child: GestureDetector(
                    onTap: tap,
                    child: SizedBox(
                      width: 150,
                      height: 150,
                      child: Stack(alignment: Alignment.center, children: [
                        SizedBox(width: 150, height: 150, child: CircularProgressIndicator(value: counts[i] / d.count, strokeWidth: 5, color: SK.candle, backgroundColor: Colors.white12, strokeCap: StrokeCap.round)),
                        Glass(radius: 999, child: SizedBox(width: 136, height: 136)),
                        Column(mainAxisSize: MainAxisSize.min, children: [
                          TweenAnimationBuilder<double>(
                            key: ValueKey(taps),
                            tween: Tween(begin: 0.86, end: 1),
                            duration: const Duration(milliseconds: 320),
                            curve: Curves.easeOutBack,
                            builder: (_, v, c) => Transform.scale(scale: v, child: c),
                            child: Text('${counts[i]}', style: SK.t(48, w: FontWeight.w200).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                          ),
                          Text(allDone ? 'تقبّل الله' : (done ? 'جاي اللي بعده' : 'من ${d.count}'), style: SK.t(12, c: allDone ? SK.candle : SK.text3)),
                        ]),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: GlassButton('السابق', onTap: i > 0 ? () => setState(() => i--) : null, height: 46)),
                  const SizedBox(width: 10),
                  Expanded(child: PearlButton('التالي', onTap: i < widget.chapter.items.length - 1 ? () => setState(() => i++) : () => Navigator.pop(context), height: 46)),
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
            if (widget.chapter.audio)
              ValueListenableBuilder<String?>(
              valueListenable: Listen.now,
              builder: (_, now, __) {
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
            const SizedBox(width: 8),
            HeaderChip(onTap: () => _size(-2), child: Text('أ-', style: SK.t(14))),
            const SizedBox(width: 6),
            HeaderChip(onTap: () => _size(2), child: Text('أ+', style: SK.t(14))),
          ]),
        ),
      ]),
    );
  }

  void _size(double d) {
    setState(() => Settings.I.dhikrSize = (Settings.I.dhikrSize + d).clamp(16, 34));
    Settings.I.save();
  }

  @override
  void dispose() {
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
  static const presets = ['سُبْحَانَ اللهِ', 'الْحَمْدُ لِلَّهِ', 'اللهُ أَكْبَرُ', 'لَا إِلَهَ إِلَّا اللهُ', 'أَسْتَغْفِرُ اللهَ', 'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ'];
  int p = 0, n = 0, target = 33;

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
          top: top + 150,
          child: Sheet(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            child: Expanded(
              child: Column(children: [
                Row(children: [Text('التسبيح', style: SK.t(22, w: FontWeight.w300)), const Spacer(), Text('النهارده ${Settings.I.tasbihTotal}', style: SK.t(12, c: SK.text3))]),
                const SizedBox(height: 10),
                SizedBox(
                  height: 40,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (var i = 0; i < presets.length; i++)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          label: Text(presets[i], style: TextStyle(fontFamily: SK.dhikr, fontSize: 15, color: p == i ? SK.ink : SK.pearl)),
                          selected: p == i,
                          showCheckmark: false,
                          selectedColor: SK.pearl,
                          backgroundColor: Colors.white.withValues(alpha: 0.06),
                          shape: const StadiumBorder(),
                          onSelected: (_) => setState(() {
                            p = i;
                            n = 0;
                          }),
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
                            Text(presets[p], style: TextStyle(fontFamily: SK.dhikr, fontSize: 19, color: SK.text2)),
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
                Text('اضغط في أي حتة', style: SK.t(12, c: SK.text3)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: GlassButton('صفّر', onTap: () => setState(() => n = 0), height: 46)),
                  const SizedBox(width: 10),
                  Expanded(child: GlassButton(target == 33 ? 'الهدف 33' : 'الهدف 100', onTap: () => setState(() => target = target == 33 ? 100 : 33), height: 46)),
                ]),
              ]),
            ),
          ),
        ),
        Positioned(top: top + 10, right: 16, child: HeaderChip(onTap: () => Navigator.pop(context), child: const Ico('back', size: 18))),
      ]),
    );
  }
}
