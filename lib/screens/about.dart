import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/settings.dart';
import '../services/audio.dart';
import '../main.dart' show frameMeter;
import '../theme.dart';
import 'tour.dart';
import '../widgets/ico.dart';
import 'features.dart';
import 'more.dart';

const appVersion = '1.0.5';

/// The developer's own links (the owner asked for these to be in the app).
class Dev {
  static const name = 'أمير محمد';
  static const role = 'Art Director · صمّم وطوّر سكينة';
  static const email = 'amir.dev.apps@gmail.com';
  static const instagram = 'https://www.instagram.com/amirmhmdart/';
  static const facebook = 'https://www.facebook.com/AmirMohamedArtX/';
}

Future<void> openLink(BuildContext context, Uri uri) async {
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('ماقدرناش نفتح الرابط', style: SK.t(13))));
  }
}

/// A pre-filled email: the subject says what it is, and a bug report carries the details we need.
Uri mailTo(String subject, {bool details = false}) {
  final s = Settings.I;
  final body = details
      ? '\n\n\n— تفاصيل تساعدنا (سيبها زي ما هي) —\nسكينة $appVersion\nالمدينة: ${s.city}\nطريقة الحساب: ${s.method}\nالقارئ: ${reciterById(s.reciter).name}'
      : '\n\n';
  return Uri(scheme: 'mailto', path: Dev.email, query: 'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}');
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget row(String icon, String title, String sub, VoidCallback onTap) => InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            height: 60,
            child: Row(children: [
              LilacGlass(radius: 12, padding: const EdgeInsets.all(8), child: Ico(icon, size: 17, color: SK.lilacSoft)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(title, style: SK.t(15)),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: SK.t(11.5, c: SK.text3)),
                ]),
              ),
              const Ico('fwd', size: 15, color: SK.text3),
            ]),
          ),
        );
    Widget group(List<Widget> rows) => Glass(
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) Container(decoration: BoxDecoration(border: i < rows.length - 1 ? const Border(bottom: BorderSide(color: SK.sep)) : null), child: rows[i]),
          ]),
        );
    Widget social(String icon, String tip, Uri uri) => Tooltip(
          message: tip,
          child: GestureDetector(
            onTap: () => openLink(context, uri),
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.06), border: Border.all(color: Colors.white.withValues(alpha: 0.14))),
              child: Center(child: Ico(icon, size: 20, color: SK.pearl)),
            ),
          ),
        );

    return FeaturePage(
      title: 'عن سكينة',
      image: 'assets/bg/isha.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // the app
        Column(children: [
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [SK.pearl, SK.lilac]).createShader(r),
            child: Image.asset('assets/brand/logo.png', width: 120),
          ),
          const SizedBox(height: 6),
          Text('مواقيت وقرآن وأذكار، بهدوء', style: SK.t(14, c: SK.text2)),
          GestureDetector(
            onLongPress: () => frameMeter.value = !frameMeter.value, // the hidden frame meter
            child: Text('الإصدار ${arabicDigitsStr(appVersion)}', style: SK.t(12, c: SK.text3)),
          ),
        ]),
        const SizedBox(height: 18),
        // the promise
        Glass(
          radius: 22,
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, t) in [
              ('shield', 'من غير إعلانات، ولا هيبقى فيه'),
              ('lock', 'من غير تتبّع: مواقيتك وسجلّك على موبايلك'),
              ('cloud', 'الحساب اختياري، بس عشان تنقل سجلّك'),
              ('quran', 'نص المصحف وخطّه من مجمع الملك فهد'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [Ico(i, size: 17, color: SK.candle), const SizedBox(width: 10), Expanded(child: Text(t, style: SK.t(13.5)))]),
              ),
          ]),
        ),
        const SizedBox(height: 18),
        // the developer: small and warm, not a billboard
        Text('اللي عمل سكينة', style: SK.t(12, c: SK.text3)),
        const SizedBox(height: 8),
        Glass(
          radius: 24,
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [SK.candle, SK.lilac])),
                child: const CircleAvatar(radius: 30, backgroundImage: AssetImage('assets/brand/developer.jpg')),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(Dev.name, style: SK.t(19)),
                  Text(Dev.role, style: SK.t(12, c: SK.text3)),
                  const SizedBox(height: 2),
                  Text('صُنع في القاهرة، بحب', style: SK.t(12, c: SK.candle)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              social('instagram', 'Instagram', Uri.parse(Dev.instagram)),
              const SizedBox(width: 14),
              social('facebook', 'Facebook', Uri.parse(Dev.facebook)),
              const SizedBox(width: 14),
              social('mail', 'Email', mailTo('سكينة · رسالة')),
            ]),
          ]),
        ),
        const SizedBox(height: 18),
        Text('اعرف سكينة', style: SK.t(12, c: SK.text3)),
        const SizedBox(height: 8),
        group([
          row('star', 'جولة في سكينة', 'كل حاجة في الأبلكيشن وفايدتها، في دقيقتين', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TourScreen()))),
          row('circle', 'سكينة على الساعة', 'إزاي تسطّبها على ساعة Samsung أو أي ساعة Wear OS', () => _watch(context)),
        ]),
        const SizedBox(height: 18),
        Text('رأيك يفرق', style: SK.t(12, c: SK.text3)),
        const SizedBox(height: 8),
        group([
          row('bulb', 'اقترح فكرة', 'أي حاجة نفسك تبقى في سكينة', () => openLink(context, mailTo('سكينة · اقتراح'))),
          row('bug', 'بلّغ عن مشكلة', 'هنبعت معاها تفاصيل تساعدنا نصلّحها', () => openLink(context, mailTo('سكينة · مشكلة', details: true))),
          row('share', 'شارك سكينة', 'الدال على الخير كفاعله', shareApp),
        ]),
        const SizedBox(height: 18),
        Text('المصادر', style: SK.t(12, c: SK.text3)),
        const SizedBox(height: 8),
        group([
          row('quran', 'نص القرآن وخطّه', 'مجمع الملك فهد لطباعة المصحف الشريف', () => openLink(context, Uri.parse('https://qurancomplex.gov.sa'))),
          row('headphones', 'التلاوات', 'mp3quran.net · everyayah.com', () => openLink(context, Uri.parse('https://mp3quran.net'))),
          row('shield', 'الأذكار', 'حصن المسلم · hisnmuslim.com', () => openLink(context, Uri.parse('https://www.hisnmuslim.com'))),
          row('translate', 'الترجمة الإنجليزية', 'Sahih International · alquran.cloud', () => openLink(context, Uri.parse('https://alquran.cloud'))),
          row('book', 'التفسير ومعاني الكلمات وأسباب النزول', 'الموسوعة القرآنية · quranpedia.net', () => openLink(context, Uri.parse('https://quranpedia.net'))),
          row('sound', 'أصوات الأذان', 'praytimes.org · aladhan.com · prayertime.live', () => openLink(context, Uri.parse('https://aladhan.com'))),
          row('calc', 'أسعار الذهب والعملات', 'gold-api.com · Rates By Exchange Rate API', () => openLink(context, Uri.parse('https://www.exchangerate-api.com'))),
          row('pin', 'أسماء الأماكن', 'GeoNames · geonames.org (CC BY 4.0)', () => openLink(context, Uri.parse('https://www.geonames.org'))),
          row('info', 'سياسة الخصوصية', 'إيه اللي بنحفظه، وفين', () => _privacy(context)),
        ]),
        const SizedBox(height: 18),
        Center(child: Text('سكينة ${arabicDigitsStr(appVersion)} · من غير إعلانات، ومن غير تتبّع', style: SK.t(11, c: SK.text3))),
      ]),
    );
  }

  /// Installing the watch app on a Galaxy Watch (or any Wear OS 3+ watch), step by step.
  void _watch(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
          child: Sheet(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
            child: Flexible(
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('سكينة على الساعة', style: SK.t(22, w: FontWeight.w300)),
                  const SizedBox(height: 6),
                  Text('لساعات Wear OS 3 وأحدث: Galaxy Watch 4 و5 و6 و7 وUltra، وPixel Watch وغيرها. سكينة لازم تكون على الموبايل الأول.', style: SK.t(13.5, c: SK.text2, h: 1.7)),
                  const SizedBox(height: 14),
                  for (final (n, h, b) in const [
                    ('1', 'شغّل خيارات المطوّر على الساعة', 'الإعدادات ← حول الساعة ← البرامج ← اضغط على «إصدار البرنامج» 5 مرات.'),
                    ('2', 'شغّل التصحيح اللاسلكي', 'الإعدادات ← خيارات المطوّر ← شغّل «تصحيح ADB» و«التصحيح اللاسلكي». خلّي الساعة والكمبيوتر على نفس الواي فاي.'),
                    ('3', 'نزّل ملف الساعة', 'من صفحة سكينة على GitHub (Releases) نزّل الملف اللي اسمه ‎…-watch.apk‎ على الكمبيوتر.'),
                    ('4', 'اربط وسطّب', 'من «التصحيح اللاسلكي» ← «إقران جهاز جديد»، وعلى الكمبيوتر اكتب:\nadb pair IP:PORT CODE\nadb connect IP:PORT\nadb install Sakina-watch.apk'),
                    ('5', 'خلاص', 'سكينة هتظهر في تطبيقات الساعة. الأذان والمواقيت و«صلّيت» بيتزامنوا مع الموبايل لوحدهم.'),
                  ]) ...[
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      LilacGlass(radius: 999, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3), child: Text(n, style: SK.t(13, c: SK.lilacSoft))),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(h, style: SK.t(15, c: SK.candle)),
                          const SizedBox(height: 3),
                          Text(b, style: SK.t(13.5, c: SK.text2, h: 1.7)),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 12),
                  ],
                  GlassButton('افتح صفحة التحميل', onTap: () => openLink(context, Uri.parse('https://github.com/amirmhmdart/Sakina/releases/latest'))),
                ]),
              ),
            ),
          ),
        ),
      );

  void _privacy(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
          child: Sheet(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
            child: Flexible(
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('سياسة الخصوصية', style: SK.t(22, w: FontWeight.w300)),
                  const SizedBox(height: 12),
                  for (final (h, b) in [
                    ('على موبايلك بس', 'موقعك، ومواقيتك، وسجل صلواتك، والختمة، والآيات المحفوظة، والإعدادات، كلها محفوظة على موبايلك.'),
                    ('الحساب (اختياري)', 'لو دخلت بحساب Google، بنحفظ نسخة من السجل ده بس على Firebase باسم حسابك، عشان ترجّعه على موبايل تاني. محدش غيرك يقدر يشوفها، وتقدر تمسحها في أي وقت من البروفايل.'),
                    ('الموقع', 'بنستخدمه عشان نحسب المواقيت والقبلة على الموبايل نفسه. مش بنبعته لأي حد.'),
                    ('الصوت والإنترنت', 'التلاوات والتفسير وأصوات الأذان بتتحمّل من مصادرها المذكورة. مفيش إعلانات ولا أدوات تتبّع.'),
                    ('التحديثات', 'سكينة بيسأل GitHub عن آخر إصدار مرتين في اليوم بالكتير، من غير ما يبعت أي حاجة عنك. وتقدر تقفل ده من الإعدادات.'),
                    ('تواصل', Dev.email),
                  ]) ...[
                    Text(h, style: SK.t(15, c: SK.candle)),
                    const SizedBox(height: 4),
                    Text(b, style: SK.t(13.5, c: SK.text2, h: 1.7)),
                    const SizedBox(height: 12),
                  ],
                ]),
              ),
            ),
          ),
        ),
      );
}

String arabicDigitsStr(String s) => s; // interface numbers are 0–9
