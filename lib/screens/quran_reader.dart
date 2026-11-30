import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show ScrollDirection, RenderParagraph;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/mushaf.dart';
import '../data/quran.dart';
import '../data/study.dart';
import '../data/settings.dart';
import '../services/audio.dart';
import '../theme.dart';
import '../widgets/ico.dart';
import '../widgets/quran_text.dart';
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
                    : Padding(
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

/// «فهم الآية»: the Muyassar tafsir, the hard words explained, and the cause of revelation when one is
/// reported, all offline. Each part carries its source.
Future<void> showAyahStudy(BuildContext context, Surah surah, int a) async {
  await Study.load();
  if (!context.mounted) return;
  final parts = <(String, String, String?)>[
    ('التفسير الميسّر', 'مجمع الملك فهد', Study.tafsir(surah.n, a)),
    ('معاني الكلمات', 'السراج في بيان غريب القرآن', Study.meanings(surah.n, a)),
    ('سبب النزول', 'أسباب النزول للواحدي', Study.asbab(surah.n, a)),
  ].where((p) => p.$3 != null && p.$3!.trim().isNotEmpty).toList();
  await showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.78),
      child: Sheet(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
        child: Flexible(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${surah.name} · الآية ${arabicDigits(a)}', style: SK.t(13, c: SK.candle)),
              const SizedBox(height: 6),
              QuranAyah(surah.n, a, fallback: surah.ayat[a - 1], size: 22, accent: mushafAccent()),
              for (final (title, source, body) in parts) ...[
                const SizedBox(height: 16),
                Row(children: [
                  Text(title, style: SK.t(15, w: FontWeight.w500, c: SK.lilacSoft)),
                  const Spacer(),
                  Text(source, style: SK.t(10.5, c: SK.text3)),
                ]),
                const SizedBox(height: 6),
                Text(body!, style: TextStyle(fontFamily: SK.dhikr, fontFamilyFallback: const [SK.naskh], fontSize: 16.5, height: 1.9, color: SK.pearl)),
              ],
              const SizedBox(height: 14),
              Text('المصادر من الموسوعة القرآنية (quranpedia.net)', style: SK.t(10.5, c: SK.text3)),
            ]),
          ),
        ),
      ),
    ),
  );
}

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
            item('book', 'التفسير ومعاني الكلمات', () => showAyahStudy(context, surah, a)),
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

/// The mushaf's ornaments (surah frames, ayah markers, page number): with the sky by default,
/// or the owner's pick in «تخصيص». [light] darkens it for the paper page.
Color mushafAccent({bool light = false}) {
  final c = switch (Settings.I.mushafTint) {
    1 => SK.candle,
    2 => const Color(0xFF6FBF8E),
    3 => const Color(0xFFCFD4DC),
    _ => skyAccent(),
  };
  if (!light) return c;
  final h = HSLColor.fromColor(c);
  return h.withLightness((h.lightness * 0.55).clamp(0.22, 0.42)).withSaturation((h.saturation * 1.1).clamp(0, 1)).toColor();
}

