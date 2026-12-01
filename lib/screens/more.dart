import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/prayer.dart';
import '../data/quran.dart';
import '../data/settings.dart';
import '../theme.dart';
import '../widgets/backdrop.dart';
import '../widgets/ico.dart';
import '../widgets/quran_text.dart';
import '../widgets/living_bg.dart';
import 'about.dart';
import 'adhan_voices.dart';
import 'features.dart';
import 'hisn.dart';
import 'home.dart';
import 'profile.dart';
import 'quran_screens.dart';
import 'settings_screen.dart';
import 'whats_new.dart';
import '../services/updates.dart' show kPlayStore;

class MoreTab extends StatefulWidget {
  const MoreTab({super.key});
  @override
  State<MoreTab> createState() => _MoreTabState();
}

/// More: three things up front (khatma with today's wird, saved ayat, qada), then calm lists.
class _MoreTabState extends State<MoreTab> with TabRevisit {
  @override
  void onRevisit() => _load();

  KhatmaPlan? plan;
  int page = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await QuranMeta.load();
    final m = await ReadMark.load();
    final pl = await KhatmaPlan.load();
    final pg = m == null ? 1 : QuranMeta.pageOf(m.s, m.a);
    await pl?.sync(pg);
    if (mounted) {
      setState(() {
        plan = pl;
        page = pg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    void push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w)).then((_) => _load());
    final s = Settings.I;
    final qada = s.qada.fold(0, (a, b) => a + b);
    final groups = [
      ('عبادتك', [
        ('beads', 'التسبيح', 'عدّاد حر', () => push(const TasbihScreen())),
        ('hands', 'الدعاء', 'حسب المناسبة', () => push(const DuaScreen())),
        ('check', 'طاعاتك', 'اليوم', () => push(const DeedsScreen())),
        ('cal', 'الجدول الشهري', 'مواقيت الشهر', () => push(const MonthlyScreen())),
      ]),
      ('خدمات', [
        ('car', 'المسافر', 'القصر والجمع', () => push(const TravelerScreen())),
        ('calc', 'الزكاة', 'حاسبة', () => push(const ZakatScreen())),
        ('heart', 'الصدقات', 'سجلّك', () => push(const SadaqaScreen())),
      ]),
      ('الإعدادات', [
        ('user', 'البروفايل', s.name.isEmpty ? 'حسابك' : s.name, () => push(const ProfileScreen())),
        ('sound', 'أصوات الأذان', voiceTitle(s.adhanVoice), () => push(const AdhanVoicesScreen())),
        ('bell', 'الأذان', 'والإقامة والتذكير', () => push(const AlertsSettings())),
        ('sliders', 'الحساب', 'الطريقة والتعديل', () => push(const CalcSettings())),
        ('pin', 'الموقع', s.city, () => push(const LocationSettings())),
        ('star', 'التخصيص', 'الشكل والإضافات', () => push(const CustomizeSettings())),
        if (!kPlayStore) ('download', 'التحديثات', 'دوّر على نسخة جديدة وحدّث من هنا', () => checkUpdatesNow(context)),
        ('info', 'عن سكينة', 'المطوّر والتواصل', () => push(const AboutScreen())),
      ]),
    ];
    Widget tile(String icon, String title, String sub, String big, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: Glass(
              radius: 22,
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Ico(icon, size: 20, color: SK.lilac), const Spacer(), Text(big, style: SK.t(22, w: FontWeight.w300))]),
                const SizedBox(height: 10),
                Text(title, style: SK.t(15, w: FontWeight.w500)),
                Text(sub, style: SK.t(11.5, c: SK.text3), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ),
        );
    return TabPage(
      image: 'assets/bg/isha.jpg',
      sheet: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('المزيد', style: SK.t(26, w: FontWeight.w300)),
        const SizedBox(height: 14),
        if (plan != null)
          KhatmaCard(plan: plan!, page: page, onTap: () => push(const KhatmaScreen()))
        else
          GestureDetector(
            onTap: () => push(const KhatmaScreen()),
            child: LilacGlass(
              radius: 24,
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Ico('book', size: 24, color: SK.lilacSoft),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('ابدأ ختمة', style: SK.t(18)),
                    Text('بتمشي لوحدها مع قرايتك، ووردك كل يوم جاهز', style: SK.t(12, c: SK.lilacSoft)),
                  ]),
                ),
                Ico('fwd', size: 18, color: SK.lilacSoft),
              ]),
            ),
          ),
        const SizedBox(height: 10),
        Row(children: [
          tile('bookmark', 'محفوظاتي', 'الآيات اللي حفظتها', arabicDigits(s.ayahBookmarks.length), () => push(const SavedAyatScreen())),
          const SizedBox(width: 10),
          tile('loop', 'القضاء', qada == 0 ? 'مفيش عليك قضاء' : 'صلوات فاضلة', arabicDigits(qada), () => push(const QadaScreen())),
        ]),
        for (final g in groups) ...[
          Padding(padding: const EdgeInsets.fromLTRB(8, 18, 8, 8), child: Text(g.$1, style: SK.t(12, c: SK.text3))),
          Glass(
            radius: 22,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(children: [
              for (var i = 0; i < g.$2.length; i++)
                InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    g.$2[i].$4();
                  },
                  child: Container(
                    height: 56,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(border: i < g.$2.length - 1 ? const Border(bottom: BorderSide(color: SK.sep)) : null),
                    child: Row(children: [
                      Ico(g.$2[i].$1, size: 19, color: SK.lilac),
                      const SizedBox(width: 12),
                      Text(g.$2[i].$2, style: SK.t(15)),
                      const Spacer(),
                      Flexible(child: Text(g.$2[i].$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: SK.t(12, c: SK.text3))),
                      const SizedBox(width: 6),
                      const Ico('fwd', size: 14, color: SK.text3),
                    ]),
                  ),
                ),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        Glass(
          radius: 22,
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            const Ico('shield', size: 22, color: SK.candle),
            const SizedBox(width: 12),
            Expanded(child: Text('سكينة من غير إعلانات، ومن غير أي SDK بيجمع بياناتك. موقعك وسجلّك على موبايلك وبس.', style: SK.t(12.5, c: SK.text2, h: 1.6))),
          ]),
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            'نص القرآن وخطّه: مجمع الملك فهد لطباعة المصحف الشريف\nالأذان: praytimes.org · aladhan.com · prayertime.live\nالتلاوات: mp3quran.net · everyayah.com · الأذكار: hisnmuslim.com\nأسماء الأماكن: geonames.org',
            style: SK.t(10, c: SK.text3, h: 1.6),
            textAlign: TextAlign.center,
          ),
        ),
      ]),
    );
  }
}

