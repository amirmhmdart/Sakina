import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/adhkar.dart';
import '../data/quran.dart';
import '../data/prayer.dart';
import '../data/settings.dart';
import '../services/gold.dart';
import '../theme.dart';
import '../widgets/ico.dart';
import '../widgets/living_bg.dart';
import 'hisn.dart';
import 'home.dart';
import 'more.dart';
import 'quran_screens.dart';

/// Small JSON store for the feature screens.
class Store {
  static SharedPreferences? _sp;
  static Future<dynamic> get(String k, dynamic def) async {
    _sp ??= await SharedPreferences.getInstance();
    final v = _sp!.getString('sakina.f.$k');
    return v == null ? def : jsonDecode(v);
  }

  static Future<void> put(String k, dynamic v) async {
    _sp ??= await SharedPreferences.getInstance();
    await _sp!.setString('sakina.f.$k', jsonEncode(v));
  }
}

const sakinaPlayUrl = 'https://play.google.com/store/apps/details?id=app.sakina.app';
const sakinaPhoneTestUrl = 'https://play.google.com/apps/internaltest/4701700006285454466';
const sakinaWearTestUrl = 'https://play.google.com/apps/internaltest/4697836162371306847';

Future<void> shareApp(BuildContext context, {bool watch = false}) => showModalBottomSheet<void>(
  context: context,
  builder: (sheetContext) => SafeArea(child: Padding(
    padding: const EdgeInsets.all(20),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Ico('share', size: 25, color: SK.candle),
      const SizedBox(height: 8),
      Text(watch ? 'شارك سكينة على الساعة' : 'شارك سكينة', style: SK.t(21)),
      ListTile(
        leading: const Icon(Icons.shop_outlined),
        title: const Text('شارك رابط Google Play'),
        subtitle: const Text('صفحة سكينة على المتجر'),
        onTap: () => SharePlus.instance.share(ShareParams(text: watch
            ? 'سكينة على Wear OS ⌚ · الصلاة والقرآن والأذكار على معصمك.\n$sakinaPlayUrl'
            : 'سكينة 🤍 · الصلاة والقرآن والأذكار من غير إعلانات.\n$sakinaPlayUrl')),
      ),
      ListTile(
        leading: const Icon(Icons.science_outlined),
        title: const Text('شارك دعوة الاختبار الداخلي'),
        subtitle: const Text('للحسابات المضافة إلى قائمة المختبرين'),
        onTap: () => SharePlus.instance.share(ShareParams(text:
          'جرّب سكينة ${watch ? 'على ساعتك ⌚' : 'على موبايلك 🤍'}\n'
          '١. افتح رابط الاختبار بحساب Google الموجود في قائمة المختبرين.\n'
          '٢. اضغط Become a tester.\n'
          '٣. افتح صفحة سكينة على Google Play وثبّت التطبيق${watch ? ' على الساعة' : ''}.\n\n'
          '${watch ? sakinaWearTestUrl : sakinaPhoneTestUrl}\n$sakinaPlayUrl')),
      ),
    ]),
  )),
);

Widget _rowCard(List<Widget> rows) => Glass(
      radius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(children: [
        for (var i = 0; i < rows.length; i++) Container(decoration: BoxDecoration(border: i < rows.length - 1 ? const Border(bottom: BorderSide(color: SK.sep)) : null), child: rows[i]),
      ]),
    );

