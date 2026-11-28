import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show ScrollDirection, RenderParagraph;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/quran.dart';
import '../data/settings.dart';
import '../services/audio.dart';
import '../theme.dart';
import '../widgets/ico.dart';
import '../widgets/living_bg.dart';
import 'features.dart';

// ---------- shared ayah actions ----------

Future<String> _fetch(int s, int a, String edition) async {
  try {
    final r = await http.get(Uri.parse('https://api.alquran.cloud/v1/ayah/$s:$a/$edition'));
    return (jsonDecode(utf8.decode(r.bodyBytes))['data']['text'] as String);
  } catch (_) {
    return 'محتاجين إنترنت عشان نجيب ده.';
  }
}

void _show(BuildContext context, String title, Future<String> body, {bool latin = false}) => showModalBottomSheet(
  context: context,
  backgroundColor: Colors.transparent,
  isScrollControlled: true,
  builder: (_) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
    child: Sheet(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
      child: Flexible(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: SK.t(14, c: SK.lilac)),
              const SizedBox(height: 10),
              FutureBuilder<String>(
                future: body,
                builder: (_, snap) => snap.hasData
                    ? Text(
                        snap.data!,
                        textDirection: latin ? TextDirection.ltr : TextDirection.rtl,
                        style: TextStyle(fontFamily: latin ? SK.ui : SK.dhikr, fontSize: 17, height: 1.9, color: SK.pearl),
                      )
                    : const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator(color: SK.lilac)),
                      ),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

/// Long-press menu on an ayah: tafsir, translation, listen (from here), bookmark, share.
Future<void> showAyahMenu(BuildContext context, Surah surah, int a, {required VoidCallback onChanged, required void Function() playFromHere}) {
  HapticFeedback.mediumImpact();
  final st = Settings.I;
  final key = '${surah.n}:$a';
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      Widget item(String icon, String label, VoidCallback onTap) => ListTile(
        leading: Ico(icon, size: 20, color: SK.lilac),
        title: Text(label, style: SK.t(15.5)),
        onTap: () {
          Navigator.pop(ctx);
          onTap();
        },
      );
      return Sheet(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('سورة ${surah.name} · الآية ${arabicDigits(a)} · صفحة ${arabicDigits(QuranMeta.pageOf(surah.n, a))}', style: SK.t(13, c: SK.text3)),
            ),
            item('book', 'التفسير الميسّر', () => _show(context, 'التفسير الميسّر · ${surah.name} ${arabicDigits(a)}', _fetch(surah.n, a, 'ar.muyassar'))),
            item('translate', 'الترجمة', () => _show(context, 'Translation · Sahih International', _fetch(surah.n, a, 'en.sahih'), latin: true)),
            item('play', 'الاستماع من هنا · ${reciterById(st.reciter).name}', playFromHere),
            item('bookmark', st.ayahBookmarks.contains(key) ? 'شيل من المفضلة' : 'أضف للمفضلة', () {
              st.ayahBookmarks.contains(key) ? st.ayahBookmarks.remove(key) : st.ayahBookmarks.add(key);
              st.save();
              onChanged();
            }),
            item('share', 'نشر', () => SharePlus.instance.share(ShareParams(text: '﴿${surah.ayat[a - 1]}﴾\n[${surah.name}: $a]'))),
          ],
        ),
      );
    },
  );
}

/// Bismillah in the mushaf hand (KFGQPC Hafs text of 1:1).
const bismillah = 'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ';

/// Ornamented surah cartouche, as in the printed Madinah mushaf, drawn in Sakina's candle gold.
class SurahFrame extends StatelessWidget {
  const SurahFrame(this.name, {super.key});
  final String name;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: CustomPaint(
      painter: _CartouchePainter(),
      child: SizedBox(
        height: 62,
        child: Center(
          child: Text('سُورَةُ $name', textAlign: TextAlign.center, style: SK.q(23, h: 1.4)),
        ),
      ),
    ),
  );
}

class _CartouchePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final gold = Paint()
      ..color = SK.candle.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final faint = Paint()
      ..color = SK.candle.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final fill = Paint()..shader = LinearGradient(colors: [SK.candle.withValues(alpha: 0.04), SK.lilac.withValues(alpha: 0.14), SK.candle.withValues(alpha: 0.04)]).createShader(Offset.zero & s);

    // Outer frame with pointed (mihrab-like) ends.
    Path frame(double inset) {
      final h = s.height, w = s.width, tip = 22.0 - inset * 0.4;
      return Path()
        ..moveTo(inset + tip, inset)
        ..lineTo(w - inset - tip, inset)
        ..lineTo(w - inset, h / 2)
        ..lineTo(w - inset - tip, h - inset)
        ..lineTo(inset + tip, h - inset)
        ..lineTo(inset, h / 2)
        ..close();
    }

    canvas.drawPath(frame(0), fill);
    canvas.drawPath(frame(0), gold);
    canvas.drawPath(frame(5), faint);

    // Eight-point stars at both ends and small diamonds on the long edges.
    void star(Offset c, double r) {
      final p = Paint()..color = SK.candle.withValues(alpha: 0.85);
      for (final rot in [0.0, 0.785398]) {
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(rot);
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: r * 1.4, height: r * 1.4), p);
        canvas.restore();
      }
      canvas.drawCircle(c, r * 0.35, Paint()..color = SK.ink);
    }

    void diamond(Offset c, double r) {
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy - r)
          ..lineTo(c.dx + r * 1.6, c.dy)
          ..lineTo(c.dx, c.dy + r)
          ..lineTo(c.dx - r * 1.6, c.dy)
          ..close(),
        Paint()..color = SK.candle.withValues(alpha: 0.7),
      );
    }

    star(Offset(30, s.height / 2), 6);
    star(Offset(s.width - 30, s.height / 2), 6);
    diamond(Offset(s.width / 2, 0), 3);
    diamond(Offset(s.width / 2, s.height), 3);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// The gold ribbon that marks where you stopped reading.