/// Every ayah you saved, in the mushaf hand; tap to open it in place, remove with one tap.
class SavedAyatScreen extends StatefulWidget {
  const SavedAyatScreen({super.key});
  @override
  State<SavedAyatScreen> createState() => _SavedAyatScreenState();
}

class _SavedAyatScreenState extends State<SavedAyatScreen> {
  List<Surah> all = [];

  @override
  void initState() {
    super.initState();
    Quran.load().then((v) => mounted ? setState(() => all = v) : null);
  }

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    final keys = s.ayahBookmarks.toList()
      ..sort((x, y) {
        final a = x.split(':').map(int.parse).toList(), b = y.split(':').map(int.parse).toList();
        return a[0] != b[0] ? a[0] - b[0] : a[1] - b[1];
      });
    return FeaturePage(
      title: 'محفوظاتي',
      image: 'assets/bg/quran.jpg',
      child: all.isEmpty
          ? const SizedBox(height: 120)
          : keys.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 30),
                  child: Column(children: [
                    Ico('bookmark', size: 30, color: SK.lilac),
                    const SizedBox(height: 12),
                    Text('لسه مفيش آيات محفوظة', style: SK.t(16)),
                    const SizedBox(height: 4),
                    Text('اضغط على أي آية وانت بتقرا، واختار "احفظ"', style: SK.t(12.5, c: SK.text3)),
                  ]),
                )
              : Column(children: [
                  for (final k in keys)
                    Builder(builder: (_) {
                      final p = k.split(':').map(int.parse).toList();
                      final su = all[p[0] - 1];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GestureDetector(
                          onTap: () => openSurah(context, su.n, ayah: p[1]),
                          child: Glass(
                            radius: 22,
                            padding: const EdgeInsets.fromLTRB(16, 10, 8, 12),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Row(children: [
                                Text('سورة ${su.name} · الآية ${arabicDigits(p[1])}', style: SK.t(12.5, c: SK.candle)),
                                const Spacer(),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'شيل من المحفوظات',
                                  onPressed: () {
                                    s.ayahBookmarks.remove(k);
                                    s.save();
                                    setState(() {});
                                  },
                                  icon: const Ico('close', size: 16, color: SK.text3),
                                ),
                              ]),
                              QuranAyah(su.n, p[1], fallback: su.ayat[p[1] - 1], maxLines: 3, size: 21),
                            ]),
                          ),
                        ),
                      );
                    }),
                ]),
    );
  }
}

