import 'settings.dart' show Prayer;

typedef PrayerReflection = ({String text, String? source});

const prayerReflections = <Prayer, List<PrayerReflection>>{
  Prayer.fajr: [
    (
      text: 'رَكْعَتَا الْفَجْرِ خَيْرٌ مِنَ الدُّنْيَا وَمَا فِيهَا',
      source: 'مسلم (725a) · في سنّة الفجر',
    ),
    (text: 'ابدأ يومك بالفجر، وسيب لنفسك وقت للصلاة بهدوء.', source: null),
    (
      text: 'مَنْ صَلَّى الْبَرْدَيْنِ دَخَلَ الْجَنَّةَ',
      source: 'البخاري (574) · الفجر والعصر',
    ),
    (text: 'بعد الفجر، خد وقتك مع أذكار الصباح.', source: null),
  ],
  Prayer.dhuhr: [
    (
      text: 'الصَّلَاةُ عَلَى وَقْتِهَا',
      source: 'البخاري (527) · من أحبّ الأعمال إلى الله',
    ),
    (text: 'وسط زحمة اليوم، خلّي للظهر وقته.', source: null),
    (
      text: 'لَا يَتَوَضَّأُ رَجُلٌ مُسْلِمٌ فَيُحْسِنُ الْوُضُوءَ فَيُصَلِّي صَلَاةً إِلَّا غَفَرَ اللَّهُ لَهُ مَا بَيْنَهُ وَبَيْنَ الصَّلَاةِ الَّتِي تَلِيهَا',
      source: 'مسلم (227a) · في فضل الوضوء والصلاة',
    ),
    (text: 'وقفة في نص اليوم. جهّز نفسك للصلاة على مهل.', source: null),
  ],
  Prayer.asr: [
    (
      text: 'حَٰفِظُواْ عَلَى ٱلصَّلَوَٰتِ وَٱلصَّلَوٰةِ ٱلۡوُسۡطَىٰ وَقُومُواْ لِلَّهِ قَٰنِتِينَ',
      source: 'البقرة 238',
    ),
    (text: 'قبل ما تكمّل يومك، خلّي للعصر وقت من غير استعجال.', source: null),
    (
      text: 'مَنْ صَلَّى الْبَرْدَيْنِ دَخَلَ الْجَنَّةَ',
      source: 'البخاري (574) · الفجر والعصر',
    ),
    (
      text: 'لما يدخل وقت العصر، سيب اللي في إيدك على مهلك واستعد للصلاة.',
      source: null,
    ),
  ],
  Prayer.maghrib: [
    (
      text: 'عند أذان المغرب، استجب للنداء وبادر للصلاة بطمأنينة.',
      source: null,
    ),
    (
      text: 'الصَّلَاةُ عَلَى وَقْتِهَا',
      source: 'البخاري (527) · من أحبّ الأعمال إلى الله',
    ),
    (text: 'مع غروب الشمس، خد وقفة هادية للصلاة.', source: null),
    (
      text: 'رتّب وقتك للمغرب وسيب لنفسك فرصة للصلاة من غير استعجال.',
      source: null,
    ),
  ],
  Prayer.isha: [
    (
      text: 'مَنْ صَلَّى الْعِشَاءَ فِي جَمَاعَةٍ فَكَأَنَّمَا قَامَ نِصْفَ اللَّيْلِ، وَمَنْ صَلَّى الصُّبْحَ فِي جَمَاعَةٍ فَكَأَنَّمَا صَلَّى اللَّيْلَ كُلَّهُ',
      source: 'مسلم (656a) · في فضل الجماعة',
    ),
    (text: 'اختم يومك بصلاة العشاء على مهل.', source: null),
    (
      text: 'الصَّلَاةُ عَلَى وَقْتِهَا',
      source: 'البخاري (527) · من أحبّ الأعمال إلى الله',
    ),
    (text: 'قبل ما تنشغل بآخر اليوم، خلّي للعشاء وقته.', source: null),
  ],
};

PrayerReflection? prayerReflectionFor(Prayer prayer, DateTime date) {
  if (prayer == Prayer.fajr && date.weekday == DateTime.friday) {
    return (
      text: 'من سنّة فجر الجمعة قراءة سورة السجدة كاملة في الركعة الأولى وسورة الإنسان كاملة في الثانية.',
      source: 'البخاري (891)',
    );
  }
  final entries = prayerReflections[prayer];
  if (entries == null) return null;
  final civilDay =
      DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  return entries[civilDay % entries.length];
}