/// الدعاء: the occasion-based chapters of Hisn al-Muslim, one tap away.
class DuaScreen extends StatelessWidget {
  const DuaScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final khatm = chapters.firstWhere((c) => c.title == 'دعاء ختم القرآن');
    const order = [('أدعية', 'أدعية مشهورة'), ('أحوال', 'أحوال'), ('الصلاة', 'الصلاة')];
    return FeaturePage(
      title: 'الدعاء',
      image: 'assets/bg/adhkar.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
          onTap: () => openChapter(context, khatm),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [SK.candle.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0.03)]),
              border: Border.all(color: SK.candle.withValues(alpha: 0.35)),
            ),
            child: Row(children: [
              Container(width: 44, height: 44, decoration: const BoxDecoration(shape: BoxShape.circle, color: SK.candle), child: const Center(child: Ico('quran', size: 20, color: SK.ink))),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('دعاء ختم القرآن', style: SK.t(17)),
                  Text('${arabicDigits(khatm.items.length)} أدعية · من القرآن والسنة', style: SK.t(12, c: SK.text3)),
                ]),
              ),
              const Ico('fwd', size: 16, color: SK.candle),
            ]),
          ),
        ),
        for (final (g, label) in order) ...[
          Padding(padding: const EdgeInsets.fromLTRB(8, 18, 8, 8), child: Text(label, style: SK.t(12, c: SK.text3))),
          _rowCard([
            for (final c in chapters.where((c) => c.group == g))
              InkWell(
                onTap: () => openChapter(context, c),
                child: SizedBox(
                  height: 56,
                  child: Row(children: [
                    LilacGlass(radius: 12, padding: const EdgeInsets.all(8), child: Ico(c.icon, size: 17, color: SK.lilacSoft)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(c.title, style: SK.t(15))),
                    Text(arabicDigits(c.items.length), style: SK.t(12, c: SK.text3)),
                  ]),
                ),
              ),
          ]),
        ],
      ]),
    );
  }
}

class KhatmaScreen extends StatefulWidget {
  const KhatmaScreen({super.key});
  @override
  State<KhatmaScreen> createState() => _KhatmaScreenState();
}