/// Simple sub-page scaffold used by More's features.
class FeaturePage extends StatelessWidget {
  const FeaturePage({super.key, required this.title, required this.image, required this.child});
  final String title;
  final String image;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final sc = ScrollController();
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: LivingBackground(image: image, scroll: sc, orbAt: top + 80)),
        CustomScrollView(controller: sc, physics: const BouncingScrollPhysics(), slivers: [
          SliverToBoxAdapter(child: SizedBox(height: math.max(top + 64, Backdrop.horizonY(MediaQuery.sizeOf(context))))),
          // the same as the main pages: content floats on the painting from the one fixed line
          SliverToBoxAdapter(child: Sheet(skyEdge: true, padding: const EdgeInsets.fromLTRB(16, 10, 16, 60), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(title, style: SK.t(26, w: FontWeight.w300)), const SizedBox(height: 12), child]))),
          SliverFillRemaining(hasScrollBody: false, child: Container(color: const Color(0x99160C24))),
        ]),
        TopScrim(controller: sc),
        Positioned(top: top + 10, right: 16, child: HeaderChip(onTap: () => Navigator.pop(context), child: const Ico('back', size: 18))),
      ]),
    );
  }
}

class QadaScreen extends StatefulWidget {
  const QadaScreen({super.key});
  @override
  State<QadaScreen> createState() => _QadaScreenState();
}

class _QadaScreenState extends State<QadaScreen> {
  static const names = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
  @override
  Widget build(BuildContext context) {
    final q = Settings.I.qada;
    final total = q.fold(0, (a, b) => a + b);
    void set(int i, int d) {
      HapticFeedback.selectionClick();
      setState(() => q[i] = (q[i] + d).clamp(0, 99999));
      Settings.I.save();
    }

    return FeaturePage(
      title: 'قضاء الصلوات',
      image: 'assets/bg/fajr.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Glass(
          radius: 24,
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('فاضل عليك', style: SK.t(13, c: SK.text2)), Text('$total', style: SK.t(40, w: FontWeight.w200))]),
            const Spacer(),
            SizedBox(width: 160, child: Text(total == 0 ? 'ربنا يتقبل.' : 'لو قضيت فرض مع كل صلاة، هتخلص في حوالي ${(total / 5).ceil()} يوم.', style: SK.t(12.5, c: SK.text2, h: 1.6))),
          ]),
        ),
        const SizedBox(height: 12),
        Glass(
          radius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(children: [
            for (var i = 0; i < 5; i++)
              Container(
                height: 58,
                decoration: BoxDecoration(border: i < 4 ? const Border(bottom: BorderSide(color: SK.sep)) : null),
                child: Row(children: [
                  Text(names[i], style: SK.t(15.5)),
                  const Spacer(),
                  IconButton(onPressed: () => set(i, -1), icon: const Ico('minus', size: 18)),
                  SizedBox(width: 40, child: Text('${q[i]}', textAlign: TextAlign.center, style: SK.t(17))),
                  IconButton(onPressed: () => set(i, 1), icon: Ico('plus', size: 18, color: SK.lilac)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        PearlButton('قضيت فرض دلوقتي', onTap: () {
          final i = q.indexWhere((v) => v > 0);
          if (i >= 0) set(i, -1);
        }),
      ]),
    );
  }
}

class MonthlyScreen extends StatelessWidget {
  const MonthlyScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = [for (var i = 0; i < 30; i++) DateTime(now.year, now.month, now.day).add(Duration(days: i))];
    String t(DateTime d) => '${d.hour % 12 == 0 ? 12 : d.hour % 12}:${two(d.minute)}';
    return FeaturePage(
      title: 'الجدول الشهري',
      image: 'assets/bg/dhuhr.jpg',
      child: Glass(
        radius: 22,
        padding: const EdgeInsets.all(8),
        child: Column(children: [
          Row(children: [for (final h in ['اليوم', 'الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء']) Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(h, textAlign: TextAlign.center, style: SK.t(11.5, c: SK.text3))))]),
          for (final d in days)
            Container(
              decoration: BoxDecoration(color: d.day == now.day ? SK.lilac.withValues(alpha: 0.14) : null, borderRadius: BorderRadius.circular(10), border: const Border(top: BorderSide(color: SK.sep))),
              child: Row(children: [
                Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: Text('${d.day}/${d.month}', textAlign: TextAlign.center, style: SK.t(12.5)))),
                for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) Expanded(child: Text(t(PrayerEngine.forDate(d).times[p]!), textAlign: TextAlign.center, style: SK.t(12.5, c: SK.text2))),
              ]),
            ),
        ]),
      ),
    );
  }
}