class StopRibbon extends StatelessWidget {
  const StopRibbon({super.key});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsetsDirectional.only(end: 6),
    padding: const EdgeInsets.fromLTRB(9, 3, 7, 3),
    decoration: BoxDecoration(
      color: SK.candle,
      borderRadius: const BorderRadius.horizontal(left: Radius.circular(4), right: Radius.circular(999)),
      boxShadow: [BoxShadow(color: SK.candle.withValues(alpha: 0.45), blurRadius: 12)],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Ico('bookmark', size: 12, color: SK.ink),
        const SizedBox(width: 4),
        Text(
          'وقفت هنا',
          style: SK.t(11.5, w: FontWeight.w600, c: SK.ink, h: 1.2),
        ),
      ],
    ),
  );
}

/// Floating chip shown for a few seconds when a surah opens at your stop.
class StopHint extends StatelessWidget {
  const StopHint({super.key, required this.text, this.onTap});
  final String text;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF2A1A44),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: SK.candle.withValues(alpha: 0.5)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Ico('bookmark', size: 14, color: SK.candle),
          const SizedBox(width: 8),
          Text(text, style: SK.t(13, c: SK.pearl)),
        ],
      ),
    ),
  );
}

/// The ayah-end ornament: KFGQPC Hafs draws Arabic-Indic digits inside the mushaf's round marker.
TextSpan ayahEnd(int n, {Color c = SK.candle}) => TextSpan(
  text: ' ${arabicDigits(n)} ',
  style: TextStyle(color: c),
);

// ---------- reader chrome (fixed bars that never let the text run under them) ----------

const _barTint = Color(0xFF140B22);

