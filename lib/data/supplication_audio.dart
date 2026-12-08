typedef SupplicationRecording = ({
  String id,
  String title,
  String url,
  String source,
});

const defaultPostAdhanRecording = (
  id: 'post_adhan_shaarawi',
  title: 'دعاء الشيخ الشعراوي',
);

const postAdhanRecordings = <SupplicationRecording>[
  (
    id: 'dua-alafasy',
    title: 'دعاء الشيخ مشاري راشد العفاسي',
    url: 'https://archive.org/download/doaa-old/doaa-after-azan.mp3',
    source: 'خدمة العفاسي · أرشيف الإنترنت',
  ),
  (
    id: 'dua-hisn',
    title: 'دعاء الأذان · حصن المسلم',
    url: 'https://www.hisnmuslim.com/audio/ar/25.mp3',
    source: 'حصن المسلم',
  ),
];

const ruqyahRecordings = <SupplicationRecording>[
  (
    id: 'ruqyah-alafasy',
    title: 'آيات الرقية · مشاري راشد العفاسي',
    url: 'https://d1.islamhouse.com/data/ar/ih_sounds/single/ar_Alroqyah_mshary.mp3',
    source: 'دار الإسلام',
  ),
  (
    id: 'ruqyah-ghamdi',
    title: 'آيات الرقية · سعد الغامدي',
    url: 'https://d1.islamhouse.com/data/ar/ih_sounds/single/ar_Alroqyah_alqamdy.mp3',
    source: 'دار الإسلام',
  ),
];