/// The khatma follows your reading stop by itself: niyyah, today's wird, a night sky of 30 stars
/// (one per juz) that light up as you read, a streak, and the khatmas you finished.
class _KhatmaScreenState extends State<KhatmaScreen> {
  KhatmaPlan? plan;
  int page = 1;
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await QuranMeta.load();
    final m = await ReadMark.load();
    final p = await KhatmaPlan.load();
    final pg = m == null ? 1 : QuranMeta.pageOf(m.s, m.a);
    await p?.sync(pg);
    if (mounted) {
      setState(() {
        plan = p;
        page = pg;
        loaded = true;
      });
    }
  }

  Future<void> _start(int days) async {
    final intent = await pickIntent(context, plan?.intent ?? '');
    if (intent == null) return;
    HapticFeedback.mediumImpact();
    await KhatmaPlan.start(days, intent: intent);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = plan;
    final fin = p != null && p.finished(page);
    return FeaturePage(
      title: 'الختمة',
      image: 'assets/bg/quran.jpg',
      child: !loaded
          ? const SizedBox(height: 200)
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (p == null) ...[
                KhatmaSky(page: 1, height: 170),
                const SizedBox(height: 10),
                Text('ثلاثين نجمة، نجمة لكل جزء. بتنوّر لوحدها وانت بتقرا، ووردك كل يوم جاهز.', textAlign: TextAlign.center, style: SK.t(13.5, c: SK.text2, h: 1.7)),
                const SizedBox(height: 16),
                Text('هتختم في قد إيه؟', style: SK.t(14, c: SK.lilac)),
                const SizedBox(height: 8),
                _durations(null),
              ] else ...[
                KhatmaSky(page: page, height: 190),
                const SizedBox(height: 12),
                KhatmaCard(plan: p, page: page, onContinue: fin ? () => _celebrate(p) : () => _continue(context)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: _mini('flame', p.streak == 0 ? 'ابدأ سلسلتك' : '${arabicDigits(p.streak)} ${p.streak == 1 ? 'يوم' : 'أيام'} ورا بعض', 'خلّصت فيهم وردك'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: () async {
                        final v = await pickIntent(context, p.intent);
                        if (v != null) {
                          p.intent = v;
                          await p.save();
                          setState(() {});
                        }
                      },
                      child: _mini('heart', p.intent.isEmpty ? 'نيّة الختمة' : p.intent, p.intent.isEmpty ? 'اختار نيّتك' : 'اضغط للتعديل'),
                    ),
                  ),
                ]),
                const SizedBox(height: 18),
                if (!fin)
                  GlassButton('ظبّط باقي الختمة', onTap: () async {
                    final extra = await showModalBottomSheet<int>(
                      context: context,
                      builder: (sheet) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
                        ListTile(title: const Text('وزّع المتبقي على المدة الحالية'), onTap: () => Navigator.pop(sheet, 0)),
                        ListTile(title: const Text('مدّ الختمة أسبوع'), onTap: () => Navigator.pop(sheet, 7)),
                      ])),
                    );
                    if (extra == null) return;
                    await p.redistribute(page, extraDays: extra);
                    await _load();
                  }),
                Text('ختمة جديدة', style: SK.t(12, c: SK.text3)),
                const SizedBox(height: 8),
                _durations(fin ? null : p.days),
                if (p.history.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text('ختماتك · ${arabicDigits(p.history.length)}', style: SK.t(12, c: SK.text3)),
                  const SizedBox(height: 8),
                  for (final h in p.history)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Glass(
                        radius: 18,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(children: [
                          const Ico('star', size: 16, color: SK.candle),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text((h['intent'] as String? ?? '').isEmpty ? 'ختمة' : 'ختمة ${h['intent']}', style: SK.t(14.5)),
                              Text('${gregorianFull(DateTime.fromMillisecondsSinceEpoch(h['at'] as int))} · في ${arabicDigits(h['days'] as int)} يوم', style: SK.t(11.5, c: SK.text3)),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                ],
              ],
            ]),
    );
  }

  Widget _mini(String icon, String title, String sub) => Glass(
        radius: 20,
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Ico(icon, size: 18, color: SK.candle),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: SK.t(14)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: SK.t(11, c: SK.text3)),
            ]),
          ),
        ]),
      );

  Future<void> _celebrate(KhatmaPlan p) async {
    await p.markFinished();
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => KhatmaDoneScreen(plan: p)));
    _load();
  }

  void _continue(BuildContext context) {
    final m = ReadMark.notifier.value;
    Navigator.push(context, MaterialPageRoute(builder: (_) => MushafReader(page: m == null ? 1 : QuranMeta.pageOf(m.s, m.a)))).then((_) => _load());
  }

  Widget _durations(int? current) {
    const opts = [(7, 'أسبوع'), (15, 'نص شهر'), (30, 'شهر'), (60, 'شهرين')];
    final custom = current != null && !opts.any((o) => o.$1 == current);
    Widget chip({required bool on, required String title, required String sub, required VoidCallback tap}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: GestureDetector(
              onTap: tap,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: on ? kGlassOn : Colors.white.withValues(alpha: 0.05),
                  border: Border.all(color: on ? kGlassOnEdge : Colors.white.withValues(alpha: 0.12)),
                ),
                child: Column(children: [
                  Text(title, style: SK.t(14, w: on ? FontWeight.w600 : FontWeight.w500)),
                  Text(sub, style: SK.t(11, c: on ? SK.text2 : SK.text3)),
                ]),
              ),
            ),
          ),
        );
    return Row(children: [
      for (final (d, l) in opts) chip(on: current == d, title: l, sub: '${arabicDigits((604 / d).ceil())} ص/يوم', tap: () => _start(d)),
      // any length you can keep up with: by days, or by how many juz a day
      chip(on: custom, title: custom ? '${arabicDigits(current)} يوم' : 'على قدّك', sub: custom ? '${arabicDigits((604 / current).ceil())} ص/يوم' : 'أيام أو أجزاء', tap: _customLength),
    ]);
  }

  Future<void> _customLength() async {
    var days = 30.0;
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Sheet(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('ختمة على قدّك', style: SK.t(18, w: FontWeight.w300)),
            const SizedBox(height: 12),
            Text('كام جزء في اليوم؟', style: SK.t(12.5, c: SK.text3)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (j, l) in const [(0.25, 'ربع جزء'), (0.5, 'نص جزء'), (1.0, 'جزء'), (2.0, 'جزأين'), (3.0, '3 أجزاء'), (5.0, '5 أجزاء')])
                GestureDetector(
                  onTap: () => set(() => days = (30 / j).roundToDouble()),
                  child: Glass(radius: 999, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), tint: days == (30 / j).roundToDouble() ? SK.lilac.withValues(alpha: 0.25) : const Color(0x11FFFFFF), child: Text(l, style: SK.t(13))),
                ),
            ]),
            const SizedBox(height: 16),
            Text('أو عدد الأيام: ${arabicDigits(days.round())} يوم · ${arabicDigits((604 / days).ceil())} صفحة في اليوم', style: SK.t(12.5, c: SK.text3)),
            Slider(value: days.clamp(3, 365), min: 3, max: 365, divisions: 362, activeColor: SK.candle, onChanged: (v) => set(() => days = v.roundToDouble())),
            const SizedBox(height: 8),
            PearlButton('ابدأ', onTap: () => Navigator.pop(ctx, days.round())),
          ]),
        ),
      ),
    );
    if (picked != null) await _start(picked);
  }

}

