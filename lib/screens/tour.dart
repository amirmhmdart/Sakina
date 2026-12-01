import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../services/notify.dart';
import '../services/updates.dart' show kPlayStore;
import '../theme.dart';
import '../widgets/ico.dart';

/// «جولة في سكينة»: everything the app does, old and new, one calm page each: what it is, what it
/// gives you, how to use it well, and whether you need it. Opens once after the welcome; again from «عن سكينة».
class TourScreen extends StatefulWidget {
  const TourScreen({super.key});
  @override
  State<TourScreen> createState() => _TourScreenState();

  /// True while the tour is on screen: the notifications question waits for it to end.
  static bool open = false;

  static Future<void> showOnce(BuildContext context) async {
    if (Settings.I.tourSeen) return;
    Settings.I.tourSeen = true;
    await Settings.I.save();
    if (!context.mounted) return;
    open = true;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const TourScreen()));
    open = false;
    // asked here, once the tour is over, instead of on top of its first page
    if (!await Notify.notificationsOk()) await Notify.requestNotifications();
  }
}

class _Step {
  const _Step(this.icon, this.title, this.what, this.how, this.need);
  final String icon, title, what, how, need;
}

const _steps = [
  _Step(
    'today',
    'اليوم',
    'الصلاة الجاية والعدّ التنازلي، ومواقيت اليوم كله محسوبة على موبايلك من غير نت، ومطابقة لمواقيت المصلّي.',
    'دوس على أيقونة الصوت جنب كل صلاة عشان تختار: أذان كامل، قصير، تنبيه، أو صامت. ودوس على الدايرة بعد ما تصلّي.',
    'لكل الناس.',
  ),
  _Step(
    'bell',
    'الأذان',
    'الأذان بيظهر كإشعار عائم فوق أي حاجة: دوس عليه يفتح شاشة الأذان، اسحبه يسكت. ليه صوت لوحده، ويقدر يشتغل في الصامت.',
    'من «المزيد ← الأذان» اختار صوته وعلوّه، وشغّل «فكّرني قبل الأذان» عشان تلحق تتوضّى.',
    'لو عايز الأذان يوصلك في وقته حتى والموبايل في إيدك.',
  ),
  _Step(
    'bellOff',
    'وقّف الأذان من غير ما تفتح',
    'زرار الصوت، أو اقلب الموبايل على وشّه، والأذان يقف. والشاشة بتطفي لوحدها بعد 15 ثانية عشان البطارية.',
    'من «المزيد ← الأذان» تختار الطرق اللي تناسبك، وتختار لكل صلاة مؤذن ودرجة صوت.',
    'لو بتكون في اجتماع أو مشغول.',
  ),
  _Step(
    'sound',
    'أصوات الأذان',
    'أكتر من 30 صوت: المصري، الحرمين، عبد الباسط، رفعت، أبو معاوية، وتقدر تختار أذان من ملفاتك.',
    'دوس ▶ تسمع قبل ما تختار. أصوات الفجر ليها قايمة لوحدها.',
    'لو بتحب صوت معيّن.',
  ),
  _Step(
    'quran',
    'القرآن والمصحف',
    'بخط مصحف المدينة المطبوع، صفحات زي المصحف الورقي تقلّب يمين وشمال. نهاري أو ليلي، وكبّر الخط على مزاجك.',
    'دوس على أي آية: «افهمها» للتفسير ومعاني الكلمات وسبب النزول، «استمع» للتلاوة. المشغّل بيظهر بس لما تحتاجه.',
    'لكل الناس.',
  ),
  _Step('bookmark', 'بيفتكر وقفت فين', 'سكينة بتحفظ آخر آية وقفت عندها، وبترجّعك لها بالظبط.', 'اقرا عادي، وارجع من «كمّل القراية» في القرآن أو من الويدجت.', 'لو بتقرا على فترات.'),
  _Step(
    'book',
    'الختمة',
    'ختمة بتمشي مع قرايتك لوحدها: وردك النهارده، ونجمة لكل جزء، ودعاء الختم لما تخلّص.',
    'اختار مدتها: أسبوع، شهر، أو «على قدّك» بعدد الأيام أو الأجزاء.',
    'لو عايز تختم بانتظام.',
  ),
  _Step('shield', 'الأذكار والأدعية', 'من حصن المسلم والقرآن، وكل ذكر مكتوب جنبه مصدره.', 'دوس في أي حتة عشان تعدّ، وبينقلك للي بعده لوحده، أو اسحب يمين وشمال. ومن «Aa» كبّر الخط وخليه عريض. وتقدر تضيف «أذكاري» الخاصة بيك.', 'لكل الناس.'),
  _Step(
    'wand',
    'التخصيص',
    kPlayStore
        ? '20 لوحة للسما أو «سمايا» تختار لوحة لكل صفحة، وتعتيم للخلفية، ولون زخارف المصحف، والتلاوة المتصلة، ووضع الحفظ، وتحدّي الفجر.'
        : '20 لوحة للسما أو «سمايا» تختار لوحة لكل صفحة، وتعتيم للخلفية، ولون زخارف المصحف، والتلاوة المتصلة، ووضع الحفظ، وتحدّي الفجر، وأذكار على جنب الشاشة.',
    'من «المزيد ← التخصيص». كل حاجة فيه مقفولة من الأول، شغّل اللي يناسبك.',
    'لو عايز سكينة على مزاجك.',
  ),
  _Step('qibla', 'القبلة', 'البوصلة بتشاور على مكة من الشمال الحقيقي، وبتهتز لما تبقى في الاتجاه.', 'امسك الموبايل مفرود، ولو الاتجاه مش مظبوط حرّكه على شكل 8.', 'وقت ما تكون في مكان جديد.'),
  _Step('circle', 'على الساعة', 'لو عندك ساعة Wear OS (زي Galaxy Watch 4 وأحدث): الأذان على إيدك، و«صلّيت»، والسبحة، والأذكار، والقبلة.', 'خطوات التسطيب في «عن سكينة».', 'لو عندك ساعة ذكية Wear OS.'),
];