/// Fixed top bar: back, title + where you are, then the reader's tools.
class ReaderTopBar extends StatelessWidget {
  const ReaderTopBar({super.key, required this.title, required this.subtitle, required this.actions});
  final String title;
  final String subtitle;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(10, top + 6, 10, 8),
      decoration: BoxDecoration(
        color: _barTint,
        border: Border(bottom: BorderSide(color: SK.candle.withValues(alpha: 0.16))),
      ),
      child: Row(
        children: [
          IconButton(onPressed: () => Navigator.pop(context), icon: const Ico('back', size: 20)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SK.t(16, w: FontWeight.w500),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SK.t(11.5, c: SK.text3),
                ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class BarIcon extends StatelessWidget {
  const BarIcon(this.icon, {super.key, required this.onTap, this.tip, this.color = SK.pearl, this.child});
  final String icon;
  final VoidCallback? onTap;
  final String? tip;
  final Color color;
  final Widget? child;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tip,
    onPressed: onTap,
    icon: child ?? Ico(icon, size: 20, color: color),
  );
}

/// Text size sheet: a slider with a live preview in the mushaf hand.
Future<void> showSizeSheet(BuildContext context, double value, double min, double max, ValueChanged<double> onChanged) => showModalBottomSheet(
  context: context,
  backgroundColor: Colors.transparent,
  builder: (_) {
    var v = value;
    return StatefulBuilder(
      builder: (ctx, set) => Sheet(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('حجم الخط', style: SK.t(14, c: SK.lilac)),
            const SizedBox(height: 8),
            Text('ٱلۡحَمۡدُ لِلَّهِ رَبِّ ٱلۡعَٰلَمِينَ', textAlign: TextAlign.center, style: SK.q(v)),
            Row(
              children: [
                Text('أ', style: SK.t(14, c: SK.text3)),
                Expanded(
                  child: Slider(
                    value: v,
                    min: min,
                    max: max,
                    divisions: ((max - min) / 2).round(),
                    activeColor: SK.candle,
                    inactiveColor: Colors.white.withValues(alpha: 0.12),
                    onChanged: (x) {
                      set(() => v = x);
                      onChanged(x);
                    },
                  ),
                ),
                Text('أ', style: SK.t(22, c: SK.text3)),
              ],
            ),
          ],
        ),
      ),
    );
  },
);

/// The player dock: a floating plum capsule with the reciter, a hairline progress through the queue,
/// and calm controls around one glowing lilac orb. A fade under it keeps the text from running behind.
class ReaderPlayerBar extends StatelessWidget {
  const ReaderPlayerBar({super.key, required this.onPlay, required this.label});
  final VoidCallback onPlay;
  final String label;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ListenableBuilder(
      listenable: Listenable.merge([Recitation.I, Settings.I]),
      builder: (_, __) {
        final r = Recitation.I;
        final c = r.current;
        final rec = reciterById(r.playing ? r.reciterId : Settings.I.reciter);
        final (name, style) = splitReciter(rec.name);
        final progress = r.playing && r.queue.length > 1 ? (r.index + 1) / r.queue.length : 0.0;
        final sp = r.speed == r.speed.roundToDouble() ? '${r.speed.toInt()}' : '${r.speed}';
        Widget ctl(String icon, String tip, VoidCallback? onTap, {Color? color, double size = 22}) => IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Ico(icon, size: size, color: onTap == null ? SK.text3.withValues(alpha: 0.4) : (color ?? SK.pearl)),
        );
        return Container(
          padding: EdgeInsets.fromLTRB(12, 26, 12, 10 + bottom),
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00140B22), Color(0xF0140B22), Color(0xFF140B22)], stops: [0, 0.35, 1]),
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2A1A44), Color(0xFF1C1030)]),
              border: Border.all(color: SK.lilac.withValues(alpha: 0.18)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 30, offset: const Offset(0, 12))],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // progress hairline across the top of the dock
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                  child: SizedBox(
                    height: 2.5,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AnimatedFractionallySizedBox(
                        duration: const Duration(milliseconds: 400),
                        widthFactor: progress.clamp(0.0, 1.0),
                        child: Container(
                          decoration: const BoxDecoration(gradient: LinearGradient(colors: [SK.candle, Color(0xFFFFE0B8)])),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 10, 2),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => pickReciter(context),
                    child: Row(
                      children: [
                        ReciterAvatar(name, size: 34),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SK.t(14, w: FontWeight.w500),
                              ),
                              Text(
                                c == null ? '$label${style == null ? '' : ' · $style'}' : 'الآية ${arabicDigits(c.$2)} · ${arabicDigits(r.index + 1)} من ${arabicDigits(r.queue.length)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SK.t(11.5, c: c == null ? SK.text3 : SK.candle),
                              ),
                            ],
                          ),
                        ),
                        // sleep timer
                        GestureDetector(
                          onTap: () => showSleepSheet(context),
                          child: Container(
                            margin: const EdgeInsetsDirectional.only(end: 6),
                            padding: EdgeInsets.symmetric(horizontal: r.sleepOn ? 10 : 8, vertical: 5),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: r.sleepOn ? SK.candle.withValues(alpha: 0.16) : null,
                              border: Border.all(color: r.sleepOn ? SK.candle.withValues(alpha: 0.5) : Colors.white.withValues(alpha: 0.14)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Ico('moon', size: 14, color: r.sleepOn ? SK.candle : SK.text2),
                                if (r.sleepOn) ...[
                                  const SizedBox(width: 4),
                                  Text(r.sleepMinutes != null ? '${arabicDigits(r.sleepMinutes!)}د' : 'آخر السورة', style: SK.t(11.5, c: SK.candle)),
                                ],
                              ],
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('القارئ', style: SK.t(11.5, c: SK.text2)),
                              const SizedBox(width: 4),
                              const Ico('headphones', size: 14, color: SK.lilac),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      GestureDetector(
                        onTap: r.cycleSpeed,
                        child: Container(
                          width: 44,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: r.speed == 1 ? Colors.white.withValues(alpha: 0.06) : SK.candle.withValues(alpha: 0.16),
                            border: Border.all(color: r.speed == 1 ? Colors.white.withValues(alpha: 0.12) : SK.candle.withValues(alpha: 0.5)),
                          ),
                          child: Text(
                            '$sp×',
                            textDirection: TextDirection.ltr,
                            style: SK.t(12.5, w: FontWeight.w500, c: r.speed == 1 ? SK.text2 : SK.candle),
                          ),
                        ),
                      ),
                      ctl('back', 'الآية اللي قبلها', r.playing ? () => r.skip(-1) : null),
                      GestureDetector(
                        onTap: r.playing ? r.stop : onPlay,
                        child: Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const RadialGradient(center: Alignment(-0.3, -0.4), colors: [Color(0xFFE6DBFF), SK.lilac, SK.lilacDeep], stops: [0, 0.55, 1]),
                            boxShadow: [
                              BoxShadow(
                                color: SK.lilac.withValues(alpha: r.playing ? 0.55 : 0.3),
                                blurRadius: r.playing ? 26 : 16,
                                spreadRadius: r.playing ? 2 : 0,
                              ),
                            ],
                          ),
                          child: Center(child: Ico(r.playing ? 'pause' : 'play', size: 24, color: SK.ink)),
                        ),
                      ),
                      ctl('fwd', 'الآية اللي بعدها', r.playing ? () => r.skip(1) : null),
                      ctl('loop', 'كرر الآية', r.toggleRepeat, color: r.repeatAyah ? SK.candle : SK.text3, size: 20),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// "عبد الباسط عبد الصمد · مرتل" → ("عبد الباسط عبد الصمد", "مرتل").