/// Choose the niyyah of a khatma. Returns '' for none, null if dismissed.
Future<String?> pickIntent(BuildContext context, String current) {
  final c = TextEditingController(text: current);
  const presets = ['لروح ', 'بنية الشفاء لـ', 'لوالديّ', 'بنية التيسير', 'بنية الحفظ', 'لله'];
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: Sheet(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('نيّة الختمة', style: SK.t(22, w: FontWeight.w300)),
          const SizedBox(height: 4),
          Text('ختمة لروح حد بتحبه، أو بنية شفاء، أو لوالديك. هتفضل ظاهرة لحد ما تختم.', style: SK.t(12.5, c: SK.text3, h: 1.6)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final pr in presets)
              GestureDetector(
                onTap: () {
                  c.text = pr;
                  c.selection = TextSelection.collapsed(offset: pr.length);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: SK.candle.withValues(alpha: 0.4)), color: SK.candle.withValues(alpha: 0.06)),
                  child: Text(pr.trim(), style: SK.t(13, c: SK.pearl)),
                ),
              ),
          ]),
          const SizedBox(height: 12),
          Glass(
            radius: 14,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(controller: c, autofocus: false, style: SK.t(16), decoration: InputDecoration(border: InputBorder.none, hintText: 'مثلًا: لروح جدتي', hintStyle: SK.t(15, c: SK.text3))),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: GlassButton('من غير نيّة', onTap: () => Navigator.pop(ctx, ''), height: 48)),
            const SizedBox(width: 10),
            Expanded(child: PearlButton('ابدأ', onTap: () => Navigator.pop(ctx, c.text.trim()), height: 48)),
          ]),
        ]),
      ),
    ),
  );
}

/// Thirty stars on a crescent, one per juz: lit candle when read, lilac where you are, faint ahead.
class KhatmaSky extends StatelessWidget {
  const KhatmaSky({super.key, required this.page, this.height = 180});
  final int page;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(height: height, child: CustomPaint(painter: _SkyPainter(_juzState(page)), size: Size.infinite));