/// Ornamented surah cartouche, as in the printed Madinah mushaf, drawn in the mushaf's accent.
class SurahFrame extends StatelessWidget {
  const SurahFrame(this.name, {super.key, this.ink = SK.pearl, this.accent, this.height = 62, this.gap = 8});
  final String name;
  final Color ink;
  final Color? accent;
  final double height, gap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: gap),
    child: CustomPaint(
      painter: _CartouchePainter(accent ?? mushafAccent()),
      child: SizedBox(
        height: height,
        child: Center(
          child: FractionallySizedBox(
            widthFactor: 0.42,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'سُورَةُ $name',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: SK.dhikr, fontWeight: FontWeight.w700, fontSize: height * 0.46, height: 1.2, color: ink),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _CartouchePainter extends CustomPainter {
  _CartouchePainter(this.a);
  final Color a;

  /// The surah band of the printed mushaf: a full-width frame with a rosette panel at each end, a
  /// running line of small lozenges, and the name in a lobed cartouche at the centre. All in [a].
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final line = Paint()
      ..color = a.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final thin = Paint()
      ..color = a.withValues(alpha: 0.38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final band = Rect.fromLTWH(0.6, 0.6, w - 1.2, h - 1.2);
    canvas.drawRect(band, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [a.withValues(alpha: 0.16), a.withValues(alpha: 0.07)]).createShader(band));
    canvas.drawRect(band, line);
    canvas.drawRect(band.deflate(3.2), thin);

    // the two end panels, each with an eight-petal rosette inside an eight-point star
    final pw = h * 1.05;
    for (final left in [true, false]) {
      final r = left ? Rect.fromLTWH(3.2, 3.2, pw, h - 6.4) : Rect.fromLTWH(w - 3.2 - pw, 3.2, pw, h - 6.4);
      canvas.drawLine(Offset(left ? r.right : r.left, r.top), Offset(left ? r.right : r.left, r.bottom), thin);
      final c = r.center;
      final rr = math.min(r.width, r.height) * 0.36;
      final petal = Paint()..color = a.withValues(alpha: 0.5);
      for (var k = 0; k < 8; k++) {
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(k * math.pi / 4);
        canvas.drawOval(Rect.fromCenter(center: Offset(0, -rr * 0.52), width: rr * 0.42, height: rr * 0.9), petal);
        canvas.restore();
      }
      for (final rot in [0.0, math.pi / 4]) {
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(rot);
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: rr * 1.75, height: rr * 1.75), thin);
        canvas.restore();
      }
      canvas.drawCircle(c, rr * 0.22, Paint()..color = a.withValues(alpha: 0.9));
    }

    // the cartouche: a long shield with pointed ends (the mushaf's name plate), drawn twice — a firm
    // outline and a hairline inside — and darker within so the name reads
    final cw = math.min(w * 0.5, w - 2 * pw - 40), ch = h * 0.72;
    final cr = Rect.fromCenter(center: Offset(w / 2, h / 2), width: cw, height: ch);
    Path plate(Rect r) {
      final tip = r.height * 0.62;
      return Path()
        ..moveTo(r.left, r.center.dy)
        ..cubicTo(r.left + tip * 0.35, r.top + r.height * 0.05, r.left + tip * 0.7, r.top, r.left + tip, r.top)
        ..lineTo(r.right - tip, r.top)
        ..cubicTo(r.right - tip * 0.7, r.top, r.right - tip * 0.35, r.top + r.height * 0.05, r.right, r.center.dy)
        ..cubicTo(r.right - tip * 0.35, r.bottom - r.height * 0.05, r.right - tip * 0.7, r.bottom, r.right - tip, r.bottom)
        ..lineTo(r.left + tip, r.bottom)
        ..cubicTo(r.left + tip * 0.7, r.bottom, r.left + tip * 0.35, r.bottom - r.height * 0.05, r.left, r.center.dy)
        ..close();
    }

    canvas.drawPath(plate(cr), Paint()..color = const Color(0xFF120A1C).withValues(alpha: 0.22));
    canvas.drawPath(plate(cr), line);
    canvas.drawPath(plate(cr.deflate(3.4)), thin);
    // small finials at the plate's points
    for (final x in [cr.left - 5, cr.right + 5]) {
      canvas.drawCircle(Offset(x, h / 2), 1.8, Paint()..color = a.withValues(alpha: 0.8));
    }

    // a quiet run of lozenges between the panels and the cartouche
    final dot = Paint()..color = a.withValues(alpha: 0.4);
    void run(double from, double to) {
      final n = ((to - from) / 9).floor();
      for (var i = 0; i < n; i++) {
        final x = from + (to - from) * (i + 0.5) / n;
        canvas.drawPath(
          Path()
            ..moveTo(x, h / 2 - 2.2)
            ..lineTo(x + 3.2, h / 2)
            ..lineTo(x, h / 2 + 2.2)
            ..lineTo(x - 3.2, h / 2)
            ..close(),
          dot,
        );
      }
    }

    run(3.2 + pw + 8, cr.left - 12);
    run(cr.right + 12, w - 3.2 - pw - 8);
  }

  @override
  bool shouldRepaint(covariant _CartouchePainter old) => old.a != a;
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
/// «وضع الحفظ»: each word becomes its first letter (with its harakat) and a stretch, so you can
/// test yourself and tap to check.
String hifzHint(String ayah) => ayah.split(' ').map((w) {
      final m = RegExp(r'^[^\u064B-\u065F\u0670\u06D6-\u06ED][\u064B-\u065F\u0670\u06D6-\u06ED]*').firstMatch(w);
      return m == null ? w : '${m.group(0)}ـــ';
    }).join(' ');

TextSpan ayahEnd(int n, {Color c = SK.candle}) => TextSpan(
  text: ' ${mushafDigits(n)} ',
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
      builder: (_, _) {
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
                                r.whole != null
                                    ? 'السورة كاملة · متصلة'
                                    : (c == null ? '$label${style == null ? '' : ' · $style'}' : 'الآية ${arabicDigits(c.$2)} · ${arabicDigits(r.index + 1)} من ${arabicDigits(r.queue.length)}'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SK.t(11.5, c: c == null && r.whole == null ? SK.text3 : SK.candle),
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
                                if (r.sleepOn) ...[const SizedBox(width: 4), Text(r.sleepMinutes != null ? '${arabicDigits(r.sleepMinutes!)}د' : 'آخر السورة', style: SK.t(11.5, c: SK.candle))],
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
                              Ico('headphones', size: 14, color: SK.lilac),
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
                            // a glass orb in lilac (no solid buttons): clear body, lit rim
                            gradient: RadialGradient(center: const Alignment(-0.3, -0.4), colors: [Colors.white.withValues(alpha: 0.38), SK.lilac.withValues(alpha: 0.30), SK.lilacDeep.withValues(alpha: 0.30)], stops: const [0, 0.55, 1]),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.2),
                            boxShadow: [
                              BoxShadow(
                                color: SK.lilac.withValues(alpha: r.playing ? 0.55 : 0.3),
                                blurRadius: r.playing ? 26 : 16,
                                spreadRadius: r.playing ? 2 : 0,
                              ),
                            ],
                          ),
                          child: Center(child: Ico(r.playing ? 'pause' : 'play', size: 24, color: SK.pearl)),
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
                                color: f == i ? kGlassOn : Colors.white.withValues(alpha: 0.05),
                                border: Border.all(color: f == i ? kGlassOnEdge : Colors.white.withValues(alpha: 0.12)),
                              ),
                              child: Text(filters[i], style: SK.t(13, w: f == i ? FontWeight.w600 : FontWeight.w400, c: f == i ? SK.pearl : SK.text2)),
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
                            if (rc.playing && rc.reciterId != r.id) rc.start(rc.whole != null ? [(rc.whole!, 1)] : rc.queue, r.id, from: rc.whole != null ? 0 : rc.index);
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
              act('book', 'افهمها', () => showAyahStudy(context, surah, a)),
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

  /// The player stays out of the way: it shows only while a recitation is playing or when asked for
  /// (the small «المشغّل» handle at the bottom); otherwise the page is all Qur'an.
  bool playerOpen = false, playerAway = false;

  bool get playerShown => chrome && !playerAway && (playerOpen || Recitation.I.playing);

  Widget dock(Widget player) => ListenableBuilder(
    listenable: Recitation.I,
    builder: (context, _) {
      final show = playerShown;
      return Stack(
        alignment: Alignment.bottomCenter,
        children: [
          IgnorePointer(
            ignoring: show,
            child: AnimatedOpacity(
              opacity: show ? 0 : 1,
              duration: const Duration(milliseconds: 220),
              child: GestureDetector(
                onTap: () => setState(() {
                  chrome = true;
                  playerOpen = true;
                  playerAway = false;
                }),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(40, 14, 40, 10 + MediaQuery.paddingOf(context).bottom),
                  child: Glass(
                    radius: 999,
                    tint: const Color(0xCC1A0F2A),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Ico('headphones', size: 13, color: SK.lilacSoft),
                        const SizedBox(width: 6),
                        Text('المشغّل', style: SK.t(11.5, c: SK.lilacSoft)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          AnimatedSlide(
            offset: show ? Offset.zero : const Offset(0, 1.2),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: IgnorePointer(
              ignoring: !show,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => setState(() {
                      playerOpen = false;
                      playerAway = true;
                    }),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(40, 6, 40, 6),
                      child: Glass(
                        radius: 999,
                        tint: const Color(0xCC1A0F2A),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        child: RotatedBox(quarterTurns: 3, child: Ico('fwd', size: 13, color: SK.lilacSoft)),
                      ),
                    ),
                  ),
                  player,
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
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
    // the same printed hand as the mushaf, once this surah's page fonts are on the phone
    Mushaf.changed.addListener(_fontsCame);
    Mushaf.index().then((_) async {
      await Quran.load();
      _pages = {for (final x in [widget.n, for (final f in _following) f.n]) ...Mushaf.pagesOf(x)}.toList();
      for (final p in _pages) {
        Mushaf.ensure(p);
      }
      _fontsCame();
    });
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
      setState(() {
        s = v[widget.n - 1];
        _all = v;
      });
      Recitation.isDownloaded(Settings.I.reciter, widget.n, v[widget.n - 1].ayat.length).then((d) => mounted ? setState(() => downloaded = d) : null);
    });
    SharedPreferences.getInstance().then((sp) {
      sp.setInt('quran.last', widget.n);
      setState(() => size = sp.getDouble('quran.size2') ?? 30);
    });
  }

  List<int> _pages = [];
  List<Surah> _all = [];

  /// Short surahs read on, one under another in the mushaf's order (as in Juz' Amma): the ones after
  /// this surah while they're short. A tap on their ayat opens that surah.
  List<Surah> get _following {
    final cur = s;
    if (cur == null || _all.isEmpty || cur.ayat.length > 40) return const [];
    final out = <Surah>[];
    var total = cur.ayat.length;
    for (var n = cur.n + 1; n <= 114; n++) {
      final x = _all[n - 1];
      if (x.ayat.length > 40 || total + x.ayat.length > 120) break;
      out.add(x);
      total += x.ayat.length;
    }
    return out;
  }

  bool get _qcf => _pages.isNotEmpty && _pages.every(Mushaf.ready.contains);

  final _open = <String, TapGestureRecognizer>{};
  TapGestureRecognizer _openFor(int n, int a) => _open.putIfAbsent(
        '$n:$a',
        () => TapGestureRecognizer()..onTap = () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => SurahReader(n: n, ayah: a))),
      );

  /// An ayah's words (with the space after); in memorisation mode, until tapped, only its first
  /// word reads and the rest is faint.
  List<InlineSpan> _ayahWords(String words, String family, int a, {required bool first, TextStyle? style}) {
    final st = (style ?? const TextStyle()).copyWith(fontFamily: family);
    final r = _tapFor(a);
    if (!Settings.I.hifz || revealed.contains(a)) return [TextSpan(text: '$words ', recognizer: r, style: st)];
    final faint = st.copyWith(color: SK.pearl.withValues(alpha: 0.12));
    final i = words.indexOf(' ');
    if (!first) return [TextSpan(text: '$words ', recognizer: r, style: faint)];
    if (i < 0) return [TextSpan(text: '$words ', recognizer: r, style: st)];
    return [TextSpan(text: words.substring(0, i), recognizer: r, style: st), TextSpan(text: '${words.substring(i)} ', recognizer: r, style: faint)];
  }
  void _fontsCame() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Mushaf.changed.removeListener(_fontsCame);
    Recitation.I.removeListener(_onRecite);
    Recitation.I.stop(); // no player is left running with no way to stop it
    for (final r in _tap.values) {
      r.dispose();
    }
    sc.dispose();
    super.dispose();
  }

  TapGestureRecognizer _tapFor(int a) => _tap.putIfAbsent(
    a,
    () => TapGestureRecognizer()
      ..onTap = () => setState(() {
        // «وضع الحفظ»: the first tap shows the hidden ayah, the next ones work as usual
        if (Settings.I.hifz && !revealed.contains(a)) {
          revealed.add(a);
          return;
        }
        selected = selected == a ? null : a;
      }),
  );

  /// «وضع الحفظ»: ayat shown so far (the rest show only the first letter of each word).
  final revealed = <int>{};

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
                                builder: (_, _) {
                                  final cur = Recitation.I.current;
                                  // Character offset where each ayah starts (a WidgetSpan counts as one).
                                  final starts = <int>[];
                                  var off = 0;
                                  final qcf = _qcf;
                                  final glyphs = qcf ? [for (var i = 0; i < surah.ayat.length; i++) Mushaf.ayah(surah.n, i + 1)] : const <List<(int, String, String)>>[];
                                  for (var i = 0; i < surah.ayat.length; i++) {
                                    if (mark == i + 1) off += 1;
                                    starts.add(off);
                                    off += qcf
                                        ? glyphs[i].fold<int>(0, (n, g) => n + (g.$2.isEmpty ? 0 : g.$2.length + 1) + (g.$3.isEmpty ? 0 : g.$3.length + 1))
                                        : surah.ayat[i].length + ' ${mushafDigits(i + 1)} '.length;
                                  }
                                  _starts = starts;
                                  // the same size and spacing as the printed page on this screen
                                  final (pfs, prow) = Mushaf.fit(Mushaf.pageArea(context));
                                  final k = Settings.I.quranScale;
                                  final qfs = pfs * k, qrow = prow * k;
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      SurahFrame(surah.name, height: qrow * 0.86, gap: qrow * 0.07),
                                      Text(
                                        '${surah.meccan ? 'مكية' : 'مدنية'} · ${arabicDigits(surah.ayat.length)} آية · اضغط على أي آية',
                                        textAlign: TextAlign.center,
                                        style: SK.t(11.5, c: SK.text3),
                                      ),
                                      const SizedBox(height: 12),
                                      if (surah.n != 1 && surah.n != 9) SizedBox(height: qrow, child: Center(child: Basmala(size: qfs * 0.95))),
                                      if (!qcf)
                                        QuranSkeleton(lines: math.min(surah.ayat.length * 2, 14), row: qrow)
                                      else
                                        Text.rich(
                                          key: _para,
                                          TextSpan(
                                            children: [
                                              for (var i = 0; i < surah.ayat.length; i++) ...[
                                                if (mark == i + 1) const WidgetSpan(alignment: PlaceholderAlignment.middle, child: StopRibbon()),
                                                for (final (k, g) in glyphs[i].indexed) ...[
                                                  if (g.$2.isNotEmpty) ..._ayahWords(g.$2, Mushaf.family(g.$1), i + 1, first: k == 0, style: (selected == i + 1 || (cur != null && cur.$1 == surah.n && cur.$2 == i + 1))
                                                      ? TextStyle(backgroundColor: SK.lilac.withValues(alpha: 0.22), color: Colors.white)
                                                      : mark == i + 1
                                                      ? TextStyle(backgroundColor: SK.candle.withValues(alpha: 0.12))
                                                      : (Settings.I.ayahBookmarks.contains('${surah.n}:${i + 1}') ? TextStyle(color: SK.lilacSoft) : null)),
                                                  if (g.$3.isNotEmpty) TextSpan(text: '${g.$3} ', recognizer: _tapFor(i + 1), style: TextStyle(fontFamily: Mushaf.family(g.$1), color: mushafAccent())),
                                                ],
                                              ],
                                            ],
                                          ),
                                          textAlign: TextAlign.justify,
                                          textDirection: TextDirection.rtl,
                                          style: TextStyle(fontSize: qfs, height: qrow / qfs, color: SK.pearl),
                                        ),
                                      if (qcf)
                                        for (final x in _following) ...[
                                          SizedBox(height: qrow * 0.4),
                                          SurahFrame(x.name, height: qrow * 0.86, gap: qrow * 0.07),
                                          if (x.n != 9) SizedBox(height: qrow, child: Center(child: Basmala(size: qfs * 0.95))),
                                          Text.rich(
                                            TextSpan(children: [
                                              for (var a = 1; a <= x.ayat.length; a++)
                                                for (final g in Mushaf.ayah(x.n, a)) ...[
                                                  if (g.$2.isNotEmpty) TextSpan(text: '${g.$2} ', style: TextStyle(fontFamily: Mushaf.family(g.$1)), recognizer: _openFor(x.n, a)),
                                                  if (g.$3.isNotEmpty) TextSpan(text: '${g.$3} ', style: TextStyle(fontFamily: Mushaf.family(g.$1), color: mushafAccent()), recognizer: _openFor(x.n, a)),
                                                ],
                                            ]),
                                            textAlign: TextAlign.justify,
                                            textDirection: TextDirection.rtl,
                                            style: TextStyle(fontSize: qfs, height: qrow / qfs, color: SK.pearl),
                                          ),
                                        ],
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
                  BarIcon('type', tip: 'حجم الخط', onTap: () => showQuranSize(context, () => setState(() {}))),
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
                      child: AyahActionBar(
                        surah: surah,
                        a: selected!,
                        onPlay: () {
                          playerAway = false;
                          _play(selected! - 1);
                        },
                        onChanged: () => setState(() {}),
                        onClose: () => setState(() => selected = null),
                      ),
                    ),
                  dock(ReaderPlayerBar(label: 'استمع للسورة', onPlay: () => _play(0))),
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
  const MushafReader({super.key, this.page = 1, this.focus});
  final int page;
  /// The ayah to show selected when it opens (from a search hit, a bookmark, «كمّل»).
  final (int, int)? focus;
  @override
  State<MushafReader> createState() => _MushafReaderState();
}

class _MushafReaderState extends State<MushafReader> with _ChromeToggle {
  List<Surah> all = [];
  late final PageController pc = PageController(initialPage: widget.page - 1);
  int page = 1;
  (int, int)? selected;
  (int, int)? mark; // where you stopped, marked with the ribbon
  final _tap = <String, TapGestureRecognizer>{};

  @override
  void initState() {
    super.initState();
    page = widget.page;
    selected = widget.focus;
    Mushaf.load().then((_) => mounted ? setState(() {}) : null);
    for (final q in [page, page + 1, page - 1]) {
      if (q >= 1 && q <= 604) Mushaf.ensure(q);
    }
    Mushaf.changed.addListener(_fontsCame);
    _zoom.addListener(() {
      final z = _zoom.value.getMaxScaleOnAxis() > 1.01;
      if (z != zoomed) setState(() => zoomed = z);
    });
    Future.wait([Quran.load(), QuranMeta.load()]).then((v) => setState(() => all = v[0] as List<Surah>));
    ReadMark.load().then((m) => m != null && mounted ? setState(() => mark = (m.s, m.a)) : null);
    Recitation.I.addListener(_follow);
    SharedPreferences.getInstance().then(
      (sp) => setState(() {
        light = Settings.I.mushafLight;
        scale = Settings.I.quranScale;
      }),
    );
  }

  void _sizeSheet() => showQuranSize(context, () => setState(() => scale = Settings.I.quranScale));

  void _fontsCame() {
    if (mounted) setState(() {});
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
    Mushaf.changed.removeListener(_fontsCame);
    _zoom.dispose();
    Recitation.I.removeListener(_follow);
    Recitation.I.stop();
    for (final r in _tap.values) {
      r.dispose();
    }
    pc.dispose();
    super.dispose();
  }

  /// «وضع الحفظ»: ayat shown so far on these pages (the rest show the first letter of each word).
  final revealed = <(int, int)>{};

  TapGestureRecognizer _tapFor(int s, int a) => _tap.putIfAbsent(
        '$s:$a',
        () => TapGestureRecognizer()
          ..onTap = () => setState(() {
                if (Settings.I.hifz && !revealed.contains((s, a))) {
                  revealed.add((s, a));
                  return;
                }
                selected = selected == (s, a) ? null : (s, a);
              }),
      );

  void _play(int s, int a) {
    final surah = all[s - 1];
    Recitation.I.start([for (var k = a; k <= surah.ayat.length; k++) (s, k)], Settings.I.reciter);
  }


  /// Day mushaf (paper and ink) or the night one.
  bool light = false;

  static const _paper = Color(0xFFF7F0E1), _ink = Color(0xFF231629);

  Future<void> _toggle(String key, bool v, void Function(bool) set) async {
    HapticFeedback.selectionClick();
    setState(() => set(v));
    (await SharedPreferences.getInstance()).setBool(key, v);
  }

  Widget _page(int p) {
    final top = MediaQuery.paddingOf(context).top + 74;
    final bottom = (playerShown ? 190 : 44) + MediaQuery.paddingOf(context).bottom;
    // the printed page once its font is on the phone (and not in memorisation mode, which needs letters)
    if (Mushaf.pages.isNotEmpty && Mushaf.ready.contains(p)) {
      final page = Padding(
        padding: EdgeInsets.fromLTRB(10, top, 10, bottom),
        child: ListenableBuilder(
          listenable: Recitation.I,
          builder: (_, _) {
            final cur = Recitation.I.current;
            return MadinahPage(
              page: p,
              ink: light ? _ink : const Color(0xFFF2EDE4),
              accent: mushafAccent(light: light),
              names: [for (final s in all) s.name],
              mark: mark,
              scale: scale,
              hidden: (s, a) => Settings.I.hifz && !revealed.contains((s, a)),
              tapFor: _tapFor,
              styleFor: (s, a) {
                final on = (cur != null && cur.$1 == s && cur.$2 == a) || selected == (s, a);
                if (on) return TextStyle(backgroundColor: SK.lilac.withValues(alpha: light ? 0.30 : 0.22));
                if (Settings.I.ayahBookmarks.contains('$s:$a')) return TextStyle(color: light ? SK.lilacDeep : SK.lilacSoft);
                return null;
              },
            );
          },
        ),
      );
      // pinch to zoom in (the page stays put while zoomed; pinch back to turn pages again)
      if (scale > 1.02) return page;
      return InteractiveViewer(
        transformationController: p == this.page ? _zoom : null,
        minScale: 1,
        maxScale: 3,
        child: page,
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(16, top, 16, bottom),
      child: PagePending(page: p, ink: light ? _ink : const Color(0xFFF2EDE4)),
    );
  }

  final _zoom = TransformationController();
  bool zoomed = false;

  /// «حجم الخط» in the mushaf: 1 = the page as printed; up to 1.8 the words flow larger.
  double scale = 1;

  @override
  Widget build(BuildContext context) {
    final first = all.isEmpty || QuranMeta.pages.isEmpty ? null : QuranMeta.ayatOn(page, all).first;
    final sel = selected;
    return Scaffold(
      backgroundColor: SK.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: AnimatedContainer(duration: const Duration(milliseconds: 300), color: light ? _paper : const Color(0xFF140B20)),
          ),
          Positioned.fill(
            child: all.isEmpty || QuranMeta.pages.isEmpty
                ? Center(child: CircularProgressIndicator(color: SK.lilac))
                : NotificationListener<UserScrollNotification>(
                    onNotification: (n) => n.metrics.axis == Axis.vertical ? onScroll(n) : false,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => selected != null ? setState(() => selected = null) : toggleChrome(),
                      child: PageView.builder(
                        controller: pc,
                        allowImplicitScrolling: true, // the next page is laid out before you swipe to it
                        physics: zoomed ? const NeverScrollableScrollPhysics() : null,
                        itemCount: 604,
                        onPageChanged: (p) {
                          setState(() {
                            page = p + 1;
                            selected = null;
                          });
                          _zoom.value = Matrix4.identity();
                          for (final q in [p + 2, p + 3, p]) {
                            if (q >= 1 && q <= 604) Mushaf.ensure(q);
                          }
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
                actions: [
                  BarIcon('type', tip: 'حجم الخط', onTap: _sizeSheet),
                  BarIcon(light ? 'moon' : 'sun', tip: light ? 'مصحف ليلي' : 'مصحف نهاري', onTap: () => _toggle('mushaf.light', !light, (v) { light = v; Settings.I.mushafLight = v; Settings.I.save(); })),
                ],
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
                    child: AyahActionBar(
                      surah: all[sel.$1 - 1],
                      a: sel.$2,
                      onPlay: () {
                        playerAway = false;
                        _play(sel.$1, sel.$2);
                      },
                      onChanged: () => setState(() {}),
                      onClose: () => setState(() => selected = null),
                    ),
                  ),
                dock(
                  ReaderPlayerBar(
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

/// «حجم الخط» of the Qur'an: one size for the pages and the long scroll.
void showQuranSize(BuildContext context, VoidCallback changed) {
  HapticFeedback.selectionClick();
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final v = Settings.I.quranScale;
        return Sheet(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('حجم الخط', style: SK.t(18)),
            const SizedBox(height: 4),
            Text(v <= 1.02 ? 'زي المصحف المطبوع بالظبط، في الصفحات وفي السورة كلها' : 'أكبر من المطبوع: الصفحة بتتمرّر لتحت جوه نفسها، ويمين وشمال لسه بيقلّب', style: SK.t(12, c: SK.text3, h: 1.5)),
            Row(children: [
              Text('أ', style: SK.t(13, c: SK.text3)),
              Expanded(
                child: Slider(
                  value: v,
                  min: 1,
                  max: 1.8,
                  divisions: 8,
                  activeColor: SK.lilac,
                  onChanged: (x) {
                    Settings.I.quranScale = x;
                    set(() {});
                    changed();
                  },
                  onChangeEnd: (_) => Settings.I.save(),
                ),
              ),
              Text('أ', style: SK.t(22, c: SK.text3)),
            ]),
          ]),
        );
      },
    ),
  );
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
        child: Row(
          children: [
            Text(label, style: SK.t(15.5)),
            const Spacer(),
            if (on) const Ico('check', size: 17, color: SK.candle),
          ],
        ),
      ),
    );
    return Sheet(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Ico('moon', size: 18, color: SK.candle),
              const SizedBox(width: 8),
              Text('مؤقّت النوم', style: SK.t(20, w: FontWeight.w300)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
            child: Text('الصوت بيوطى بالراحة لحد ما يقف', style: SK.t(12.5, c: SK.text3)),
          ),
          for (final m in [15, 30, 45, 60]) opt('${arabicDigits(m)} دقيقة', () => r.setSleep(Duration(minutes: m))),
          opt('لحد آخر السورة', () => r.setSleep(null, endOfSurah: true), on: r.sleepEndOfSurah),
          if (r.sleepOn) opt('إلغاء المؤقّت', () => r.setSleep(null)),
        ],
      ),
    );
  },
);

// ---------- the printed Madinah page (KFGQPC page fonts, 15 lines) ----------

/// One mushaf page exactly as printed: 15 lines, each word in the page's own font. One text size
/// for the page (the widest line meets the width, the 15 lines fill the height); short lines centred.
class MadinahPage extends StatelessWidget {
  const MadinahPage({super.key, required this.page, required this.ink, required this.accent, required this.names, this.mark, required this.styleFor, required this.tapFor, this.scale = 1, this.hidden});
  /// «وضع الحفظ»: ayat still hidden show their first word, the rest faint, until tapped.
  final bool Function(int s, int a)? hidden;
  final int page;
  /// 1: the page as printed, fitted to the screen. Larger: the page's words flow at that size
  /// (same hand, same order) and the page scrolls down; left and right still turn pages.
  final double scale;
  final Color ink, accent;
  final List<String> names; // surah names, 1-based through index - 1
  final (int, int)? mark;
  final TextStyle? Function(int s, int a) styleFor;
  final GestureRecognizer Function(int s, int a) tapFor;

  /// An ayah's words on this line; in memorisation mode only its first word reads, the rest is faint.
  List<InlineSpan> _words(MushafGroup g, TextStyle? st) {
    final r = tapFor(g.s, g.a);
    if (hidden?.call(g.s, g.a) != true) return [TextSpan(text: g.words, recognizer: r, style: st)];
    final faint = (st ?? const TextStyle()).copyWith(color: ink.withValues(alpha: 0.12));
    if (!Mushaf.startsAyah(page, g)) return [TextSpan(text: g.words, recognizer: r, style: faint)];
    final i = g.words.indexOf(' ');
    if (i < 0) return [TextSpan(text: g.words, recognizer: r, style: st)];
    return [TextSpan(text: g.words.substring(0, i), recognizer: r, style: st), TextSpan(text: g.words.substring(i), recognizer: r, style: faint)];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final lines = Mushaf.pages[page - 1];
        final extras = Mushaf.extras(page);
        final rows = page <= 2 ? 8 : 15;
        final fam = Mushaf.family(page);
        // Like the print: every full line runs exactly edge to edge, the short ones (a surah's end)
        // sit centred, and nothing ever passes the edge. Each line is measured in this page's font.
        final (_, fitRow) = Mushaf.fit(Size(c.maxWidth, c.maxHeight));
        final rowH = page <= 2 ? math.min(c.maxHeight / rows, fitRow * 1.15) : fitRow;
        final w = c.maxWidth * 0.995;
        String plain(MushafLine l) {
          final b = StringBuffer();
          for (final g in l.groups) {
            if (g.words.isNotEmpty) {
              if (b.isNotEmpty) b.write(' ');
              b.write(g.words);
            }
            if (g.end.isNotEmpty) b.write(' ${g.end}');
          }
          return b.toString();
        }

        final at40 = <int, double>{};
        var widest = 1.0;
        for (final l in lines) {
          final tp = TextPainter(text: TextSpan(text: plain(l), style: TextStyle(fontFamily: fam, fontSize: 40)), textDirection: TextDirection.rtl, maxLines: 1)..layout();
          at40[l.n] = tp.width;
          if (tp.width > widest) widest = tp.width;
        }
        final fs = 40.0 * math.min(w / widest, rowH * 1.02 / 72);
        double sizeOf(MushafLine l) {
          final lw = at40[l.n] ?? widest;
          if (page > 2 && lw >= widest * 0.86) return math.min(40.0 * w / lw, fs * 1.12); // a full line: edge to edge
          return fs;
        }

        Widget line(MushafLine l) {
          final spans = <InlineSpan>[];
          for (final g in l.groups) {
            if (mark == (g.s, g.a) && (g.words.isNotEmpty)) spans.add(const WidgetSpan(alignment: PlaceholderAlignment.middle, child: StopRibbon()));
            final st = styleFor(g.s, g.a);
            if (g.words.isNotEmpty) {
              if (spans.isNotEmpty) spans.add(const TextSpan(text: ' '));
              spans.addAll(_words(g, st));
            }
            if (g.end.isNotEmpty) {
              spans.add(TextSpan(text: ' ${g.end}', recognizer: tapFor(g.s, g.a), style: (st ?? const TextStyle()).copyWith(color: accent)));
            }
          }
          // scaleDown: a guard so a line can never be cut, whatever the phone's text rendering
          return FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(TextSpan(children: spans), maxLines: 1, softWrap: false, textAlign: TextAlign.center, textDirection: TextDirection.rtl, style: TextStyle(fontFamily: fam, fontFamilyFallback: const [SK.ui], fontSize: sizeOf(l), color: ink, height: 1.0)),
          );
        }

        if (scale > 1.02) {
          final big = fs * scale;
          final blocks = <Widget>[];
          var spans = <InlineSpan>[];
          void flush() {
            if (spans.isEmpty) return;
            blocks.add(Text.rich(TextSpan(children: spans), textAlign: TextAlign.justify, textDirection: TextDirection.rtl, style: TextStyle(fontFamily: fam, fontSize: big, color: ink, height: rowH / fs)));
            spans = [];
          }

          for (var n = 1; n <= rows; n++) {
            final ex = extras[n];
            if (ex != null) {
              flush();
              blocks.add(ex.$1 == 'frame'
                  ? SurahFrame(names[ex.$2 - 1], ink: ink, accent: accent, height: rowH * scale * 0.86, gap: rowH * scale * 0.07)
                  : SizedBox(height: rowH * scale, child: Center(child: Basmala(size: fs * scale * 0.95, color: ink))));
              continue;
            }
            final l = lines.where((x) => x.n == n).firstOrNull;
            if (l == null) continue;
            for (final g in l.groups) {
              if (mark == (g.s, g.a) && g.words.isNotEmpty) spans.add(const WidgetSpan(alignment: PlaceholderAlignment.middle, child: StopRibbon()));
              final st = styleFor(g.s, g.a);
              if (g.words.isNotEmpty) spans..addAll(_words(g, st))..add(const TextSpan(text: ' '));
              if (g.end.isNotEmpty) spans.add(TextSpan(text: '${g.end} ', recognizer: tapFor(g.s, g.a), style: (st ?? const TextStyle()).copyWith(color: accent)));
            }
          }
          flush();
          return SingleChildScrollView(padding: const EdgeInsets.only(bottom: 40), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: blocks));
        }

        final byN = {for (final l in lines) l.n: l};
        final children = <Widget>[
          for (var n = 1; n <= rows; n++)
            if (byN[n] != null)
              SizedBox(height: rowH, child: Center(child: line(byN[n]!)))
            else if (extras[n] != null)
              SizedBox(
                height: rowH,
                child: extras[n]!.$1 == 'frame'
                    ? SurahFrame(names[extras[n]!.$2 - 1], ink: ink, accent: accent, height: rowH * 0.86, gap: rowH * 0.07)
                    : Center(child: Basmala(size: fs * 0.95, color: ink)),
              )
            else if (page > 2)
              SizedBox(height: rowH),
        ];
        return Column(mainAxisAlignment: MainAxisAlignment.center, children: children);
      });
}

