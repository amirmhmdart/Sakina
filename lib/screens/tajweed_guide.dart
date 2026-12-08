import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'more.dart';
import 'settings_screen.dart' show settingsLink;
import 'tajweed_pdf.dart';

class TajweedOverview extends StatelessWidget {
  const TajweedOverview({super.key});

  @override
  Widget build(BuildContext context) => FeaturePage(
    title: 'التجويد',
    image: 'assets/bg/isha.jpg',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('أحكام التجويد برواية حفص عن عاصم', style: SK.t(13, c: SK.text2)),
        const SizedBox(height: 14),
        Glass(
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(children: [
            settingsLink(context, 'book', 'دليل الأحكام',
              'شرح مختصر وأمثلة من القرآن', const TajweedGuide()),
            const Divider(height: 1),
            settingsLink(context, 'quran', 'مصحف التجويد',
              'نزّل المصحف واقرأ صفحاته داخل سكينة', const TajweedPdfLibrary()),
          ]),
        ),
      ],
    ),
  );
}

class TajweedGuide extends StatelessWidget {
  const TajweedGuide({super.key});

  static const _rules = [
    (
      'المدّ الطبيعي',
      'حركتان',
      'أطِل صوت حرف المدّ بمقدار حركتين عند الوصل إذا لم يأتِ بعده همز أو سكون. مثال: الألف في «قَالَ».',
    ),
    (
      'الإظهار الحلقي',
      'ء هـ ع ح غ خ',
      'انطق النون الساكنة أو التنوين بوضوح إذا جاء بعدهما أحد حروف الحلق. مثال: «مِنْ هَادٍ» (الرعد ٣٣).',
    ),
    (
      'الإدغام',
      'ي ر م ل و ن',
      'عند الوصل، تدخل النون الساكنة أو التنوين في الحرف التالي. يكون بغنّة مع حروف «ينمو»، وبغير غنّة مع اللام والراء. مثال: «مَن يَعْمَلْ» (الزلزلة ٧).',
    ),
    (
      'الإقلاب',
      'ب',
      'إذا جاءت الباء بعد نون ساكنة أو تنوين، تُقلب النون ميمًا مخفاة مع الغنّة. مثال: «مِن بَعْدِ» (البقرة ٢٧).',
    ),
    (
      'الإخفاء الحقيقي',
      'مثال مع التاء',
      'تُنطق النون الساكنة أو التنوين بصفة بين الإظهار والإدغام مع الغنّة. مثال: «مِن تَحْتِهَا» (البقرة ٢٥).',
    ),
    (
      'غنّة النون والميم المشدّدتين',
      'حركتان',
      'أظهر الغنّة عند النون أو الميم المشدّدتين بمقدار حركتين. مثال: النون في «إِنَّا» (الكوثر ١).',
    ),
    (
      'القلقلة',
      'ق ط ب ج د',
      'يُسمع اضطراب خفيف عند النطق بالحرف الساكن من حروف «قطب جد»، من غير إضافة حركة. مثال: الدال في «قَدْ أَفْلَحَ» (المؤمنون ١).',
    ),
  ];

  @override
  Widget build(BuildContext context) => FeaturePage(
    title: 'دليل التجويد',
    image: 'assets/bg/isha.jpg',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('أحكام أساسية في رواية حفص عن عاصم', style: SK.t(13, c: SK.text2)),
        const SizedBox(height: 12),
        for (final (name, label, explanation) in _rules)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Glass(
              radius: 18,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: SK.t(16, c: SK.pearl)),
                  Text(label, style: SK.t(13, c: SK.candle)),
                  const SizedBox(height: 4),
                  Text(explanation, style: SK.t(14, c: SK.text2, h: 1.65)),
                ],
              ),
            ),
          ),
        Text(
          'من مراجع الدليل: تحفة الأطفال للجمزوري، والمقدمة الجزرية لابن الجزري.',
          style: SK.t(11, c: SK.text3),
        ),
      ],
    ),
  );
}