  static List<int> _juzState(int page) => [
        for (var j = 1; j <= 30; j++)
          () {
            if (page >= 604) return 2;
            if (QuranMeta.juzs.length < 30) return 0;
            final js = QuranMeta.pageOf(QuranMeta.juzs[j - 1].$1, QuranMeta.juzs[j - 1].$2);
            final je = j == 30 ? 604 : QuranMeta.pageOf(QuranMeta.juzs[j].$1, QuranMeta.juzs[j].$2) - 1;
            return page > je || page >= 604 ? 2 : (page >= js ? 1 : 0);
          }(),
      ];
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.state);
  final List<int> state; // 0 ahead, 1 current, 2 read
  @override
  void paint(Canvas canvas, Size s) {
    // A gentle dome of stars from right (juz 1) to left (juz 30), as Arabic reads,
    // echoing the hill the orb rises behind.
    const m = 18.0;
    final base = s.height * 0.86, rise = s.height * 0.62;
    for (var i = 0; i < 30; i++) {
      final t = i / 29;
      final wobble = (i % 3 == 0 ? -5.0 : (i % 3 == 1 ? 4.0 : -1.0));
      final p = Offset(s.width - m - t * (s.width - 2 * m), base - rise * sin(pi * t) + wobble);
      final st = state[i];
      if (st == 2) {
        canvas.drawCircle(p, 9, Paint()..color = SK.candle.withValues(alpha: 0.18)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
        _star(canvas, p, 5.2, Paint()..color = SK.candle);
      } else if (st == 1) {
        canvas.drawCircle(p, 11, Paint()..color = SK.lilac.withValues(alpha: 0.25)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
        _star(canvas, p, 5.6, Paint()..color = SK.lilacSoft);
      } else {
        canvas.drawCircle(p, 1.8, Paint()..color = Colors.white.withValues(alpha: 0.28));
      }
    }
  }

  void _star(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (var k = 0; k < 8; k++) {
      final ang = k * pi / 4 - pi / 2;
      final rr = k.isEven ? r : r * 0.42;
      final pt = Offset(c.dx + rr * cos(ang), c.dy + rr * sin(ang));
      k == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(path..close(), paint);
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.state.toString() != state.toString();
}

/// The moment you finish: the dawn sky, your niyyah, the khatm duas, and something to share.
class KhatmaDoneScreen extends StatelessWidget {
  const KhatmaDoneScreen({super.key, required this.plan});
  final KhatmaPlan plan;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final days = DateTime.now().difference(plan.started).inDays + 1;
    final khatm = chapters.firstWhere((c) => c.title == 'دعاء ختم القرآن');
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: LivingBackground(image: 'assets/bg/fajr.jpg', orbAt: top + 220, pulse: 1)),
        Positioned.fill(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
              child: Column(children: [
                Align(alignment: AlignmentDirectional.centerEnd, child: HeaderChip(onTap: () => Navigator.pop(context), child: const Ico('close', size: 16))),
                const Spacer(flex: 5),
                const KhatmaSky(page: 604, height: 120),
                const SizedBox(height: 8),
                Text('ختمت القرآن', style: SK.q(40, h: 1.4)),
                if (plan.intent.isNotEmpty) Text('ختمة ${plan.intent}', textAlign: TextAlign.center, style: SK.t(15, c: SK.candle)),
                const SizedBox(height: 6),
                Text('في ${arabicDigits(days)} يوم · ختمتك رقم ${arabicDigits(plan.completed)}', style: SK.t(13, c: SK.text2)),
                const SizedBox(height: 14),
                Text('«كان أنس بن مالك إذا ختم القرآن جمع أهله وولده فدعا لهم»', textAlign: TextAlign.center, style: SK.t(12.5, c: SK.text2, h: 1.6)),
                Text('رواه الدارمي', style: SK.t(11, c: SK.text3)),
                const Spacer(flex: 3),
                SizedBox(width: double.infinity, child: PearlButton('ادعُ بدعاء الختم', onTap: () => openChapter(context, khatm), height: 52)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: GlassButton(
                      'بشّر أهلك',
                      onTap: () => SharePlus.instance.share(ShareParams(text: 'الحمد لله، ختمت القرآن${plan.intent.isEmpty ? '' : ' ${plan.intent}'} 🤍\nادعولي بالقبول\n\n— سكينة')),
                      height: 48,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: GlassButton('ختمة جديدة', onTap: () => Navigator.pop(context), height: 48)),
                ]),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Progress ring + today's wird. Used on the Khatma page and on the More tab.
class KhatmaCard extends StatelessWidget {
  const KhatmaCard({super.key, required this.plan, required this.page, this.onContinue, this.onTap});
  final KhatmaPlan plan;
  final int page;
  final VoidCallback? onContinue;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final prog = plan.progress(page);
    final left = plan.leftToday(page);
    final read = plan.readToday(page);
    final fin = plan.finished(page);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [SK.candle.withValues(alpha: 0.12), Colors.white.withValues(alpha: 0.04)]),
          border: Border.all(color: SK.candle.withValues(alpha: 0.32)),
        ),
        child: Row(children: [
          SizedBox(
            width: 78,
            height: 78,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(child: CircularProgressIndicator(value: prog, strokeWidth: 5, color: SK.candle, backgroundColor: Colors.white12, strokeCap: StrokeCap.round)),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${arabicDigits((prog * 100).round())}٪', style: SK.t(17, w: FontWeight.w500)),
                Text('صفحة ${arabicDigits(page)}', style: SK.t(10, c: SK.text3)),
              ]),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fin ? 'ختمت القرآن' : (plan.intent.isEmpty ? 'وردك النهارده' : 'ختمة ${plan.intent}'), maxLines: 1, overflow: TextOverflow.ellipsis, style: SK.t(12.5, c: SK.candle)),
              Text(
                fin ? 'تقبّل الله منك' : (left == 0 ? 'خلّصت وردك ✓' : 'فاضلك ${pagesAr(left)}'),
                style: SK.t(19),
              ),
              Text(
                fin ? 'اضغط واحتفل' : 'قريت ${arabicDigits(read)} من ${arabicDigits(plan.dayTarget)} · فاضل ${arabicDigits(plan.daysLeft)} يوم',
                style: SK.t(12, c: SK.text3),
              ),
              if (onContinue != null) ...[
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: onContinue,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(color: skyAccent().withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999), border: Border.all(color: skyAccent().withValues(alpha: 0.7))),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(fin ? 'احتفل وادعُ' : 'كمّل وردك', style: SK.t(13, w: FontWeight.w600, c: skyAccent())),
                      const SizedBox(width: 4),
                      Ico('fwd', size: 13, color: skyAccent()),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

class DeedsScreen extends StatefulWidget {
  const DeedsScreen({super.key});
  @override
  State<DeedsScreen> createState() => _DeedsScreenState();
}

class _DeedsScreenState extends State<DeedsScreen> {
  static const items = [
    ('sun', 'سنة الفجر'),
    ('sun', 'الضحى'),
    ('star', 'السنن الرواتب'),
    ('moon', 'قيام الليل / الوتر'),
    ('quran', 'وِرد القرآن'),
    ('shield', 'أذكار الصباح'),
    ('moon', 'أذكار المساء'),
    ('beads', '100 تسبيحة'),
    ('heart', 'صدقة اليوم'),
    ('cal', 'صيام (الاثنين والخميس / الأيام البيض)'),
  ];
  Map<String, dynamic> data = {};
  String get today => DateTime.now().toIso8601String().substring(0, 10);

  @override
  void initState() {
    super.initState();
    Store.get('deeds', {}).then((v) => setState(() => data = Map<String, dynamic>.from(v)));
  }

  @override
  Widget build(BuildContext context) {
    final day = Set<String>.from(data[today] ?? []);
    var streak = 0;
    for (var i = 1; i < 60; i++) {
      final d = DateTime.now().subtract(Duration(days: i)).toIso8601String().substring(0, 10);
      if ((data[d] as List?)?.isNotEmpty ?? false) {
        streak++;
      } else {
        break;
      }
    }
    return FeaturePage(
      title: 'طاعاتك اليوم',
      image: 'assets/bg/dhuhr.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Glass(
          radius: 22,
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            const Ico('flame', size: 26, color: SK.candle),
            const SizedBox(width: 12),
            Expanded(child: Text('${day.length} من ${items.length} النهارده · $streak يوم متتالي', style: SK.t(14, c: SK.text2))),
          ]),
        ),
        const SizedBox(height: 12),
        _rowCard([
          for (final it in items)
            InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                day.contains(it.$2) ? day.remove(it.$2) : day.add(it.$2);
                setState(() => data[today] = day.toList());
                Store.put('deeds', data);
              },
              child: SizedBox(
                height: 54,
                child: Row(children: [
                  Ico(it.$1, size: 18, color: SK.lilac),
                  const SizedBox(width: 12),
                  Expanded(child: Text(it.$2, style: SK.t(14.5))),
                  Ico(day.contains(it.$2) ? 'check' : 'circle', size: 21, color: day.contains(it.$2) ? SK.lilac : SK.text3),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }
}

/// المسافر: the rulings travellers need, plus the travel dua.
class TravelerScreen extends StatelessWidget {
  const TravelerScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final t = PrayerEngine.today().times;
    Widget card(String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Glass(radius: 22, padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: SK.t(15, w: FontWeight.w500, c: SK.lilacSoft)), const SizedBox(height: 6), Text(body, style: SK.t(13.5, c: SK.text2, h: 1.75))])),
        );
    return FeaturePage(
      title: 'المسافر',
      image: 'assets/bg/qibla.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        card('القصر', 'المسافر يصلي الظهر والعصر والعشاء ركعتين ركعتين، والفجر والمغرب كما هما.'),
        card('الجمع', 'يجوز الجمع بين الظهر والعصر (${fmtTime(t[Prayer.dhuhr]!)} – ${fmtTime(t[Prayer.maghrib]!)})، وبين المغرب والعشاء، جمع تقديم أو تأخير.'),
        card('المسح على الخفين', 'ثلاثة أيام بلياليهن للمسافر، ويوم وليلة للمقيم.'),
        GestureDetector(
          onTap: () {
            final c = chapters.where((c) => c.title.contains('السفر'));
            if (c.isNotEmpty) openChapter(context, c.first);
          },
          child: Glass(radius: 22, padding: const EdgeInsets.all(16), child: Row(children: [const Ico('car', size: 22, color: SK.candle), const SizedBox(width: 12), Expanded(child: Text('دعاء السفر', style: SK.t(15.5))), const Ico('fwd', size: 16, color: SK.text3)])),
        ),
      ]),
    );
  }
}