(String, String?) splitReciter(String n) {
  final i = n.indexOf(' · ');
  return i < 0 ? (n, null) : (n.substring(0, i), n.substring(i + 3));
}

/// A calm monogram for a reciter (first letters of the first two names), in lilac on plum.
class ReciterAvatar extends StatelessWidget {
  const ReciterAvatar(this.name, {super.key, this.size = 40, this.on = false});
  final String name;
  final double size;
  final bool on;
  @override
  Widget build(BuildContext context) {
    final words = name.split(' ').where((x) => x.isNotEmpty).toList();
    // Family name's first letter: العفاسي → ع, عبد الصمد → ص, الحصري → ح.
    var fam = words.isEmpty ? name : words.last;
    if (fam.startsWith('ال') && fam.length > 2) fam = fam.substring(2);
    final m = fam.characters.first;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: on ? [SK.candle, const Color(0xFFE09A5C)] : [const Color(0xFF3A2560), const Color(0xFF241538)]),
        border: Border.all(color: on ? SK.candle : SK.lilac.withValues(alpha: 0.3)),
      ),
      child: Text(
        m,
        style: TextStyle(fontFamily: SK.dhikr, fontFamilyFallback: const [SK.naskh], fontSize: size * 0.5, height: 1.1, color: on ? SK.ink : SK.lilacSoft),
      ),
    );
  }
}

