import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../services/notify.dart';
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

  /// From «عن سكينة» and the what's-new sheet: any time.
  static Future<void> show(BuildContext context) async {
    open = true;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const TourScreen()));
    open = false;
  }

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
  const _Step(this.icon, this.title, this.what, this.how, this.need, {required this.where, this.fresh = false});
  final String icon, title, what, how, need;

  /// Where it lives, in the app's own words, for whoever wants to go straight there.
  final String where;

  /// New in this version: a small «جديد» tag.
  final bool fresh;
}

const _steps = [
  _Step('today', 'اليوم', 'الصلاة القادمة وعدّاد تنازلي إليها، ومواقيت اليوم كله محسوبة على هاتفك نفسه دون إنترنت، بدقة الدقيقة.',
      'المس أيقونة الصوت بجوار كل صلاة لتختار: أذان كامل، أو قصير، أو تنبيه، أو صامت. والمس الدائرة بعد أن تصلّي. وفي أوقات النهي تظهر علامة صغيرة بعدّادها.', 'لكل أحد.',
      where: 'أول تبويب في الأسفل: «اليوم»'),
  _Step('gear', 'الإعدادات والبحث', 'الإعدادات متقسّمة للصلاة والقراءة والتخصيص والحساب.', 'اكتب كلمة زي الشعراوي أو منبّه الفجر. وفي «الجديد في سكينة» تقدر تراجع تفاصيل آخر ٣ إصدارات.', 'لكل مستخدم.', where: 'الترس في «اليوم» أو أول «المزيد»'),
  _Step('bell', 'الأذان', 'يظهر الأذان إشعارًا عائمًا فوق أي شيء، بصوت مستقل يعمل حتى في الوضع الصامت. وقبله جرس هادئ وثوانٍ معدودة، تكفي لإسكاته إن كنت في مكان لا يليق.',
      'من «الأذان» اختر الصوت ودرجته، ومن «لكل صلاة» حدّد التذكير وجرس البداية.', 'لمن يريد أن يدركه الأذان في وقته أينما كان.',
      where: '«الإعدادات» ← «الأذان»', fresh: true),
  _Step('bellOff', 'إيقاف الأذان دون فتح الهاتف', 'اختار إن أزرار الصوت تغيّر مستوى الأذان أو توقفه، أو فعّل الإيقاف بقلب الهاتف لو مستشعر الحركة متاح. وتنطفئ الشاشة وحدها بعد انتهاء الأذان حفاظًا على البطارية.',
      'من «الأذان» اختر الطرق التي تناسبك، وقناة الصوت (المنبّه أو الإشعارات أو الوسائط)، ونبضة الاهتزاز، ومؤذنًا ودرجة صوت لكل صلاة.', 'لمن يكون في اجتماع أو مشغولًا.',
      where: '«الإعدادات» ← «الأذان» ← «الصوت والتحكم»'),
  _Step('sound', 'أصوات الأذان', 'أكثر من 30 صوتًا: المصري، والحرمان، وعبد الباسط، ورفعت، وأبو معاوية، ويمكنك اختيار أذان من ملفاتك.',
      'اسمع قبل الاختيار وطبّق ملفك على كل الصلوات أو صلاة واحدة. وفي نفس الصفحة عاين أصوات الدعاء الجاهزة ومنها الشيخ الشعراوي، أو أضف تسجيلًا من جهازك. بعدها اختار الصوت أو النص فقط.', 'لمن يحب صوتًا بعينه.',
      where: '«الإعدادات» ← «الأذان» ← «الصوت والتحكم»'),
  _Step('sun', 'منبّه السَّحَر والفجر', 'منبّه شخصي مستقل قبل الأذان أو بعده أو قبل الشروق، وتذكير اختياري للضحى.',
      'اختار وقت المنبّه ونغمته. تقدر تضبط تذكير الضحى بعد الشروق بـ٢٥ أو ٣٠ دقيقة.', 'لمن يثقل عليه الاستيقاظ للفجر.',
      where: '«الإعدادات» ← «الأذان» ← «لكل صلاة» ← الفجر', fresh: true),
  _Step('check', '«صلّيت؟»', 'إن نسيت أن تعلّم صلاتك، تسألك سكينة بهدوء بعد الإقامة بربع ساعة، ويذكّرك الأذان التالي بما فاتك، وبعد العشاء بساعتين ملخّص يومك.',
      'المس «صلّيت ✓» من الإشعار نفسه أو من الساعة، أو «ذكّرني بعد 15 دقيقة».', 'لمن يريد متابعة صلواته دون عناء.',
      where: '«الإعدادات» ← «الإشعارات» ← «صلّيت؟»'),
  _Step('check', 'متابعة الصلاة', 'شوف عدد الصلوات اللي سجّلتها من الخمس وإجمالي سجلك.', 'علّم على الصلاة من اليوم أو الحساب. من شاشة اليوم تقدر ترجع للأيام السابقة وتحدّث السجل.', 'لو بتحب تتابع يومك.', where: '«حسابك» ← «متابعة الصلاة»'),
  _Step('bell', 'الإشعارات على قدر حاجتك', 'اضبط كيف يصلك الأذان، وفَعّل التذكيرات اللي تناسبك: الأذكار، والصلاة على النبي ﷺ، والكهف، و«صلّيت؟». كل إشعار يختفي وحده حين يمضي وقته.',
      'افتح «الإشعارات» وفعّل ما تحتاجه فقط، وحدّد أقصى عدد في اليوم وساعات الهدوء.', 'لمن يريد هاتفًا هادئًا وبطارية مرتاحة.',
      where: '«الإعدادات» ← «الإشعارات»', fresh: true),
  _Step('quran', 'القرآن والمصحف', 'بخط مصحف المدينة المطبوع، صفحاته كالمصحف الورقي تقلّبها يمينًا ويسارًا، أو تمرّرها رأسيًّا. نهاري أو ليلي، بحجم الخط الذي يريحك، وأكثر من 30 قارئًا.',
      'افتح «أرباع المصحف» للتنقّل. المس أي آية للتفسير أو الاستماع.', 'لكل أحد.',
      where: 'تبويب «القرآن» في الأسفل'),
  _Step('book', 'التجويد والمصحف الملوّن', 'دليل للأحكام وقارئ PDF اختياري بيعرض صفحات الملف الأصلية.', 'افتح «التجويد» من القرآن أو من ترس المصحف. نزّل PDF مرة واحدة أو افتح ملف من جهازك. كبّر الصفحات وقلّبها جوّه سكينة.', 'للي بيتعلّم أحكام التلاوة.', where: '«القرآن» ← «التجويد»'),
  _Step('bookmark', 'يحفظ موضع قراءتك', 'تحفظ سكينة آخر آية وقفت عندها ويعيدك إليها، ولك أن تضع علامة ثابتة بيدك.',
      'اضغط مطوّلًا على أي آية واختر «علّم وقفتي هنا»، وارجع إليها من «كمّل» أو من الـ widget.', 'لمن يقرأ على فترات.',
      where: 'تبويب «القرآن» ← «كمّل»'),
  _Step('book', 'الختمة', 'ختمة تسير مع قراءتك وحدها: وِرد اليوم، ونجمة لكل جزء، ودعاء الختم حين تتمّها.',
      'اختر مدتها: أسبوعًا، أو شهرًا، أو ما يناسبك بعدد الأيام أو الأجزاء.', 'لمن يريد أن يختم بانتظام.',
      where: '«القرآن» ← «الختمة»'),
  _Step('shield', 'الأذكار والأدعية', 'من حصن المسلم والقرآن، والرقية الشرعية كاملة، وكل ذكر بجواره مصدره. ويمكنك في السبحة أن تكتب ذكرًا من عندك وتعدّه.',
      'المس أي موضع لتعدّ. ومن مشغّل الرقية اختار قارئًا أو شغّل تسجيلًا من جهازك. ومن «Aa» كبّر الخط واجعله عريضًا.', 'لكل أحد.',
      where: 'تبويب «الأذكار» في الأسفل، والسبحة من «اليوم» ← «السبحة»'),
  _Step('qibla', 'القبلة', 'بوصلة تشير إلى مكة من الشمال الحقيقي، وتهتز حين تستقبلها.',
      'أمسك الهاتف مستويًا، وإن لم يستقم الاتجاه فحرّكه في الهواء على شكل رقم 8.', 'حين تكون في مكان جديد.',
      where: 'تبويب «القبلة» في الأسفل'),
  _Step('pin', 'المساجد القريبة', 'ابحث عن المساجد القريبة عبر خرائط Google.',
      'افتح «المزيد» ثم «المساجد القريبة».', 'لو بتدور على مسجد قريب.', where: '«المزيد» ← «المساجد القريبة»', fresh: true),
  _Step('pin', 'الموقع وطريقة الحساب', 'اختار موقعك أو مدينة يدويًا وطريقة حساب المواقيت المناسبة.', 'راجع المواقيت والطريقة والأذونات لو لاحظت فرق أو الأذان ما وصلش.', 'لو تنقّلت أو غيّرت بلدك.', where: '«الإعدادات» ← «الموقع» أو «مواقيت الصلاة»'),
  _Step('wand', 'المظهر', 'اختار سما حسب الوقت أو «سمايا» لتختار لوحة لكل صفحة. اضبط تعتيم الخلفية والحركة من نفس المكان.',
      'إعدادات القراءة والحفظ تلاقيها من تبويب القرآن.', 'لمن يريد سكينة على ذوقه.',
      where: '«الإعدادات» ← «المظهر»'),
  _Step('beads', 'السبحة العائمة', 'قمر صغير يبقى فوق أي تطبيق، تسبّح به وأنت تقرأ أو تتصفّح أو تنتظر. يمتلئ نورًا مع كل تسبيحة حتى تكتمل الدورة، وقبل الأذان بربع ساعة تحيط به حلقة تعدّ الوقت.',
      'لمسة = تسبيحة. ضغطة مطوّلة: تغيير الذكر، والهدف 33 أو 100 أو 1000، والصلاة القادمة، وإيقاف التلاوة. اسحبه إلى أي جانب، أو إلى ✕ أسفل الشاشة ليُغلق. وتُحسب تسبيحاته في عدّادك.', 'لمن يحب أن يذكر الله وهو منشغل بغيره.',
      where: 'السبحة ← «سبّح فوق أي تطبيق»، أو «الإعدادات» ← «الإضافات العائمة»', fresh: true),
  _Step('grid', 'الـ widgets', 'الصلاة القادمة، واليوم كله، والأذكار، والختمة، و«آية اليوم» على الشاشة الرئيسية. وبعد الأذان يبقى يذكّرك «أذّن منذ كذا» حتى تعلّم أنك صلّيت.',
      'اضغط مطوّلًا على الشاشة الرئيسية، ثم «widgets»، ثم سكينة. يظهر عدد الأيام المتتابعة في ويدجت «وِردك» و«ذكر الوقت».', 'لمن يريد المواقيت أمامه دون فتح التطبيق.',
      where: 'الشاشة الرئيسية للهاتف: ضغطة مطوّلة ← «widgets»'),
  _Step('circle', 'على الساعة', 'إن كانت لديك ساعة Wear OS (إصدار Wear OS 3 أو أحدث): الأذان على معصمك بصوت يضيء الشاشة، و«صلّيت»، والسبحة بأذكارك الخاصة، والأذكار، وأوقات النهي والشروق، والقبلة.',
      'اسحب يمين أو شمال على صور الساعة الدائرية في «عن سكينة»، ومن نفس الصفحة تقدر تفتح Google Play.', 'لمن لديه ساعة ذكية Wear OS.',
      where: '«الإعدادات» ← «عن سكينة والمساعدة» ← «سكينة على الساعة»', fresh: true),
];

