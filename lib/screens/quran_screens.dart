import 'package:material_ui/material_ui.dart';

import '../data/mushaf.dart';
import '../data/quran.dart';
import '../theme.dart';
import '../widgets/ico.dart';
import '../widgets/quran_text.dart';
import 'home.dart';
import 'features.dart' show KhatmaScreen;
import 'more.dart' show SavedAyatScreen;
import 'settings_screen.dart';
import 'quran_reader.dart';
import 'tajweed_guide.dart';

export 'quran_reader.dart' show MushafReader, openMushaf, pickReciter;

/// Surah number inside an eight-pointed star (two overlapping squares), sized so even "114" fits.
class SurahBadge extends StatelessWidget {
  const SurahBadge(this.n, {super.key});
  final int n;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 38,
        height: 38,
        child: CustomPaint(
          painter: _StarPainter(),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(arabicDigits(n), style: SK.t(12.5, w: FontWeight.w500, c: SK.lilacSoft, h: 1))),
            ),
          ),
        ),
      );
}

class _StarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width * 0.36;
    final fill = Paint()..color = SK.lilac.withValues(alpha: 0.10);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = SK.lilac.withValues(alpha: 0.75);
    for (final a in [0.0, 0.7853981633974483]) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(a);
      final rect = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: r * 2, height: r * 2), const Radius.circular(3));
      canvas.drawRRect(rect, fill);
      canvas.drawRRect(rect, line);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_StarPainter o) => false;
}

/// A surah opens in the page-by-page mushaf (swipe right and left): from 1.0.4 the only way to read.
Future<void> openSurah(BuildContext context, int n, {int? ayah}) async {
  await QuranMeta.load();
  if (!context.mounted) return;
  await Navigator.push(context, surahRoute(n, ayah: ayah));
  ReadMark.load();
}

/// The mushaf open at surah [n] (and [ayah], shown selected). [QuranMeta] must be loaded.
Route<void> surahRoute(int n, {int? ayah}) => MaterialPageRoute(builder: (_) => MushafReader(page: QuranMeta.pageOf(n, ayah ?? 1), focus: ayah == null ? null : (n, ayah)));

class QuranTab extends StatefulWidget {
  const QuranTab({super.key});
  @override
  State<QuranTab> createState() => _QuranTabState();
}

class _QuranTabState extends State<QuranTab> {
  List<Surah> all = [];
  String q = '';
  ReadMark? mark;

  @override
  void initState() {
    super.initState();
    Quran.load().then((v) { if (mounted) setState(() => all = v); });
    KhatmaPlan.load();
    QuranMeta.load().then((_) => mounted ? setState(() {}) : null);
    ReadMark.load();
    StopPin.load();
    ReadMark.notifier.addListener(_onMark);
    StopPin.notifier.addListener(_onMark);
  }

  /// «كمّل» opens at the stop you set by hand, else where you last read.
  void _onMark() => mounted ? setState(() => mark = StopPin.notifier.value ?? ReadMark.notifier.value) : null;

