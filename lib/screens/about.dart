import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/settings.dart';
import '../services/audio.dart';
import '../services/app_version.dart';
import '../main.dart' show frameMeter;
import '../theme.dart';
import 'tour.dart';
import '../services/updates.dart' show kGitHubStore;
import '../widgets/ico.dart';
import 'features.dart';
import 'more.dart';

String get _versionLabel {
  final version = AppVersion.installed;
  return version == null ? '' : ' ${arabicDigitsStr(version)}';
}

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
      ? '\n\n\n— تفاصيل تساعدنا (سيبها زي ما هي) —\nسكينة ${AppVersion.installed ?? 'الإصدار غير متاح'}\nالمدينة: ${s.city}\nطريقة الحساب: ${s.method}\nالقارئ: ${reciterById(s.reciter).name}'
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
            child: Text('الإصدار${_versionLabel.isEmpty ? ' غير متاح' : _versionLabel}', style: SK.t(12, c: SK.text3)),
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
              ('lock', 'من غير تتبّع، وسجلّك عندك'),
              ('cloud', 'الحساب اختياري، لنقل سجلّك بس'),
              ('quran', 'المصحف من مجمع الملك فهد'),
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
                  Text('صُنع في القاهرة بحبّ', style: SK.t(12, c: SK.candle)),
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
          row('star', 'جولة في سكينة', 'كل حاجة في الأبلكيشن وفايدتها، في دقيقتين', () => TourScreen.show(context)),
          row('circle', 'سكينة على الساعة', 'مواقيت الصلاة والقرآن والأذكار على معصمك', () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const WatchOverview()))),
        ]),
        const SizedBox(height: 18),
        Text('رأيك يفرق', style: SK.t(12, c: SK.text3)),
        const SizedBox(height: 8),
        group([
          row('bulb', 'اقترح فكرة', 'أي حاجة نفسك تبقى في سكينة', () => openLink(context, mailTo('سكينة · اقتراح'))),
          row('bug', 'بلّغ عن مشكلة', 'هنبعت معاها تفاصيل تساعدنا نصلّحها', () => openLink(context, mailTo('سكينة · مشكلة', details: true))),
          row('share', 'شارك سكينة', 'رابط المتجر ودعوة الاختبار', () => shareApp(context)),
        ]),
        const SizedBox(height: 18),
        Text('المصادر', style: SK.t(12, c: SK.text3)),
        const SizedBox(height: 8),
        group([
          row('quran', 'نص القرآن', 'مجمع الملك فهد لطباعة المصحف الشريف', () => openLink(context, Uri.parse('https://qurancomplex.gov.sa'))),
          row('quran', 'خطوط صفحات المصحف', 'مقدّمة من Quran Foundation', () => openLink(context, Uri.parse('https://quran.foundation/'))),
          row('headphones', 'التلاوات', 'mp3quran.net · everyayah.com', () => openLink(context, Uri.parse('https://mp3quran.net'))),
          row('shield', 'الأذكار', 'حصن المسلم · hisnmuslim.com', () => openLink(context, Uri.parse('https://www.hisnmuslim.com'))),
          row('translate', 'الترجمة الإنجليزية', 'Sahih International · alquran.cloud', () => openLink(context, Uri.parse('https://alquran.cloud'))),
          row('book', 'التفسير ومعاني الكلمات وأسباب النزول', 'الموسوعة القرآنية · quranpedia.net', () => openLink(context, Uri.parse('https://quranpedia.net'))),
          row('sound', 'أصوات الأذان', 'PrayTimes · AlAdhan · PrayerTime', () => openLink(context, Uri.parse('https://aladhan.com'))),
          row('sound', 'أذان عاقب عزيز', 'Atcovi · CC BY-SA 4.0', () => openLink(context, Uri.parse('https://commons.wikimedia.org/wiki/File:The_Adhan_-_Muslim_Call_to_Prayer_-_Aaqib_Azeez.mp3'))),
          row('sound', 'أذان الفجر في مالمو', 'بسيم أزمي · المركز الإسلامي في مالمو · CC BY 3.0 · صوت من الفيديو', () => openLink(context, Uri.parse('https://commons.wikimedia.org/wiki/File:Eid_al-Fitr_Fajr_azan_at_Malm%C3%B6_Mosque_-_19_August_2012.webm'))),
          row('sound', 'دعاء بعد الأذان', 'بصوت الشيخ محمد متولي الشعراوي', () => openLink(context, Uri.parse('https://www.youtube.com/watch?v=chTHDXSfiPw'))),
          row('sound', 'دعاء الأذان · مشاري راشد العفاسي', 'خدمة العفاسي · أرشيف الإنترنت', () => openLink(context, Uri.https('archive.org', '/details/doaa-old'))),
          row('sound', 'دعاء الأذان · حصن المسلم', 'حصن المسلم · أذكار الأذان', () => openLink(context, Uri.https('www.hisnmuslim.com', '/api/ar/15.json'))),
          row('sound', 'آيات الرقية · مشاري راشد العفاسي', 'دار الإسلام · صدى ابن الخطاب', () => openLink(context, Uri.https('islamhouse.com', '/ar/audios/151560/'))),
          row('sound', 'آيات الرقية · سعد الغامدي', 'دار الإسلام · صدى ابن الخطاب', () => openLink(context, Uri.https('islamhouse.com', '/ar/audios/151561/'))),
          row('book', 'دليل التجويد', 'تحفة الأطفال والمقدمة الجزرية', () => openLink(context, Uri.parse('https://usul.ai/ar/t/al-muqaddima-al-jazariyya/64'))),
          row('quran', 'صفحات مصحف التجويد', 'دار المعرفة · رواية حفص عن عاصم', () => openLink(context, Uri.https('easyquran.com', '/ar/hafs-download-page/'))),
          row('calc', 'أسعار الذهب والعملات', 'gold-api.com · Rates By Exchange Rate API', () => openLink(context, Uri.parse('https://www.exchangerate-api.com'))),
          row('pin', 'أسماء الأماكن', 'GeoNames · geonames.org (CC BY 4.0)', () => openLink(context, Uri.parse('https://www.geonames.org'))),
          row('info', 'سياسة الخصوصية', 'إيه اللي بنحفظه، وفين', () => _privacy(context)),
        ]),
        const SizedBox(height: 18),
        Center(child: Text('سكينة$_versionLabel · من غير إعلانات، ومن غير تتبّع', style: SK.t(11, c: SK.text3))),
      ]),
    );
  }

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
                    if (kGitHubStore) ('التحديثات', 'سكينة بتسأل GitHub عن آخر إصدار مرتين في اليوم بالكتير، من غير ما تبعت أي حاجة عنك. وتقدر تقفل ده من الإعدادات.'),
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