class _TourScreenState extends State<TourScreen> {
  final pc = PageController();
  int i = 0;

  @override
  void dispose() {
    pc.dispose();
    super.dispose();
  }

  Future<void> _contents() async {
    final step = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .66,
        child: ListView.builder(
          itemCount: _steps.length,
          itemBuilder: (_, index) => ListTile(
            leading: Ico(_steps[index].icon, size: 20),
            title: Text(_steps[index].title),
            subtitle: Text(_steps[index].where),
            selected: i == index,
            onTap: () => Navigator.pop(context, index),
          ),
        ),
      )),
    );
    if (mounted && step != null && pc.hasClients) pc.jumpToPage(step);
  }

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
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  TextButton(onPressed: _contents, child: const Text('فهرس الجولة')),
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق الجولة')),
                ]),
                Expanded(
                  child: PageView.builder(
                    controller: pc,
                    itemCount: _steps.length,
                    onPageChanged: (v) => setState(() => i = v),
                    itemBuilder: (_, k) {
                      final s = _steps[k];
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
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
                                      if (s.fresh)
                                        Container(
                                          margin: const EdgeInsetsDirectional.only(end: 8),
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(color: SK.candle, borderRadius: BorderRadius.circular(10)),
                                          child: Text('جديد', style: SK.t(11, c: const Color(0xFF1A0F28))),
                                        ),
                                      Text('${k + 1}/${_steps.length}', style: SK.t(12, c: SK.text3)),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  // where it lives: one glance, then go
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: SK.candle.withValues(alpha: 0.10),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: SK.candle.withValues(alpha: 0.35)),
                                    ),
                                    child: Text.rich(TextSpan(children: [
                                      TextSpan(text: 'مكانها: ', style: SK.t(13, c: SK.candle)),
                                      TextSpan(text: s.where, style: SK.t(13, h: 1.6)),
                                    ])),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(s.what, style: SK.t(15.5, h: 1.75)),
                                  const SizedBox(height: 14),
                                  Text('كيف تستخدمه', style: SK.t(12, c: SK.candle)),
                                  const SizedBox(height: 4),
                                  Text(s.how, style: SK.t(14, c: SK.text2, h: 1.75)),
                                  const SizedBox(height: 14),
                                  Text('لمن؟', style: SK.t(12, c: SK.lilac)),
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
                      TextButton(onPressed: i == 0 ? null : () => pc.previousPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic), child: const Text('السابق')),
                      const Spacer(),
                      SizedBox(
                        width: 130,
                        child: PearlButton(
                          last ? 'هيّا نبدأ' : 'التالي',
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