/// Reciter picker built for a growing list: search, murattal/mujawwad filter, monograms,
/// and switching reciter mid-recitation continues from the same ayah.
Future<void> pickReciter(BuildContext context) => showModalBottomSheet(
  context: context,
  backgroundColor: Colors.transparent,
  isScrollControlled: true,
  builder: (ctx) {
    var q = '';
    var f = 0; // 0 all, 1 murattal, 2 mujawwad
    const filters = ['الكل', 'مرتل', 'مجوّد'];
    return StatefulBuilder(
      builder: (ctx, set) {
        final list = reciters.where((r) {
          final (n, st) = splitReciter(r.name);
          if (q.isNotEmpty && !n.contains(q)) return false;
          if (f == 1 && st == 'مجوّد') return false;
          if (f == 2 && st != 'مجوّد') return false;
          return true;
        }).toList();
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          maxChildSize: 0.92,
          builder: (_, sc) => Sheet(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            child: Expanded(
              child: ListView(
                controller: sc,
                padding: EdgeInsets.zero,
                children: [
                  Row(
                    children: [
                      Text('اختار القارئ', style: SK.t(22, w: FontWeight.w300)),
                      const Spacer(),
                      Text('${arabicDigits(reciters.length)} قارئ', style: SK.t(12, c: SK.text3)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Glass(
                    radius: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        const Ico('search', size: 18, color: SK.text3),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            onChanged: (v) => set(() => q = v.trim()),
                            style: SK.t(15),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              hintText: 'اسم القارئ',
                              hintStyle: SK.t(15, c: SK.text3),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (var i = 0; i < filters.length; i++)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: GestureDetector(
                            onTap: () => set(() => f = i),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: f == i ? SK.pearl : Colors.white.withValues(alpha: 0.05),
                                border: Border.all(color: Colors.white.withValues(alpha: f == i ? 0 : 0.12)),
                              ),
                              child: Text(filters[i], style: SK.t(13, c: f == i ? SK.ink : SK.text2)),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final r in list)
                    Builder(
                      builder: (_) {
                        final on = Settings.I.reciter == r.id;
                        final (n, st) = splitReciter(r.name);
                        return InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () {
                            Settings.I.reciter = r.id;
                            Settings.I.save();
                            final rc = Recitation.I;
                            if (rc.playing && rc.reciterId != r.id) rc.start(rc.queue, r.id, from: rc.index);
                            Navigator.pop(ctx);
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 3),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              color: on ? SK.candle.withValues(alpha: 0.08) : null,
                              border: Border.all(color: on ? SK.candle.withValues(alpha: 0.35) : Colors.transparent),
                            ),
                            child: Row(
                              children: [
                                ReciterAvatar(n, on: on),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(n, style: SK.t(15.5, w: on ? FontWeight.w500 : FontWeight.w400)),
                                      if (st != null) Text(st, style: SK.t(12, c: SK.text3)),
                                    ],
                                  ),
                                ),
                                if (on) const Ico('check', size: 18, color: SK.candle),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text('مفيش قارئ بالاسم ده', style: SK.t(14, c: SK.text3)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  },
);

/// Shown when an ayah is tapped: the common actions one tap away (long-press still opens the full menu).
class AyahActionBar extends StatelessWidget {
  const AyahActionBar({super.key, required this.surah, required this.a, required this.onPlay, required this.onChanged, required this.onClose});
  final Surah surah;
  final int a;
  final VoidCallback onPlay;
  final VoidCallback onChanged;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final st = Settings.I;
    final key = '${surah.n}:$a';
    final saved = st.ayahBookmarks.contains(key);
    Widget act(String icon, String label, VoidCallback onTap, {Color color = SK.pearl}) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Ico(icon, size: 20, color: color),
              const SizedBox(height: 4),
              Text(label, style: SK.t(11.5, c: SK.text2)),
            ],
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      decoration: BoxDecoration(
        color: const Color(0xFF221436),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: SK.candle.withValues(alpha: 0.3)),
        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text('${surah.name} · الآية ${arabicDigits(a)}', style: SK.t(12.5, c: SK.candle)),
                ),
                GestureDetector(
                  onTap: onClose,
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Ico('close', size: 16, color: SK.text3),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              act('book', 'التفسير', () => _show(context, 'التفسير الميسّر · ${surah.name} ${arabicDigits(a)}', _fetch(surah.n, a, 'ar.muyassar'))),
              act('play', 'استمع', onPlay),
              act('bookmark', saved ? 'محفوظة' : 'احفظ', () {
                saved ? st.ayahBookmarks.remove(key) : st.ayahBookmarks.add(key);
                st.save();
                onChanged();
              }, color: saved ? SK.candle : SK.pearl),
              act('share', 'مشاركة', () => SharePlus.instance.share(ShareParams(text: '﴿${surah.ayat[a - 1]}﴾\n[${surah.name}: $a]'))),
              act('grid', 'المزيد', () => showAyahMenu(context, surah, a, onChanged: onChanged, playFromHere: onPlay)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Hides the bars while reading down, brings them back on scroll up or a tap on the page.
mixin _ChromeToggle<T extends StatefulWidget> on State<T> {
  bool chrome = true;
  bool onScroll(UserScrollNotification n) {
    if (n.direction == ScrollDirection.reverse && chrome) setState(() => chrome = false);
    if (n.direction == ScrollDirection.forward && !chrome) setState(() => chrome = true);
    return false;
  }

  void toggleChrome() => setState(() => chrome = !chrome);

  Widget slide({required bool top, required Widget child, bool keep = false}) =>
      AnimatedSlide(offset: chrome || keep ? Offset.zero : Offset(0, top ? -1.2 : 1.2), duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic, child: child);
}

// ---------- surah reader (continuous) ----------

class SurahReader extends StatefulWidget {
  const SurahReader({super.key, required this.n, this.ayah});
  final int n;

  /// Open at this ayah (e.g. from "continue reading"). When null, opens where you stopped in this surah.
  final int? ayah;
  @override
  State<SurahReader> createState() => _SurahReaderState();
}

class _SurahReaderState extends State<SurahReader> with _ChromeToggle {
  Surah? s;
  double size = 30;
  final sc = ScrollController();
  int? selected;
  double? dl; // download progress
  bool downloaded = false;
  final Map<int, TapGestureRecognizer> _tap = {};
  final _para = GlobalKey();

  /// The ayah where you stopped last time (in this surah). Marked with a ribbon; fixed while reading.
  int? mark;

  /// The ayah at the top of the screen right now (saved as the new stop when you leave or pause).
  int at = 1;
  bool hint = false;
  List<int> _starts = [];

  @override
  void initState() {
    super.initState();
    QuranMeta.load().then((_) => mounted ? setState(() {}) : null);
    Recitation.I.addListener(_onRecite);
    ReadMark.load().then((m) {
      if (!mounted) return;
      final target = widget.ayah ?? (m != null && m.s == widget.n ? m.a : null);
      if (target != null && target > 1) {
        setState(() {
          mark = target;
          hint = true;
        });
        _jumpWhenReady(target);
        Future.delayed(const Duration(seconds: 5), () => mounted ? setState(() => hint = false) : null);
      }
    });
    Quran.load().then((v) {
      setState(() => s = v[widget.n - 1]);
      Recitation.isDownloaded(Settings.I.reciter, widget.n, v[widget.n - 1].ayat.length).then((d) => mounted ? setState(() => downloaded = d) : null);
    });
    SharedPreferences.getInstance().then((sp) {
      sp.setInt('quran.last', widget.n);
      setState(() => size = sp.getDouble('quran.size2') ?? 30);
    });
  }

  @override
  void dispose() {
    Recitation.I.removeListener(_onRecite);
    Recitation.I.stop(); // no player is left running with no way to stop it
    for (final r in _tap.values) {
      r.dispose();
    }
    sc.dispose();
    super.dispose();
  }

  TapGestureRecognizer _tapFor(int a) => _tap.putIfAbsent(a, () => TapGestureRecognizer()..onTap = () => setState(() => selected = selected == a ? null : a));

  /// Listening counts as reading: the ayah being recited becomes the stop.
  void _onRecite() {
    final c = Recitation.I.current;
    if (c != null && c.$1 == widget.n) {
      at = c.$2;
      ReadMark.save(widget.n, c.$2);
    }
  }

  RenderParagraph? get _rp => _para.currentContext?.findRenderObject() as RenderParagraph?;

  /// The y (on screen) just under the top bar: the line you are reading.
  double get _readLine => MediaQuery.paddingOf(context).top + (chrome ? 78 : 24);

  /// Which ayah sits at the reading line, from the laid-out text.
  int _ayahAtReadLine() {
    final rp = _rp;
    if (rp == null || _starts.isEmpty || !rp.attached) return at;
    final local = rp.globalToLocal(Offset(rp.localToGlobal(Offset.zero).dx + rp.size.width / 2, _readLine + 12));
    if (local.dy <= 0) return 1;
    final pos = rp.getPositionForOffset(local).offset;
    var a = 1;
    for (var i = 0; i < _starts.length; i++) {
      if (_starts[i] <= pos) a = i + 1;
    }
    return a;
  }

  bool _onScrollEnd(ScrollEndNotification n) {
    final a = _ayahAtReadLine();
    if (widget.n == 114 && a >= 4) maybeCelebrateKhatma(context);
    if (a != at || a > 1) {
      at = a;
      ReadMark.save(widget.n, a);
    }
    return false;
  }

  /// Scrolls so that ayah [a] sits at the reading line, once the text is laid out.
  void _jumpWhenReady(int a, [int tries = 0]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final rp = _rp;
      if (!mounted) return;
      if (rp == null || _starts.length < a || !sc.hasClients || !rp.hasSize) {
        if (tries < 40) Future.delayed(const Duration(milliseconds: 50), () => _jumpWhenReady(a, tries + 1));
        return;
      }
      final caret = rp.getOffsetForCaret(TextPosition(offset: _starts[a - 1]), Rect.zero);
      final y = rp.localToGlobal(caret).dy;
      final target = (sc.offset + y - _readLine - 40).clamp(0.0, sc.position.maxScrollExtent);
      sc.jumpTo(target);
      at = a;
    });
  }

  void _play(int from) {
    final surah = s!;
    Recitation.I.start([for (var a = 1; a <= surah.ayat.length; a++) (surah.n, a)], Settings.I.reciter, from: from);
  }

  Future<void> _setSize(double v) async {
    setState(() => size = v);
    (await SharedPreferences.getInstance()).setDouble('quran.size2', v);
  }

  Future<void> _download() async {
    final surah = s!;
    setState(() => dl = 0);
    final ok = await Recitation.downloadSurah(Settings.I.reciter, surah.n, surah.ayat.length, (p) {
      if (mounted) setState(() => dl = p);
    });
    if (!mounted) return;
    setState(() {
      dl = null;
      downloaded = ok;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: SK.plum,
        content: Text(ok ? 'السورة اتحمّلت، تقدر تسمعها من غير نت' : 'التحميل ماكملش، اتأكد من النت', style: SK.t(13)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final surah = s;
    final meta = QuranMeta.pages.isNotEmpty && surah != null;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: LivingBackground(image: 'assets/bg/quran.jpg', scroll: sc, orbAt: top + 110),
          ),
          NotificationListener<ScrollEndNotification>(
            onNotification: _onScrollEnd,
            child: NotificationListener<UserScrollNotification>(
              onNotification: onScroll,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => selected != null ? setState(() => selected = null) : toggleChrome(),
                child: CustomScrollView(
                  controller: sc,
                  slivers: [
                    SliverToBoxAdapter(child: SizedBox(height: top + 150)),
                    SliverToBoxAdapter(
                      child: Sheet(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 240),
                        child: surah == null
                            ? const SizedBox(height: 200)
                            : ListenableBuilder(
                                listenable: Recitation.I,
                                builder: (_, __) {
                                  final cur = Recitation.I.current;
                                  // Character offset where each ayah starts (a WidgetSpan counts as one).
                                  final starts = <int>[];
                                  var off = 0;
                                  for (var i = 0; i < surah.ayat.length; i++) {
                                    if (mark == i + 1) off += 1;
                                    starts.add(off);
                                    off += surah.ayat[i].length + ' ${arabicDigits(i + 1)} '.length;
                                  }
                                  _starts = starts;
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      SurahFrame(surah.name),
                                      Text(
                                        '${surah.meccan ? 'مكية' : 'مدنية'} · ${arabicDigits(surah.ayat.length)} آية · اضغط على أي آية',
                                        textAlign: TextAlign.center,
                                        style: SK.t(11.5, c: SK.text3),
                                      ),
                                      const SizedBox(height: 12),
                                      if (surah.n != 1 && surah.n != 9) Text(bismillah, textAlign: TextAlign.center, style: SK.q(size * 0.92)),
                                      Text.rich(
                                        key: _para,
                                        TextSpan(
                                          children: [
                                            for (var i = 0; i < surah.ayat.length; i++) ...[
                                              if (mark == i + 1) const WidgetSpan(alignment: PlaceholderAlignment.middle, child: StopRibbon()),
                                              TextSpan(
                                                text: surah.ayat[i],
                                                recognizer: _tapFor(i + 1),
                                                style: (selected == i + 1 || (cur != null && cur.$1 == surah.n && cur.$2 == i + 1))
                                                    ? TextStyle(backgroundColor: SK.lilac.withValues(alpha: 0.22), color: Colors.white)
                                                    : mark == i + 1
                                                    ? TextStyle(backgroundColor: SK.candle.withValues(alpha: 0.12))
                                                    : (Settings.I.ayahBookmarks.contains('${surah.n}:${i + 1}') ? const TextStyle(color: SK.lilacSoft) : null),
                                              ),
                                              ayahEnd(i + 1),
                                            ],
                                          ],
                                        ),
                                        textAlign: TextAlign.start,
                                        textDirection: TextDirection.rtl,
                                        style: SK.q(size),
                                      ),
                                    ],
                                  );
                                },
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: slide(
              top: true,
              child: ReaderTopBar(
                title: surah == null ? '' : 'سورة ${surah.name}',
                subtitle: meta ? 'الجزء ${arabicDigits(QuranMeta.juzOf(surah.n, mark ?? 1))} · صفحة ${arabicDigits(QuranMeta.pageOf(surah.n, mark ?? 1))}' : '',
                actions: [
                  if (surah != null)
                    BarIcon(
                      'book',
                      tip: 'المصحف',
                      onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => MushafReader(page: QuranMeta.pageOf(surah.n, 1)))),
                    ),
                  if (surah != null)
                    BarIcon(
                      'download',
                      tip: 'تحميل التلاوة',
                      onTap: dl != null || downloaded ? null : _download,
                      child: dl != null
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(value: dl, strokeWidth: 2.2, color: SK.lilac),
                            )
                          : Ico(downloaded ? 'check' : 'download', size: 20, color: downloaded ? SK.lilac : SK.pearl),
                    ),
                  BarIcon('type', tip: 'حجم الخط', onTap: () => showSizeSheet(context, size, 22, 44, _setSize)),
                ],
              ),
            ),
          ),
          if (surah != null && mark != null)
            Positioned(
              top: top + 76,
              left: 0,
              right: 0,
              child: Center(
                child: AnimatedOpacity(
                  opacity: hint ? 1 : 0,
                  duration: const Duration(milliseconds: 400),
                  child: IgnorePointer(
                    ignoring: !hint,
                    child: StopHint(text: 'كنت واقف هنا · الآية ${arabicDigits(mark!)}', onTap: () => setState(() => hint = false)),
                  ),
                ),
              ),
            ),
          if (surah != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      child: AyahActionBar(surah: surah, a: selected!, onPlay: () => _play(selected! - 1), onChanged: () => setState(() {}), onClose: () => setState(() => selected = null)),
                    ),
                  slide(
                    top: false,
                    keep: true,
                    child: ReaderPlayerBar(label: 'استمع للسورة', onPlay: () => _play(0)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ---------- mushaf (604 pages, swipe like the printed mushaf) ----------

class MushafReader extends StatefulWidget {
  const MushafReader({super.key, this.page = 1});
  final int page;
  @override
  State<MushafReader> createState() => _MushafReaderState();
}

class _MushafReaderState extends State<MushafReader> with _ChromeToggle {
  List<Surah> all = [];
  late final PageController pc = PageController(initialPage: widget.page - 1);
  int page = 1;
  double size = 26;
  (int, int)? selected;
  (int, int)? mark; // where you stopped, marked with the ribbon
  final _tap = <String, TapGestureRecognizer>{};

  @override
  void initState() {
    super.initState();
    page = widget.page;
    Future.wait([Quran.load(), QuranMeta.load()]).then((v) => setState(() => all = v[0] as List<Surah>));
    ReadMark.load().then((m) => m != null && mounted ? setState(() => mark = (m.s, m.a)) : null);
    Recitation.I.addListener(_follow);
    SharedPreferences.getInstance().then((sp) => setState(() => size = sp.getDouble('mushaf.size2') ?? 26));
  }

  /// Turn the page by itself when the recitation reaches the next page.
  void _follow() {
    final c = Recitation.I.current;
    if (c == null || QuranMeta.pages.isEmpty || !pc.hasClients) return;
    final p = QuranMeta.pageOf(c.$1, c.$2);
    if (p != page) pc.animateToPage(p - 1, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    Recitation.I.removeListener(_follow);
    Recitation.I.stop();
    for (final r in _tap.values) {
      r.dispose();
    }
    pc.dispose();
    super.dispose();
  }

  TapGestureRecognizer _tapFor(int s, int a) => _tap.putIfAbsent('$s:$a', () => TapGestureRecognizer()..onTap = () => setState(() => selected = selected == (s, a) ? null : (s, a)));

  void _play(int s, int a) {
    final surah = all[s - 1];
    Recitation.I.start([for (var k = a; k <= surah.ayat.length; k++) (s, k)], Settings.I.reciter);
  }

  Future<void> _setSize(double v) async {
    setState(() => size = v);
    (await SharedPreferences.getInstance()).setDouble('mushaf.size2', v);
  }

  Widget _page(int p) {
    final ayat = QuranMeta.ayatOn(p, all);
    if (ayat.isEmpty) return const SizedBox();
    return ListenableBuilder(
      listenable: Recitation.I,
      builder: (_, __) {
        final cur = Recitation.I.current;
        final blocks = <Widget>[];
        var spans = <InlineSpan>[];
        void flush() {
          if (spans.isEmpty) return;
          blocks.add(
            Text.rich(
              TextSpan(children: spans),
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: SK.q(size, h: 2.0),
            ),
          );
          spans = [];
        }

        for (final (s, a) in ayat) {
          if (a == 1) {
            flush();
            blocks.add(SurahFrame(all[s - 1].name));
            if (s != 1 && s != 9) blocks.add(Text(bismillah, textAlign: TextAlign.center, style: SK.q(size * 0.92)));
          }
          final on = (cur != null && cur.$1 == s && cur.$2 == a) || selected == (s, a);
          if (mark == (s, a)) spans.add(const WidgetSpan(alignment: PlaceholderAlignment.middle, child: StopRibbon()));
          spans.add(
            TextSpan(
              text: all[s - 1].ayat[a - 1],
              recognizer: _tapFor(s, a),
              style: on
                  ? TextStyle(backgroundColor: SK.lilac.withValues(alpha: 0.22), color: Colors.white)
                  : (Settings.I.ayahBookmarks.contains('$s:$a') ? const TextStyle(color: SK.lilacSoft) : null),
            ),
          );
          spans.add(ayahEnd(a));
        }
        flush();
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 78, 16, 190),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...blocks,
              const SizedBox(height: 14),
              Center(
                child: Text(arabicDigits(p), style: SK.t(13, c: SK.candle)),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final first = all.isEmpty || QuranMeta.pages.isEmpty ? null : QuranMeta.ayatOn(page, all).first;
    final sel = selected;
    return Scaffold(
      backgroundColor: SK.bg,
      body: Stack(
        children: [
          Positioned.fill(child: Container(color: const Color(0xFF140B20))),
          Positioned.fill(
            child: all.isEmpty || QuranMeta.pages.isEmpty
                ? const Center(child: CircularProgressIndicator(color: SK.lilac))
                : NotificationListener<UserScrollNotification>(
                    onNotification: (n) => n.metrics.axis == Axis.vertical ? onScroll(n) : false,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => selected != null ? setState(() => selected = null) : toggleChrome(),
                      child: PageView.builder(
                        controller: pc,
                        itemCount: 604,
                        onPageChanged: (p) {
                          setState(() {
                            page = p + 1;
                            selected = null;
                          });
                          SharedPreferences.getInstance().then((sp) => sp.setInt('mushaf.last', p + 1));
                          final first = QuranMeta.ayatOn(p + 1, all).first;
                          ReadMark.save(first.$1, first.$2);
                          if (p + 1 == 604) maybeCelebrateKhatma(context);
                        },
                        itemBuilder: (_, i) => _page(i + 1),
                      ),
                    ),
                  ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: slide(
              top: true,
              child: ReaderTopBar(
                title: first == null ? '' : 'سورة ${all[first.$1 - 1].name}',
                subtitle: first == null ? '' : 'الجزء ${arabicDigits(QuranMeta.juzOf(first.$1, first.$2))} · الحزب ${arabicDigits(QuranMeta.hizbOf(first.$1, first.$2))} · صفحة ${arabicDigits(page)}',
                actions: [BarIcon('type', tip: 'حجم الخط', onTap: () => showSizeSheet(context, size, 20, 38, _setSize))],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (sel != null && all.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: AyahActionBar(surah: all[sel.$1 - 1], a: sel.$2, onPlay: () => _play(sel.$1, sel.$2), onChanged: () => setState(() {}), onClose: () => setState(() => selected = null)),
                  ),
                slide(
                  top: false,
                  keep: true,
                  child: ReaderPlayerBar(
                    label: 'استمع للصفحة',
                    onPlay: () {
                      if (all.isEmpty) return;
                      Recitation.I.start(QuranMeta.ayatOn(page, all), Settings.I.reciter);
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the mushaf at the last page read.
Future<void> openMushaf(BuildContext context) async {
  final sp = await SharedPreferences.getInstance();
  if (!context.mounted) return;
  Navigator.push(context, MaterialPageRoute(builder: (_) => MushafReader(page: sp.getInt('mushaf.last') ?? 1)));
}

/// Sleep timer for recitation: the voice fades out gently, or stops when the surah ends.
Future<void> showSleepSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final r = Recitation.I;
        Widget opt(String label, VoidCallback onTap, {bool on = false}) => InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                onTap();
                Navigator.pop(ctx);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                margin: const EdgeInsets.symmetric(vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: on ? SK.candle.withValues(alpha: 0.10) : null,
                  border: Border.all(color: on ? SK.candle.withValues(alpha: 0.4) : Colors.transparent),
                ),
                child: Row(children: [Text(label, style: SK.t(15.5)), const Spacer(), if (on) const Ico('check', size: 17, color: SK.candle)]),
              ),
            );
        return Sheet(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 26),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Ico('moon', size: 18, color: SK.candle),
              const SizedBox(width: 8),
              Text('مؤقّت النوم', style: SK.t(20, w: FontWeight.w300)),
            ]),
            Padding(padding: const EdgeInsets.fromLTRB(2, 4, 2, 10), child: Text('الصوت بيوطى بالراحة لحد ما يقف', style: SK.t(12.5, c: SK.text3))),
            for (final m in [15, 30, 45, 60]) opt('${arabicDigits(m)} دقيقة', () => r.setSleep(Duration(minutes: m))),
            opt('لحد آخر السورة', () => r.setSleep(null, endOfSurah: true), on: r.sleepEndOfSurah),
            if (r.sleepOn) opt('إلغاء المؤقّت', () => r.setSleep(null)),
          ]),
        );
      },
    );