class _TourScreenState extends State<TourScreen> {
  final pc = PageController();
  int i = 0;

  @override
  Widget build(BuildContext context) {
    final last = i == _steps.length - 1;
    return Scaffold(
      body: Stack(
        children: [
          // a different painting behind each step, crossfading as you go
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 700),
              child: Image.asset(
                'assets/sky/v2/p${const [3, 11, 12, 14, 15, 6, 13, 2, 7, 1, 17, 9, 5][i % 13].toString().padLeft(2, '0')}.webp',
                key: ValueKey(i),
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text('تخطّي', style: SK.t(14, c: SK.text2)),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: pc,
                    itemCount: _steps.length,
                    onPageChanged: (v) => setState(() => i = v),
                    itemBuilder: (_, k) {
                      final s = _steps[k];
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(20, 150, 20, 0),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: Glass(
                            radius: 28,
                            padding: const EdgeInsets.all(22),
                            tint: const Color(0xCC1A0F2A),
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      LilacGlass(
                                        radius: 14,
                                        padding: const EdgeInsets.all(10),
                                        child: Ico(s.icon, size: 22, color: SK.lilacSoft),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(s.title, style: SK.t(24, w: FontWeight.w300)),
                                      ),
                                      Text('${k + 1}/${_steps.length}', style: SK.t(12, c: SK.text3)),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  Text(s.what, style: SK.t(15.5, h: 1.75)),
                                  const SizedBox(height: 14),
                                  Text('تستخدمه إزاي', style: SK.t(12, c: SK.candle)),
                                  const SizedBox(height: 4),
                                  Text(s.how, style: SK.t(14, c: SK.text2, h: 1.75)),
                                  const SizedBox(height: 14),
                                  Text('محتاجه؟', style: SK.t(12, c: SK.lilac)),
                                  const SizedBox(height: 4),
                                  Text(s.need, style: SK.t(14, c: SK.text2, h: 1.6)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Row(
                    children: [
                      for (var k = 0; k < _steps.length; k++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          margin: const EdgeInsets.symmetric(horizontal: 2.5),
                          width: k == i ? 18 : 6,
                          height: 6,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), color: k == i ? SK.candle : Colors.white24),
                        ),
                      const Spacer(),
                      SizedBox(
                        width: 130,
                        child: PearlButton(
                          last ? 'يلا بينا' : 'التالي',
                          height: 48,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            last ? Navigator.pop(context) : pc.nextPage(duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
                          },
                        ),
                      ),
                    ],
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