/// حاسبة الزكاة: 2.5% of zakatable wealth above the nisab (85 g of gold).
class ZakatScreen extends StatefulWidget {
  const ZakatScreen({super.key});
  @override
  State<ZakatScreen> createState() => _ZakatScreenState();
}

class _ZakatScreenState extends State<ZakatScreen> {
  final cash = TextEditingController(), gold = TextEditingController(), goldPrice = TextEditingController(), debts = TextEditingController();
  double v(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '')) ?? 0;

  // the gold price comes by itself: the last one saved shows at once, «تحديث» brings today's
  late final String currency = Gold.currencyAt(Settings.I.lat, Settings.I.lng);
  String? updated; // when the price was last brought
  bool busy = false;

  @override
  void initState() {
    super.initState();
    Store.get('zakat.gold', null).then((m) {
      if (m is Map && m['c'] == currency && mounted && goldPrice.text.isEmpty) {
        setState(() {
          goldPrice.text = (m['p'] as num).toStringAsFixed(2);
          updated = m['d'] as String?;
        });
      }
      _refresh();
    });
  }

  Future<void> _refresh() async {
    if (busy) return;
    setState(() => busy = true);
    final p = await Gold.gramPrice(currency);
    if (!mounted) return;
    setState(() {
      busy = false;
      if (p != null) {
        final now = DateTime.now();
        goldPrice.text = p.toStringAsFixed(2);
        updated = '${now.day}/${now.month} ${fmtTime(now)}';
        Store.put('zakat.gold', {'c': currency, 'p': p, 'd': updated});
      }
    });
    if (p == null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('مفيش نت دلوقتي، اكتب السعر بإيدك أو جرّب تاني', style: SK.t(13))));
  }

  @override
  Widget build(BuildContext context) {
    final price = v(goldPrice);
    final total = v(cash) + v(gold) * price - v(debts);
    final nisab = 85 * price;
    final due = price > 0 && total >= nisab ? total * 0.025 : 0.0;
    Widget field(String l, TextEditingController c) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Glass(
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: TextField(controller: c, onChanged: (_) => setState(() {}), keyboardType: TextInputType.number, style: SK.t(16), decoration: InputDecoration(border: InputBorder.none, labelText: l, labelStyle: SK.t(12.5, c: SK.text3))),
          ),
        );
    return FeaturePage(
      title: 'حاسبة الزكاة',
      image: 'assets/bg/dhuhr.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: field('سعر جرام الذهب عيار 24 (${Gold.names[currency] ?? currency})', goldPrice)),
          const SizedBox(width: 8),
          SizedBox(width: 96, child: GlassPill(label: busy ? '…' : 'تحديث', height: 58, onTap: busy ? null : _refresh)),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
          child: Text(
            updated == null ? 'بنجيب السعر العالمي بعملة بلدك…' : 'السعر العالمي بعملة بلدك، آخر تحديث $updated. تقدر تعدّله بسعر الصاغة عندك.\nسعر الذهب: gold-api.com · Rates By Exchange Rate API (exchangerate-api.com)',
            style: SK.t(11.5, c: SK.text3, h: 1.5),
          ),
        ),
        field('الفلوس (كاش وبنك وأسهم للتجارة)', cash),
        field('الذهب اللي عندك بالجرام (عيار 24)', gold),
        field('ديون عليك مستحقة', debts),
        const SizedBox(height: 6),
        Glass(
          radius: 24,
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الزكاة المستحقة', style: SK.t(12.5, c: SK.text3)),
            Text(due.toStringAsFixed(2), style: SK.t(38, w: FontWeight.w200, c: SK.candle)),
            Text(price == 0 ? 'اكتب سعر جرام الذهب عشان نحسب النصاب' : 'النصاب: ${nisab.toStringAsFixed(0)} · ${total >= nisab ? 'مالك بلغ النصاب' : 'لم يبلغ النصاب'} (بشرط مرور حول هجري)', style: SK.t(12.5, c: SK.text2, h: 1.6)),
          ]),
        ),
      ]),
    );
  }
}

