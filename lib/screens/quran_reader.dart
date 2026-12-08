import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:audioplayers/audioplayers.dart';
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
import 'features.dart';
import 'settings_screen.dart';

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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${surah.name} · الآية ${arabicDigits(a)}', style: SK.t(13, c: SK.candle)),
                const SizedBox(height: 6),
                QuranAyah(surah.n, a, fallback: surah.ayat[a - 1], size: 22, accent: mushafAccent()),
                for (final (title, source, body) in parts) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        title,
                        style: SK.t(15, w: FontWeight.w500, c: SK.lilacSoft),
                      ),
                      const Spacer(),
                      Text(source, style: SK.t(10.5, c: SK.text3)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    body!,
                    style: TextStyle(fontFamily: SK.dhikr, fontFamilyFallback: const [SK.naskh], fontSize: 16.5, height: 1.9, color: SK.pearl),
                  ),
                ],
                const SizedBox(height: 14),
                Text('المصادر من الموسوعة القرآنية (quranpedia.net)', style: SK.t(10.5, c: SK.text3)),
              ],
            ),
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
            item('bookmark', StopPin.isAt(surah.n, a) ? 'شيل علامة وقفتي' : 'علّم وقفتي هنا', () async {
              StopPin.isAt(surah.n, a) ? await StopPin.clear() : await StopPin.set(surah.n, a);
              onChanged();
            }),
            item('heart', st.ayahBookmarks.contains(key) ? 'شيل من المفضلة' : 'أضف للمفضلة', () {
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
  const ReaderPlayerBar({super.key, required this.onPlay, required this.label, this.surah, this.all = const [], this.light = false});
  final bool light;
  final VoidCallback onPlay;
  final String label;
  final Surah? surah;
  final List<Surah> all;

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
        final activeSurah = c?.$1 ?? r.whole;
        final downloadSurah = activeSurah != null && activeSurah <= all.length ? all[activeSurah - 1] : surah;
        final progress = r.playing && r.queue.length > 1 ? (r.index + 1) / r.queue.length : 0.0;
        final sp = r.speed == r.speed.roundToDouble() ? '${r.speed.toInt()}' : '${r.speed}';
        final ink = light ? const Color(0xFF362619) : SK.pearl;
        final secondary = light ? const Color(0xFF665247) : SK.text2;
        final muted = light ? const Color(0xFF736259) : SK.text3;
        final accent = light ? const Color(0xFF804E27) : SK.candle;
        final trim = light ? const Color(0xFF6B5042) : SK.lilac;
        final subtle = light ? const Color(0xFF6B5042) : Colors.white;
        Widget ctl(String icon, String tip, VoidCallback? onTap, {Color? color, double size = 22}) => IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Ico(icon, size: size, color: onTap == null ? muted.withValues(alpha: 0.4) : (color ?? ink)),
        );
        return Container(
          padding: EdgeInsets.fromLTRB(12, 26, 12, 10 + bottom),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: light
              ? const [Color(0x00F7F0E1), Color(0xF0F7F0E1), Color(0xFFF7F0E1)]
              : const [Color(0x00140B22), Color(0xF0140B22), Color(0xFF140B22)], stops: const [0, 0.35, 1]),
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: light ? const [Color(0xFFFFF8EA), Color(0xFFEFE1CA)] : const [Color(0xFF2A1A44), Color(0xFF1C1030)]),
              border: Border.all(color: trim.withValues(alpha: 0.18)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: light ? 0.14 : 0.5), blurRadius: 30, offset: const Offset(0, 12))],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!r.playing && r.lastListening != null &&
                    all.any((chapter) => chapter.n == r.lastListening!.$2))
                  TextButton(
                    onPressed: () {
                      final chapter = all.firstWhere((chapter) => chapter.n == r.lastListening!.$2);
                      r.resumeListening(chapter.ayat.length);
                    },
                    child: Text('كمّل الاستماع', style: SK.t(13, c: light ? accent : SK.lilac)),
                  ),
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
                                style: SK.t(14, w: FontWeight.w500, c: ink),
                              ),
                              Text(
                                r.whole != null
                                    ? 'السورة كاملة · متصلة'
                                    : (c == null ? '$label${style == null ? '' : ' · $style'}' : 'من الآية ${arabicDigits(c.$2)} · ${arabicDigits(r.index + 1)} من ${arabicDigits(r.queue.length)}'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SK.t(11.5, c: c == null && r.whole == null ? muted : accent),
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
                              color: r.sleepOn ? accent.withValues(alpha: 0.16) : null,
                              border: Border.all(color: r.sleepOn ? accent.withValues(alpha: 0.5) : subtle.withValues(alpha: 0.14)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Ico('moon', size: 14, color: r.sleepOn ? accent : secondary),
                                if (r.sleepOn) ...[const SizedBox(width: 4), Text(r.sleepMinutes != null ? '${arabicDigits(r.sleepMinutes!)}د' : 'آخر السورة', style: SK.t(11.5, c: accent))],
                              ],
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: subtle.withValues(alpha: 0.14)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('القارئ', style: SK.t(11.5, c: secondary)),
                              const SizedBox(width: 4),
                              Ico('headphones', size: 14, color: trim),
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
                      if (downloadSurah != null)
                        _RecitationDownload(key: ValueKey((rec.id, downloadSurah.n)), reciter: rec, surah: downloadSurah, light: light),
                      GestureDetector(
                        onTap: r.cycleSpeed,
                        child: Container(
                          width: 44,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: r.speed == 1 ? subtle.withValues(alpha: 0.06) : accent.withValues(alpha: 0.16),
                            border: Border.all(color: r.speed == 1 ? subtle.withValues(alpha: 0.12) : accent.withValues(alpha: 0.5)),
                          ),
                          child: Text(
                            '$sp×',
                            textDirection: TextDirection.ltr,
                            style: SK.t(12.5, w: FontWeight.w500, c: r.speed == 1 ? secondary : accent),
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
                            gradient: RadialGradient(
                              center: const Alignment(-0.3, -0.4),
                              colors: light ? const [Color(0xFFFFFAF0), Color(0xFFE8D3AF), Color(0xFFD8BD95)] : [Colors.white.withValues(alpha: 0.38), SK.lilac.withValues(alpha: 0.30), SK.lilacDeep.withValues(alpha: 0.30)],
                              stops: const [0, 0.55, 1],
                            ),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.2),
                            boxShadow: [
                              BoxShadow(
                                color: trim.withValues(alpha: light ? 0.16 : (r.playing ? 0.55 : 0.3)),
                                blurRadius: r.playing ? 26 : 16,
                                spreadRadius: r.playing ? 2 : 0,
                              ),
                            ],
                          ),
                          child: Center(child: Ico(r.playing ? 'pause' : 'play', size: 24, color: ink)),
                        ),
                      ),
                      ctl('fwd', 'الآية اللي بعدها', r.playing ? () => r.skip(1) : null),
                      ctl('loop', 'كرر الآية', r.toggleRepeat, color: r.repeatAyah ? accent : muted, size: 20),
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