  @override
  void dispose() {
    ReadMark.notifier.removeListener(_onMark);
    StopPin.notifier.removeListener(_onMark);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nq = QSearch.norm(q);
    final list = q.isEmpty ? all : all.where((s) => QSearch.norm(s.name).contains(nq) || s.n.toString() == q.replaceAll(RegExp(r'[^0-9]'), '')).toList();
    final hits = q.length >= 2 ? QSearch.find(all, q) : const <(int, int)>[];
    final m = mark;
    final last = all.isEmpty || m == null ? null : all[m.s - 1];
    return TabPage(
      image: 'assets/bg/quran.jpg',
      sheet: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('القرآن الكريم', style: SK.t(26, w: FontWeight.w300))),
          IconButton(tooltip: 'إعدادات القرآن', icon: const Ico('gear'), onPressed: () => openSettingsPage(context, const CustomizeSettings(section: CustomizeSection.quran))),
        ]),
        if (last != null && m != null && q.isEmpty) ContinueReading(surah: last, mark: m, onTap: () => openSurah(context, last.n, ayah: m.a)),
        if (q.isEmpty && all.isNotEmpty && QuranMeta.quarters.isNotEmpty)
          TextButton(
            onPressed: () => openSettingsPage(context, _QuranQuarters(all)),
            child: const Text('أرباع المصحف'),
          ),
        const SizedBox(height: 12),
        Glass(
          radius: 14,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            const Ico('search', size: 18, color: SK.text3),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => q = v.trim()),
                style: SK.t(15),
                decoration: InputDecoration(border: InputBorder.none, hintText: 'سورة، آية (2:255) أو كلمات من الآية', hintStyle: SK.t(15, c: SK.text3)),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        if (q.isEmpty)
          GestureDetector(
            onTap: () => openMushaf(context),
            child: LilacGlass(
              radius: 24,
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Ico('book', size: 24, color: SK.lilacSoft),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('المصحف', style: SK.t(19)),
                  Text('604 صفحة · قلّب زي المصحف الورقي · استماع آية بآية', style: SK.t(12, c: SK.lilacSoft)),
                ])),
                Ico('fwd', size: 18, color: SK.lilacSoft),
              ]),
            ),
          ),
        if (q.isEmpty)
          ValueListenableBuilder(
            valueListenable: KhatmaPlan.notifier,
            builder: (context, plan, _) {
              if (plan == null || plan.completed >= KhatmaPlan.pages) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: GlassButton('افتح ورد اليوم', onTap: () async {
                  await QuranMeta.load();
                  final last = await ReadMark.load();
                  final resume = last == null ? 1 : QuranMeta.pageOf(last.s, last.a);
                  final first = plan.dayStartPage.clamp(1, KhatmaPlan.pages);
                  if (context.mounted) {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => MushafReader(page: resume < first ? first : resume)));
                  }
                }),
              );
            },
          ),
        if (q.isEmpty) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: GlassButton('الختمة', onTap: () => openSettingsPage(context, const KhatmaScreen()))),
            const SizedBox(width: 8),
            Expanded(child: GlassButton('محفوظاتي', onTap: () => openSettingsPage(context, const SavedAyatScreen()))),
          ]),
        ],
        if (q.isEmpty) ...[
          const SizedBox(height: 8),
          GlassButton('التجويد', onTap: () => openSettingsPage(context, const TajweedOverview())),
        ],
        // «ابحث في القرآن»: ayat by reference (2:255, البقرة 255) or by words in them, harakat or not
        if (hits.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.fromLTRB(6, 4, 6, 8), child: Text('${hits.length >= QSearch.limit ? 'أول ${arabicDigits(QSearch.limit)}' : arabicDigits(hits.length)} آية', style: SK.t(12, c: SK.text3))),
          Glass(
            radius: 22,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              for (final (sn, an) in hits)
                InkWell(
                  onTap: () => openSurah(context, sn, ayah: an),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: SK.sep))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('سورة ${all[sn - 1].name} · الآية ${arabicDigits(an)}', style: SK.t(12, c: SK.candle)),
                      const SizedBox(height: 2),
                      QuranAyah(sn, an, fallback: all[sn - 1].ayat[an - 1], maxLines: 2, size: 17, height: 1.8, end: false),
                    ]),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 12),
        const SizedBox(height: 12),
        Glass(
          radius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(children: [
            for (var i = 0; i < list.length; i++)
              InkWell(
                onTap: () => openSurah(context, list[i].n),
                child: Container(
                  height: 58,
                  decoration: BoxDecoration(border: i < list.length - 1 ? const Border(bottom: BorderSide(color: SK.sep)) : null),
                  child: Row(children: [
                    SurahBadge(list[i].n),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(list[i].name, style: SK.t(15.5)),
                      Text('${list[i].meccan ? 'مكية' : 'مدنية'} · ${countAr(list[i].ayat.length, 'آية', 'آيتان', 'آيات')}', style: SK.t(11.5, c: SK.text3)),
                    ])),
                  ]),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}




/// "Continue reading": the exact ayah you stopped at, its words in the mushaf hand,
/// where it sits (page, juz) and how far you are through the surah.
class ContinueReading extends StatelessWidget {
  const ContinueReading({super.key, required this.surah, required this.mark, required this.onTap});
  final Surah surah;
  final ReadMark mark;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final a = mark.a.clamp(1, surah.ayat.length);
    final frac = a / surah.ayat.length;
    final meta = QuranMeta.pages.isNotEmpty;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [SK.candle.withValues(alpha: 0.10), Colors.white.withValues(alpha: 0.04)]),
          border: Border.all(color: SK.candle.withValues(alpha: 0.32)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Ico('bookmark', size: 15, color: SK.candle),
            const SizedBox(width: 6),
            Text(identical(StopPin.notifier.value, mark) ? 'كمّل من الوقفة اللي علّمتها' : 'كمّل من مكان ما وقفت', style: SK.t(12.5, c: SK.candle)),
            const Spacer(),
            Text(mark.ago, style: SK.t(11.5, c: SK.text3)),
          ]),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('سورة ${surah.name}', style: SK.t(20)),
                Text(
                  'الآية ${arabicDigits(a)}${meta ? ' · صفحة ${arabicDigits(QuranMeta.pageOf(surah.n, a))} · الجزء ${arabicDigits(QuranMeta.juzOf(surah.n, a))}' : ''}',
                  style: SK.t(12, c: SK.text2),
                ),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: skyAccent().withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999), border: Border.all(color: skyAccent().withValues(alpha: 0.7))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('كمّل', style: SK.t(13.5, w: FontWeight.w600, c: skyAccent())),
                const SizedBox(width: 4),
                Ico('fwd', size: 14, color: skyAccent()),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          QuranAyah(surah.n, a, fallback: surah.ayat[a - 1], maxLines: 1, size: 19, color: SK.text2, height: 1.7, end: false),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(value: frac, minHeight: 4, color: SK.candle, backgroundColor: Colors.white.withValues(alpha: 0.08)),
              ),
            ),
            const SizedBox(width: 10),
            Text('${arabicDigits((frac * 100).round())}٪ من السورة', style: SK.t(11.5, c: SK.text3)),
          ]),
        ]),
      ),
    );
  }
}