/// The basmala over each surah, in the printed hand (al-Fatiha's page font, which ships with the app).
class Basmala extends StatelessWidget {
  const Basmala({super.key, required this.size, this.color = SK.pearl});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Mushaf.changed,
        builder: (_, _, _) => Mushaf.ready.contains(1) && Mushaf.pages.isNotEmpty
            ? Text(Mushaf.basmala, textDirection: TextDirection.rtl, style: TextStyle(fontFamily: Mushaf.family(1), fontSize: size, height: 1.2, color: color))
            : SizedBox(height: size * 1.2),
      );
}

/// Lines drawn faint while the printed text comes (a second or two the first time).
class QuranSkeleton extends StatelessWidget {
  const QuranSkeleton({super.key, required this.lines, required this.row, this.ink = SK.pearl, this.last = 0.55});
  final int lines;
  final double row, last;
  final Color ink;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < lines; i++)
          SizedBox(
            height: row,
            child: Center(
              child: FractionallySizedBox(
                widthFactor: i == lines - 1 ? last : 1,
                child: Container(height: row * 0.22, decoration: BoxDecoration(color: ink.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(99))),
              ),
            ),
          ),
      ]);
}

/// A page whose font isn't on the phone yet: its lines drawn faint while it comes; offline, a word
/// on why (once is enough: after that it opens without internet).
class PagePending extends StatefulWidget {
  const PagePending({super.key, required this.page, required this.ink});
  final int page;
  final Color ink;
  @override
  State<PagePending> createState() => _PagePendingState();
}

class _PagePendingState extends State<PagePending> {
  bool offline = false;

  @override
  void initState() {
    super.initState();
    _try();
  }

  Future<void> _try() async {
    if (offline) setState(() => offline = false);
    final ok = await Mushaf.ensure(widget.page);
    if (!ok && mounted) setState(() => offline = true);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) => Stack(children: [
          QuranSkeleton(lines: 15, row: c.maxHeight / 15, ink: widget.ink),
          if (offline)
            Center(
              child: Glass(
                radius: 22,
                padding: const EdgeInsets.all(18),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('الصفحة دي محتاجة نت أول مرة بس', style: SK.t(15)),
                  const SizedBox(height: 4),
                  Text('بعد كده بتفتح من غير نت على طول', style: SK.t(12, c: SK.text3)),
                  const SizedBox(height: 12),
                  SizedBox(width: 160, child: GlassPill(label: 'جرّب تاني', height: 44, onTap: _try)),
                ]),
              ),
            ),
        ]),
      );
}