class _RecitationDownload extends StatefulWidget {
  const _RecitationDownload({super.key, required this.reciter, required this.surah, this.light = false});
  final bool light;
  final Reciter reciter;
  final Surah surah;

  @override
  State<_RecitationDownload> createState() => _RecitationDownloadState();
}

class _RecitationDownloadState extends State<_RecitationDownload> {
  bool _saved = false;
  double? _progress;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final saved = await Recitation.isDownloaded(widget.reciter.id, widget.surah.n, widget.surah.ayat.length);
      if (mounted) setState(() => _saved = saved);
    } catch (_) {}
  }

  Future<void> _save() async {
    setState(() => _progress = 0);
    var saved = false;
    try {
      saved = await Recitation.downloadSurah(widget.reciter.id, widget.surah.n, widget.surah.ayat.length, (value) {
        if (mounted && (value - (_progress ?? 0) >= .02 || value == 1)) {
          setState(() => _progress = value);
        }
      });
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _progress = null;
      _saved = saved;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(saved ? 'تلاوة ${widget.surah.name} متاحة من غير إنترنت' : 'التنزيل ماكملش. تقدر تحاول تاني.'),
    ));
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: _saved ? 'متاحة من غير إنترنت' : 'نزّل تلاوة ${widget.surah.name}',
    onPressed: _saved || _progress != null ? null : _save,
    icon: _progress == null
        ? Ico(_saved ? 'check' : 'download', size: 19, color: widget.light ? const Color(0xFF704C35) : (_saved ? SK.candle : SK.lilacSoft))
        : SizedBox.square(dimension: 17, child: CircularProgressIndicator(strokeWidth: 2, value: _progress)),
  );
}