/// بنك الصدقات: a private log of what you gave.
class SadaqaScreen extends StatefulWidget {
  const SadaqaScreen({super.key});
  @override
  State<SadaqaScreen> createState() => _SadaqaScreenState();
}

class _SadaqaScreenState extends State<SadaqaScreen> {
  List<Map<String, dynamic>> log = [];
  final amount = TextEditingController(), note = TextEditingController();

  @override
  void initState() {
    super.initState();
    Store.get('sadaqa', []).then((v) => setState(() => log = [for (final e in v) Map<String, dynamic>.from(e)]));
  }

  @override
  Widget build(BuildContext context) {
    final total = log.fold<double>(0, (a, e) => a + (e['a'] as num).toDouble());
    return FeaturePage(
      title: 'بنك الصدقات',
      image: 'assets/bg/maghrib.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Glass(
          radius: 24,
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('اتصدّقت لحد دلوقتي', style: SK.t(12.5, c: SK.text3)), Text(total.toStringAsFixed(0), style: SK.t(38, w: FontWeight.w200, c: SK.candle))])),
            SizedBox(width: 150, child: Text('«ما نقصت صدقة من مال» · رواه مسلم', style: SK.t(12, c: SK.text2, h: 1.6))),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Glass(radius: 16, padding: const EdgeInsets.symmetric(horizontal: 12), child: TextField(controller: amount, keyboardType: TextInputType.number, style: SK.t(15), decoration: InputDecoration(border: InputBorder.none, hintText: 'المبلغ', hintStyle: SK.t(14, c: SK.text3))))),
          const SizedBox(width: 8),
          Expanded(flex: 2, child: Glass(radius: 16, padding: const EdgeInsets.symmetric(horizontal: 12), child: TextField(controller: note, style: SK.t(15), decoration: InputDecoration(border: InputBorder.none, hintText: 'لمين / ملاحظة', hintStyle: SK.t(14, c: SK.text3))))),
        ]),
        const SizedBox(height: 8),
        PearlButton('سجّل الصدقة', onTap: () {
          final a = double.tryParse(amount.text);
          if (a == null) return;
          HapticFeedback.mediumImpact();
          setState(() => log.insert(0, {'a': a, 'n': note.text, 'd': DateTime.now().toIso8601String().substring(0, 10)}));
          amount.clear();
          note.clear();
          Store.put('sadaqa', log);
        }),
        const SizedBox(height: 12),
        if (log.isNotEmpty)
          _rowCard([
            for (final e in log.take(50))
              SizedBox(height: 52, child: Row(children: [Expanded(child: Text((e['n'] as String).isEmpty ? 'صدقة' : e['n'], style: SK.t(14.5))), Text('${e['a']}', style: SK.t(14.5, c: SK.candle)), const SizedBox(width: 10), Text(e['d'], style: SK.t(11, c: SK.text3))])),
          ]),
      ]),
    );
  }
}

/// 1 صفحة واحدة · 2 صفحتين · 3–10 صفحات · 11+ صفحة
String pagesAr(int n) => switch (n) {
      1 => 'صفحة واحدة',
      2 => 'صفحتين',
      <= 10 => '${arabicDigits(n)} صفحات',
      _ => '${arabicDigits(n)} صفحة',
    };

/// Called by the readers when you reach the end of the mushaf: celebrates once per khatma.
Future<void> maybeCelebrateKhatma(BuildContext context) async {
  final p = await KhatmaPlan.load();
  if (p == null || p.celebrated || !context.mounted) return;
  await p.markFinished();
  if (!context.mounted) return;
  HapticFeedback.heavyImpact();
  await Navigator.push(context, MaterialPageRoute(builder: (_) => KhatmaDoneScreen(plan: p)));
}