class WatchOverview extends StatelessWidget {
  const WatchOverview({super.key});

  @override
  Widget build(BuildContext context) => FeaturePage(
    title: 'سكينة على الساعة',
    image: 'assets/bg/isha.jpg',
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('لساعات Wear OS 3 أو أحدث، ومنها Galaxy Watch وPixel Watch.', style: SK.t(14, c: SK.text2)),
      const SizedBox(height: 12),
      Glass(radius: 22, padding: const EdgeInsets.all(14), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('ثبّت سكينة على ساعتك', style: SK.t(17, c: SK.candle)),
          Text('افتح صفحة سكينة على Google Play واختر التثبيت على الساعة المتصلة المتوافقة.', style: SK.t(13, c: SK.text2)),
          const SizedBox(height: 8),
          PearlButton('افتح Google Play', onTap: () => openLink(context, Uri.parse(sakinaPlayUrl))),
          TextButton(onPressed: () => shareApp(context, watch: true), child: const Text('شارك نسخة الساعة')),
        ],
      )),
      const SizedBox(height: 12),
      const _WatchPreviews(),
    ]),
  );
}

class _WatchPreviews extends StatefulWidget {
  const _WatchPreviews();

  @override
  State<_WatchPreviews> createState() => _WatchPreviewsState();
}

class _WatchPreviewsState extends State<_WatchPreviews> {
  static const _previews = [
    ('الصلاة على معصمك', 'شوف الصلاة القادمة والوقت المتبقي وسجّل صلاتك من الساعة.', 'home'),
    ('القرآن ومتابعة القراءة', 'اقرأ من الساعة وارجع لآخر موضع محفوظ.', 'reader'),
    ('الأذكار والسبحة', 'افتح وردك والأدعية واستخدم العدّاد والسبحة.', 'adhkar'),
  ];

  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int page) => _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );

  @override
  Widget build(BuildContext context) {
    final (title, detail, _) = _previews[_page];
    return Glass(
      radius: 22,
      padding: const EdgeInsets.all(14),
      child: Column(children: [
        LayoutBuilder(builder: (_, constraints) {
          final diameter = constraints.maxWidth.clamp(0.0, 248.0).toDouble();
          return SizedBox.square(
            dimension: diameter,
            child: ClipOval(
              child: PageView.builder(
                controller: _pages,
                itemCount: _previews.length,
                onPageChanged: (page) => setState(() => _page = page),
                itemBuilder: (_, page) {
                  final (label, _, image) = _previews[page];
                  return Image.asset(
                    'assets/brand/wear/$image.png',
                    fit: BoxFit.cover,
                    semanticLabel: 'معاينة $label على الساعة',
                  );
                },
              ),
            ),
          );
        }),
        const SizedBox(height: 12),
        Text(title, style: SK.t(16, c: SK.candle)),
        const SizedBox(height: 4),
        Text(detail, textAlign: TextAlign.center, style: SK.t(13, c: SK.text2)),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
            tooltip: 'المعاينة السابقة',
            onPressed: _page > 0 ? () => _go(_page - 1) : null,
            icon: const Icon(Icons.navigate_before, textDirection: TextDirection.rtl),
          ),
          Text('${_page + 1} / ${_previews.length}', textDirection: TextDirection.ltr),
          IconButton(
            tooltip: 'المعاينة التالية',
            onPressed: _page < _previews.length - 1 ? () => _go(_page + 1) : null,
            icon: const Icon(Icons.navigate_next, textDirection: TextDirection.rtl),
          ),
        ]),
      ]),
    );
  }
}