/// Reciter picker built for a growing list: search, murattal/mujawwad filter, monograms,
/// and switching reciter mid-recitation continues from the same ayah.
Future<void> pickReciter(BuildContext context) async {
  final preview = AudioPlayer();
  String? sample;
  Timer? previewTimer;
  Future<void> Function()? resume;
  try {
    await showModalBottomSheet(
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
        final selected = list.indexWhere((r) => r.id == Settings.I.reciter);
        if (selected > 0) list.insert(0, list.removeAt(selected));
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
                      Text('${arabicDigits(reciters.length)} ${reciters.length <= 10 ? 'قرّاء' : 'قارئًا'}', style: SK.t(12, c: SK.text3)),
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
                              child: Text(
                                filters[i],
                                style: SK.t(13, w: f == i ? FontWeight.w600 : FontWeight.w400, c: f == i ? SK.pearl : SK.text2),
                              ),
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
                            if (rc.playing && rc.reciterId != r.id) {
                              final whole = rc.whole;
                              rc.start(
                                whole == null ? rc.queue : [(whole, 1)],
                                r.id,
                                from: whole == null ? rc.index : 0,
                                continuous: whole != null,
                              );
                            }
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
                                      Text(
                                        [
                                          if (st != null) st,
                                          r.surahOnly ? 'من أول السورة فقط' : 'تشغيل من الآية المحددة',
                                          if (r.missing.isNotEmpty) 'بعض السور بصوت قارئ بديل',
                                        ].join(' · '),
                                        style: SK.t(12, c: SK.text3),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: sample == r.id ? 'وقّف المعاينة' : 'اسمع عيّنة',
                                  icon: Ico(sample == r.id ? 'stop' : 'play', size: 16, color: SK.lilac),
                                  onPressed: () async {
                                    previewTimer?.cancel();
                                    final stop = sample == r.id;
                                    set(() => sample = stop ? null : r.id);
                                    try {
                                      resume ??= Recitation.I.pauseForPreview();
                                      await preview.stop();
                                      if (!ctx.mounted || sample != r.id) return;
                                      final url = await reciterPreviewUrl(r);
                                      if (!ctx.mounted || sample != r.id) return;
                                      await preview.play(UrlSource(url));
                                      if (!ctx.mounted || sample != r.id) return;
                                      previewTimer = Timer(const Duration(seconds: 12), () {
                                        preview.stop();
                                        if (ctx.mounted) set(() => sample = null);
                                      });
                                    } catch (_) {
                                      if (ctx.mounted) set(() => sample = null);
                                    }
                                  },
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
  } finally {
    previewTimer?.cancel();
    await preview.dispose();
    await resume?.call();
  }
}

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
              act('play', reciterById(st.reciter).surahOnly ? 'استمع للسورة' : 'استمع', onPlay),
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

  Widget dock(Widget player, {bool light = false}) => ListenableBuilder(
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
                    tint: light ? const Color(0xFFF0E2CA) : const Color(0xCC1A0F2A),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Ico('headphones', size: 13, color: light ? const Color(0xFF654939) : SK.lilacSoft),
                        const SizedBox(width: 6),
                        Text('المشغّل', style: SK.t(11.5, c: light ? const Color(0xFF654939) : SK.lilacSoft)),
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
                        tint: light ? const Color(0xFFF0E2CA) : const Color(0xCC1A0F2A),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                        child: RotatedBox(quarterTurns: 3, child: Ico('fwd', size: 13, color: light ? const Color(0xFF654939) : SK.lilacSoft)),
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
  late PageController pc = PageController(initialPage: widget.page - 1);

  /// Pages flow up and down in one stream (like scrolling) instead of turning sideways.
  bool vertical = Settings.I.mushafVertical;
  int page = 1;

  /// The page on screen, for the top bar only: turning a page never rebuilds the whole reader.
  late final _onPage = ValueNotifier(widget.page);

  /// The ayah being recited: each page listens to this alone, not to every tick of the player.
  final _cur = ValueNotifier<(int, int)?>(null);
  Timer? _settle;
  (int, int)? selected;
  (int, int)? mark; // where you stopped, marked with the ribbon
  final _tap = <String, TapGestureRecognizer>{};

  @override
  void initState() {
    super.initState();
    page = widget.page;
    selected = widget.focus;
    Mushaf.load().then((_) => mounted ? setState(() {}) : null);
    for (final q in [page, page + 1, page - 1, page + 2]) {
      if (q >= 1 && q <= 604) Mushaf.ensure(q);
    }
    _cur.value = Recitation.I.current;
    Future.wait([Quran.load(), QuranMeta.load()]).then((v) => setState(() => all = v[0] as List<Surah>));
    // the ribbon sits at the stop you set by hand, else where you last read
    Future.wait([StopPin.load(), ReadMark.load()]).then((v) {
      final m = v[0] ?? v[1];
      if (m != null && mounted) setState(() => mark = (m.s, m.a));
    });
    StopPin.notifier.addListener(_onPin);
    Recitation.I.addListener(_follow);
    SharedPreferences.getInstance().then(
      (sp) => setState(() {
        light = Settings.I.mushafLight;
        scale = Settings.I.quranScale;
      }),
    );
  }

  /// The stop set or taken off from the ayah menu: move the ribbon there (or back to where you read).
  void _onPin() {
    final m = StopPin.notifier.value ?? ReadMark.notifier.value;
    if (mounted) setState(() => mark = m == null ? null : (m.s, m.a));
  }

  void _sizeSheet() => showQuranSize(context, () => setState(() => scale = Settings.I.quranScale));

  /// Each page keeps its own pinch zoom, so a page is never rebuilt just to hand it the controller.
  final _zooms = <int, TransformationController>{};
  TransformationController _zoomFor(int p) => _zooms.putIfAbsent(p, () {
    final z = TransformationController();
    z.addListener(() {
      if (p != page) return;
      final on = z.value.getMaxScaleOnAxis() > 1.01;
      if (on != zoomed) setState(() => zoomed = on);
    });
    return z;
  });

  /// A page has turned (the swipe may still be gliding): only what the eye needs now. The saving,
  /// the fonts ahead and the khatma wait until the page has settled, so the glide stays smooth.
  void _turned(int p) {
    final was = page;
    page = p + 1;
    _onPage.value = page;
    if (selected != null) setState(() => selected = null);
    _zooms[was]?.value = Matrix4.identity();
    if (zoomed) setState(() => zoomed = false);
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      final at = page;
      for (final q in [at + 1, at - 1, at + 2, at - 2, at + 3]) {
        if (q >= 1 && q <= 604) Mushaf.ensure(q);
      }
      _zooms.removeWhere((k, z) {
        if ((k - at).abs() <= 3) return false;
        z.dispose();
        return true;
      });
      _remember();
      if (at == 604) maybeCelebrateKhatma(context);
    });
  }

  /// Where you are: the last page and the reading stop (the khatma counts from it).
  void _remember() {
    final at = page;
    SharedPreferences.getInstance().then((sp) => sp.setInt('mushaf.last', at));
    if (all.isNotEmpty) {
      final first = QuranMeta.ayatOn(at, all).first;
      Settings.I.markQuranReading();
      ReadMark.save(first.$1, first.$2);
    }
  }

  /// Turn the page by itself when the recitation reaches the next page.
  void _follow() {
    final c = Recitation.I.current;
    if (_cur.value != c) _cur.value = c;
    if (c == null || QuranMeta.pages.isEmpty || !pc.hasClients) return;
    final p = QuranMeta.pageOf(c.$1, c.$2);
    if (p != page) pc.animateToPage(p - 1, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    // closed right after a page turn: still remember the page
    if (_settle?.isActive ?? false) _remember();
    _settle?.cancel();
    for (final z in _zooms.values) {
      z.dispose();
    }
    _onPage.dispose();
    _cur.dispose();
    Recitation.I.removeListener(_follow);
    StopPin.notifier.removeListener(_onPin);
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
    _playSelection([for (var k = a; k <= surah.ayat.length; k++) (s, k)]);
  }

  void _playSelection(List<(int, int)> ayat, {bool continuous = false}) {
    final reciter = reciterById(Settings.I.reciter);
    if (reciter.surahOnly) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('التسجيل ده بيبدأ من أول السورة. اختار تسجيلًا يدعم تشغيل الآيات عشان تبدأ من اختيارك.')));
    }
    Recitation.I.start(ayat, reciter.id, continuous: continuous);
  }

  /// Day mushaf (paper and ink) or the night one.
  bool light = false;

  static const _paper = Color(0xFFF7F0E1), _ink = Color(0xFF231629);

  Future<void> _toggle(String key, bool v, void Function(bool) set) async {
    HapticFeedback.selectionClick();
    setState(() => set(v));
    (await SharedPreferences.getInstance()).setBool(key, v);
  }

  /// Sideways pages ⇄ one stream up and down, staying on the same page.
  void _flow() {
    HapticFeedback.selectionClick();
    final old = pc;
    setState(() {
      vertical = !vertical;
      pc = PageController(initialPage: page - 1);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    Settings.I.mushafVertical = vertical;
    Settings.I.save();
    final msg = !vertical
        ? 'رجعنا للتقليب يمين وشمال'
        : scale > 1.02
        ? 'الصفحات بتتمرّر لتحت ورا بعض، بحجم المصحف المطبوع (للخط الأكبر ارجع للتقليب يمين وشمال)'
        : 'الصفحات بتتمرّر لتحت ورا بعض';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(duration: const Duration(seconds: 3), backgroundColor: SK.plum, content: Text(msg, style: SK.t(13))));
  }

  Widget _page(int p) {
    // sideways: each page sits between the bars; up and down: pages follow each other closely,
    // a page number between them (the bars slide away as you scroll)
    final top = MediaQuery.paddingOf(context).top + 74;
    final bottom = (vertical ? 90 : (playerShown ? 190 : 44)) + MediaQuery.paddingOf(context).bottom;
    // the printed page once its font is on the phone; a page still waiting for its font listens for
    // it by itself, so a font arriving never rebuilds the pages already on screen
    if (!(Mushaf.pages.isNotEmpty && Mushaf.ready.contains(p))) {
      return ValueListenableBuilder(
        valueListenable: Mushaf.changed,
        builder: (_, _, _) => Mushaf.pages.isNotEmpty && Mushaf.ready.contains(p)
            ? _printed(p, top, bottom)
            : Padding(
                padding: EdgeInsets.fromLTRB(16, top, 16, bottom),
                child: PagePending(page: p, ink: light ? _ink : const Color(0xFFF2EDE4)),
              ),
      );
    }
    return _printed(p, top, bottom);
  }

  Widget _printed(int p, double top, double bottom) {
    {
      // like the printed page: the surah and the juz above, the page number and the hizb below
      final ink = light ? _ink : const Color(0xFFF2EDE4);
      final acc = mushafAccent(light: light);
      final first = all.isEmpty || QuranMeta.pages.isEmpty ? null : QuranMeta.ayatOn(p, all).first;
      final head = first == null
          ? const SizedBox(height: 22)
          : SizedBox(
              height: 22,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(children: [
                  Text(all[first.$1 - 1].name, style: SK.t(12.5, c: acc)),
                  const Spacer(),
                  Text('الجزء ${arabicDigits(QuranMeta.juzOf(first.$1, first.$2))}', style: SK.t(12.5, c: acc)),
                ]),
              ),
            );
      final q = first == null ? 0 : QuranMeta.quarterOf(first.$1, first.$2);
      final hizb = first == null ? '' : '${const ['', '¼ ', '½ ', '¾ '][q]}الحزب ${arabicDigits(QuranMeta.hizbOf(first.$1, first.$2))}';
      final foot = SizedBox(
        height: 28,
        child: Row(children: [
          Expanded(child: Container(height: 0.6, margin: const EdgeInsetsDirectional.only(start: 14, end: 10), color: ink.withValues(alpha: 0.14))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: acc.withValues(alpha: 0.55), width: 0.8)),
            child: Text(arabicDigits(p), style: SK.t(12.5, c: acc)),
          ),
          const SizedBox(width: 8),
          Text(hizb, style: SK.t(11.5, c: ink.withValues(alpha: 0.5))),
          Expanded(child: Container(height: 0.6, margin: const EdgeInsetsDirectional.only(start: 10, end: 14), color: ink.withValues(alpha: 0.14))),
        ]),
      );
      final page = Padding(
        padding: EdgeInsets.fromLTRB(10, top - 8, 10, bottom - (vertical ? 60 : 0)),
        child: Column(children: [head, Expanded(child: ValueListenableBuilder(
          valueListenable: _cur,
          builder: (_, cur, _) {
            return MadinahPage(
              page: p,
              ink: light ? _ink : const Color(0xFFF2EDE4),
              accent: mushafAccent(light: light),
              names: [for (final s in all) s.name],
              mark: mark,
              // up-and-down pages keep the printed size: a bigger font scrolls inside the page, which would fight the stream
              scale: vertical ? 1 : scale,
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
        )), foot]),
      );
      // pinch to zoom in (the page stays put while zoomed; pinch back to turn pages again)
      if (scale > 1.02 && !vertical) return page;
      return InteractiveViewer(transformationController: _zoomFor(p), minScale: 1, maxScale: 3, child: page);
    }
  }

  bool zoomed = false;

  /// «حجم الخط» in the mushaf: 1 = the page as printed; up to 1.8 the words flow larger.
  double scale = 1;

  @override
  Widget build(BuildContext context) {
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
                        key: ValueKey(vertical),
                        controller: pc,
                        scrollDirection: vertical ? Axis.vertical : Axis.horizontal,
                        // up and down it glides freely, page after page; sideways it turns one page at a time
                        pageSnapping: !vertical,
                        allowImplicitScrolling: true, // the next page is laid out before you swipe to it
                        physics: zoomed ? const NeverScrollableScrollPhysics() : null,
                        itemCount: 604,
                        onPageChanged: _turned,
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
              child: ValueListenableBuilder(
                valueListenable: _onPage,
                builder: (_, page, _) {
                  final first = all.isEmpty || QuranMeta.pages.isEmpty ? null : QuranMeta.ayatOn(page, all).first;
                  return ReaderTopBar(
                    title: first == null ? '' : 'سورة ${all[first.$1 - 1].name}',
                    subtitle: first == null
                        ? ''
                        : 'الجزء ${arabicDigits(QuranMeta.juzOf(first.$1, first.$2))} · الحزب ${arabicDigits(QuranMeta.hizbOf(first.$1, first.$2))} · صفحة ${arabicDigits(page)}',
                    actions: [
                      BarIcon('gear', tip: 'إعدادات القراءة', onTap: () async {
                        await Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => CustomizeSettings(section: CustomizeSection.quran, mushafPage: page),
                        ));
                        if (mounted) setState(() => light = Settings.I.mushafLight);
                      }),
                      BarIcon('type', tip: 'حجم الخط', onTap: _sizeSheet),
                      BarIcon(
                        vertical ? 'book' : 'scroll',
                        tip: vertical ? 'تقليب يمين وشمال' : 'تمرير لتحت',
                        onTap: _flow,
                      ),
                      BarIcon(
                        light ? 'moon' : 'sun',
                        tip: light ? 'مصحف ليلي' : 'مصحف نهاري',
                        onTap: () => _toggle('mushaf.light', !light, (v) {
                          light = v;
                          Settings.I.mushafLight = v;
                          Settings.I.save();
                        }),
                      ),
                    ],
                  );
                },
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
                    light: light,
                    all: all,
                    surah: all.isEmpty ? null : all[QuranMeta.ayatOn(page, all).first.$1 - 1],
                    label: Settings.I.wholeSurah || reciterById(Settings.I.reciter).surahOnly ? 'استمع للسورة' : 'استمع للصفحة',
                    onPlay: () {
                      if (all.isEmpty) return;
                      _playSelection(QuranMeta.ayatOn(page, all), continuous: Settings.I.wholeSurah);
                    },
                  ),
                  light: light,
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('حجم الخط', style: SK.t(18)),
              const SizedBox(height: 4),
              Text(v <= 1.02 ? 'زي المصحف المطبوع بالظبط، في الصفحات وفي السورة كلها' : 'أكبر من المطبوع: الصفحة بتتمرّر لتحت جوه نفسها، ويمين وشمال لسه بيقلّب', style: SK.t(12, c: SK.text3, h: 1.5)),
              Row(
                children: [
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
                ],
              ),
            ],
          ),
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
            child: Text('الصوت بيوطّي بالراحة لحد ما يقف', style: SK.t(12.5, c: SK.text3)),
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
  const MadinahPage({
    super.key,
    required this.page,
    required this.ink,
    required this.accent,
    required this.names,
    this.mark,
    required this.styleFor,
    required this.tapFor,
    this.scale = 1,
    this.hidden,
  });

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

  static final _measured = <int, (Map<int, double>, double)>{};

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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final lines = Mushaf.pages[page - 1];
      final extras = Mushaf.extras(page);
      final rows = page <= 2 ? 8 : 15;
      final fam = Mushaf.family(page);
      // Like the print: every full line runs exactly edge to edge, the short ones (a surah's end)
      // sit centred, and nothing ever passes the edge. Each line is measured in this page's font.
      final (_, fitRow) = Mushaf.fit(Size(c.maxWidth, c.maxHeight));
      final rowH = page <= 2 ? math.min(c.maxHeight / rows, fitRow * 1.15) : fitRow;
      final w = c.maxWidth * 0.995;
      var ribboned = false;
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

      // every line measured once per page at size 40 (it depends only on the page's text and font),
      // then remembered: turning back and forth never measures the same page twice
      final (at40, widest) = _measured[page] ??= () {
        final m = <int, double>{};
        var wd = 1.0;
        for (final l in lines) {
          final tp = TextPainter(
            text: TextSpan(
              text: plain(l),
              style: TextStyle(fontFamily: fam, fontSize: 40),
            ),
            textDirection: TextDirection.rtl,
            maxLines: 1,
          )..layout();
          m[l.n] = tp.width;
          if (tp.width > wd) wd = tp.width;
          tp.dispose();
        }
        return (m, wd);
      }();
      final fs = 40.0 * math.min(w / widest, rowH * 1.02 / 72);
      double sizeOf(MushafLine l) {
        final lw = at40[l.n] ?? widest;
        if (page > 2 && lw >= widest * 0.86) return math.min(40.0 * w / lw, fs * 1.12); // a full line: edge to edge
        return fs;
      }

      Widget line(MushafLine l) {
        final spans = <InlineSpan>[];
        for (final g in l.groups) {
          if (!ribboned && mark == (g.s, g.a) && g.words.isNotEmpty) {
            ribboned = true; // once per page, where the ayah first shows (it may run over two lines)
            spans.add(const WidgetSpan(alignment: PlaceholderAlignment.middle, child: StopRibbon()));
          }
          final st = styleFor(g.s, g.a);
          if (g.words.isNotEmpty) {
            if (spans.isNotEmpty) spans.add(const TextSpan(text: ' '));
            spans.addAll(_words(g, st));
          }
          if (g.end.isNotEmpty) {
            spans.add(
              TextSpan(
                text: ' ${g.end}',
                recognizer: tapFor(g.s, g.a),
                style: (st ?? const TextStyle()).copyWith(color: accent),
              ),
            );
          }
        }
        // scaleDown: a guard so a line can never be cut, whatever the phone's text rendering
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(children: spans),
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: TextStyle(fontFamily: fam, fontFamilyFallback: const [SK.ui], fontSize: sizeOf(l), color: ink, height: 1.0),
          ),
        );
      }

      if (scale > 1.02) {
        final big = fs * scale;
        final blocks = <Widget>[];
        var spans = <InlineSpan>[];
        void flush() {
          if (spans.isEmpty) return;
          blocks.add(
            Text.rich(
              TextSpan(children: spans),
              textAlign: TextAlign.justify,
              textDirection: TextDirection.rtl,
              style: TextStyle(fontFamily: fam, fontSize: big, color: ink, height: rowH / fs),
            ),
          );
          spans = [];
        }

        for (var n = 1; n <= rows; n++) {
          final ex = extras[n];
          if (ex != null) {
            flush();
            blocks.add(
              ex.$1 == 'frame'
                  ? SurahFrame(names[ex.$2 - 1], ink: ink, accent: accent, height: rowH * scale * 0.86, gap: rowH * scale * 0.07)
                  : SizedBox(
                      height: rowH * scale,
                      child: Center(
                        child: Basmala(size: fs * scale * 0.95, color: ink),
                      ),
                    ),
            );
            continue;
          }
          final l = lines.where((x) => x.n == n).firstOrNull;
          if (l == null) continue;
          for (final g in l.groups) {
            if (!ribboned && mark == (g.s, g.a) && g.words.isNotEmpty) {
              ribboned = true; // once per page, where the ayah first shows (it may run over two lines)
              spans.add(const WidgetSpan(alignment: PlaceholderAlignment.middle, child: StopRibbon()));
            }
            final st = styleFor(g.s, g.a);
            if (g.words.isNotEmpty)
              spans
                ..addAll(_words(g, st))
                ..add(const TextSpan(text: ' '));
            if (g.end.isNotEmpty)
              spans.add(
                TextSpan(
                  text: '${g.end} ',
                  recognizer: tapFor(g.s, g.a),
                  style: (st ?? const TextStyle()).copyWith(color: accent),
                ),
              );
          }
        }
        flush();
        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: blocks),
        );
      }

      final byN = {for (final l in lines) l.n: l};
      final children = <Widget>[
        for (var n = 1; n <= rows; n++)
          if (byN[n] != null)
            SizedBox(
              height: rowH,
              child: Center(child: line(byN[n]!)),
            )
          else if (extras[n] != null)
            SizedBox(
              height: rowH,
              child: extras[n]!.$1 == 'frame'
                  ? SurahFrame(names[extras[n]!.$2 - 1], ink: ink, accent: accent, height: rowH * 0.86, gap: rowH * 0.07)
                  : Center(
                      child: Basmala(size: fs * 0.95, color: ink),
                    ),
            )
          else if (page > 2)
            SizedBox(height: rowH),
      ];
      return Column(mainAxisAlignment: MainAxisAlignment.center, children: children);
    },
  );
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
        ? Text(
            Mushaf.basmala,
            textDirection: TextDirection.rtl,
            style: TextStyle(fontFamily: Mushaf.family(1), fontSize: size, height: 1.2, color: color),
          )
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
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < lines; i++)
        SizedBox(
          height: row,
          child: Center(
            child: FractionallySizedBox(
              widthFactor: i == lines - 1 ? last : 1,
              child: Container(
                height: row * 0.22,
                decoration: BoxDecoration(color: ink.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(99)),
              ),
            ),
          ),
        ),
    ],
  );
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
    builder: (_, c) => Stack(
      children: [
        QuranSkeleton(lines: 15, row: c.maxHeight / 15, ink: widget.ink),
        if (offline)
          Center(
            child: Glass(
              radius: 22,
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('الصفحة دي محتاجة نت أول مرة بس', style: SK.t(15)),
                  const SizedBox(height: 4),
                  Text('بعد كده بتفتح من غير نت على طول', style: SK.t(12, c: SK.text3)),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: 160,
                    child: GlassPill(label: 'جرّب تاني', height: 44, onTap: _try),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