/// Search in the Qur'an: a reference («2:255», «البقرة 255») or words of an ayah, with or without
/// harakat, alif forms or the Uthmani marks (all normalised away on both sides).
class QSearch {
  static const limit = 40;
  static List<String>? _idx; // normalised ayat, «surah*1000+ayah» order
  static List<String> _bare = []; // the same without alif (Uthmani spelling drops many: أعطينك / أعطيناك)

  /// Without alif and the Uthmani «و» for it (صلوة / صلاة), so both spellings meet.
  static String bare(String n) => n.replaceAll('ا', '').replaceAll(RegExp('(?<=[لكحز])وه'), 'ه');
  static List<(int, int)> _keys = [];

  static final _marks = RegExp('[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]');
  static String norm(String t) {
    var x = t.replaceAll(_marks, '').replaceAll('ء', ''); // the Uthmani hamza on the line (وءاتوا) as people type it (وآتوا)
    x = x.replaceAll(RegExp('[ٱأإآ]'), 'ا').replaceAll('ى', 'ي').replaceAll('ة', 'ه').replaceAll('ؤ', 'و').replaceAll('ئ', 'ي');
    // Arabic-Indic digits → Latin
    const d = '٠١٢٣٤٥٦٧٨٩';
    for (var i = 0; i < 10; i++) {
      x = x.replaceAll(d[i], '$i');
    }
    return x.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static List<(int, int)> find(List<Surah> all, String query) {
    if (all.isEmpty) return const [];
    final q = norm(query);
    // a reference: «2:255», «2 255», «البقرة 255»
    final ref = RegExp(r'^(\d{1,3})\s*[:،,\s]\s*(\d{1,3})$').firstMatch(q);
    if (ref != null) {
      final sn = int.parse(ref.group(1)!), an = int.parse(ref.group(2)!);
      if (sn >= 1 && sn <= 114 && an >= 1 && an <= all[sn - 1].ayat.length) return [(sn, an)];
    }
    final named = RegExp(r'^(.+?)\s+(\d{1,3})$').firstMatch(q);
    if (named != null) {
      final name = named.group(1)!, an = int.parse(named.group(2)!);
      for (final s in all) {
        if (norm(s.name) == name || norm(s.name).contains(name)) {
          if (an >= 1 && an <= s.ayat.length) return [(s.n, an)];
        }
      }
    }
    final words = q.split(' ').where((w) => w.length >= 2 && int.tryParse(w) == null).toList();
    if (words.isEmpty) return const [];
    if (_idx == null) {
      _idx = [];
      _keys = [];
      _bare = [];
      for (final s in all) {
        for (var a = 0; a < s.ayat.length; a++) {
          final n = norm(s.ayat[a]);
          _idx!.add(n);
          _bare.add(bare(n));
          _keys.add((s.n, a + 1));
        }
      }
    }
    // the exact phrase first, then ayat that hold all the words anywhere
    final phrase = words.join(' ');
    final bPhrase = bare(phrase), bWords = [for (final w in words) bare(w)];
    final exact = <(int, int)>[], loose = <(int, int)>[];
    for (var i = 0; i < _idx!.length && exact.length < limit; i++) {
      final t = _idx![i], b = _bare[i];
      if (t.contains(phrase) || b.contains(bPhrase)) {
        exact.add(_keys[i]);
      } else if (loose.length < limit && (words.every(t.contains) || bWords.every(b.contains))) {
        loose.add(_keys[i]);
      }
    }
    return [...exact, ...loose].take(limit).toList();
  }
}

/// «نزّل المصحف على موبايلك»: offered once, the first time the Qur'an tab opens. One tap and it
/// downloads with its progress here; «كمّل في الخلفية» lets it go on while you read or move around.
Future<void> offerMushaf(BuildContext context) async {
  if (await Mushaf.saved() >= 604 || !context.mounted) return;
  await showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => ValueListenableBuilder<int?>(
      valueListenable: Mushaf.progress,
      builder: (_, done, _) {
        final running = done != null;
        final finished = !running && Mushaf.allSaved;
        return Sheet(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Ico(finished ? 'check' : 'quran', size: 34, color: skyAccent())),
            const SizedBox(height: 12),
            Text(finished ? 'المصحف كله على موبايلك' : 'نزّل المصحف على موبايلك', textAlign: TextAlign.center, style: SK.t(20, w: FontWeight.w300)),
            const SizedBox(height: 6),
            Text(
              running ? 'بننزّل صفحات مصحف المدينة… تقدر تقفل وهو هيكمّل لوحده' : 'بخط مصحف المدينة، ويفتح من غير نت في أي مكان. حوالي 200 ميجا مرة واحدة، والأحسن على الـ Wi-Fi',
              textAlign: TextAlign.center,
              style: SK.t(12.5, c: SK.text3, h: 1.6),
            ),
            const SizedBox(height: 18),
            if (running) ...[
              ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: done / 604, minHeight: 6, color: skyAccent(), backgroundColor: Colors.white.withValues(alpha: 0.08))),
              const SizedBox(height: 8),
              Text('${(done * 100 / 604).round()}٪ · $done من 604 صفحة', textAlign: TextAlign.center, style: SK.t(12, c: SK.text2)),
              const SizedBox(height: 16),
              GlassPill(label: 'كمّل في الخلفية', onTap: () => Navigator.pop(ctx)),
            ] else if (!finished) ...[
              GlassPill(
                label: 'نزّله دلوقتي',
                primary: true,
                onTap: () async {
                  final ok = await Mushaf.startAll();
                  if (ok && ctx.mounted) {
                    await Future.delayed(const Duration(milliseconds: 1400));
                    if (ctx.mounted) Navigator.maybePop(ctx);
                  }
                },
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text('بعدين (هتلاقيه في التخصيص)', style: SK.t(13, c: SK.text3))),
            ],
          ]),
        );
      },
    ),
  );
}

class _QuranQuarters extends StatelessWidget {
  const _QuranQuarters(this.surahs);
  final List<Surah> surahs;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('أرباع المصحف')),
        body: ListView.builder(
          itemCount: QuranMeta.quarters.length,
          itemBuilder: (context, index) {
            final (surah, ayah) = QuranMeta.quarters[index];
            return ListTile(
              title: Text('الحزب ${arabicDigits(index ~/ 4 + 1)} · الربع ${arabicDigits(index % 4 + 1)}'),
              subtitle: Text('${surahs[surah - 1].name} · الآية ${arabicDigits(ayah)}'),
              onTap: () => Navigator.pushReplacement(context, surahRoute(surah, ayah: ayah)),
            );
          },
        ),
      );
}
