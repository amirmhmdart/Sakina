import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The five obligatory prayers, plus sunrise for display only.
enum Prayer { fajr, sunrise, dhuhr, asr, maghrib, isha }

const prayerNames = {
  Prayer.fajr: 'الفجر',
  Prayer.sunrise: 'الشروق',
  Prayer.dhuhr: 'الظهر',
  Prayer.asr: 'العصر',
  Prayer.maghrib: 'المغرب',
  Prayer.isha: 'العشاء',
};

/// How a prayer alerts: 0 silent, 1 notification tone, 2 short adhan (takbir), 3 full adhan.
const alertModeNames = ['صامت', 'تنبيه', 'أذان قصير', 'أذان كامل'];

class PrayerAlert {
  PrayerAlert({this.mode = 3, this.preMinutes = 0, this.iqama = false, this.iqamaAfter = 15, this.voice, this.volume});
  int mode;
  int preMinutes;
  bool iqama;
  int iqamaAfter;
  String? voice; // this prayer's own adhan voice; null = the general one (or the Fajr one)
  double? volume; // this prayer's own volume (0..1); null = the general adhan volume

  Map<String, dynamic> toJson() => {'mode': mode, 'pre': preMinutes, 'iq': iqama, 'iqa': iqamaAfter, if (voice != null) 'v': voice, if (volume != null) 'vol': volume};
  factory PrayerAlert.fromJson(Map<String, dynamic> j) =>
      PrayerAlert(mode: j['mode'] ?? 3, preMinutes: j['pre'] ?? 0, iqama: j['iq'] ?? false, iqamaAfter: j['iqa'] ?? 15, voice: j['v'], volume: (j['vol'] as num?)?.toDouble());
}

/// A voice the user added: downloaded from the catalog or picked from the phone's files.
class CustomVoice {
  CustomVoice(this.id, this.title, this.path, {this.fajr = false});
  final String id;
  final String title;
  final String path; // absolute file path inside the app's storage
  final bool fajr;
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'path': path, 'fajr': fajr};
  factory CustomVoice.fromJson(Map<String, dynamic> j) => CustomVoice(j['id'], j['title'], j['path'], fajr: j['fajr'] ?? false);
}

/// All user settings, persisted as one JSON blob.
class Settings extends ChangeNotifier {
  Settings._();
  static final Settings I = Settings._();
  static const _key = 'sakina.settings.v1';
  static const _retiredAdhanVoices = {'adhan_hassan_ii', 'adhan_muhammad_jazi_abdullah'};

  // onboarding / profile
  bool onboarded = false;
  bool guest = true;
  String name = '';
  int streak = 0;
  String streakDay = '';
  int totalPrayed = 0;

  // location
  String city = 'القاهرة';
  double lat = 30.0444;
  double lng = 31.2357;
  bool manualLocation = false;

  // calculation
  String method = 'egyptian';
  bool hanafiAsr = false;
  Map<String, int> offsets = {for (final p in Prayer.values) p.name: 0};
  int hijriAdjust = 0;
  String highLat = 'auto'; // auto | middle | seventh | twilight
  double? fajrAngle; // null = the method's own angle
  double? ishaAngle;
  int ishaInterval = 0; // minutes after maghrib (Umm al-Qura style); 0 = use the angle
  bool ramadanIsha = true; // Umm al-Qura: +30 min in Ramadan
  int dstShift = 0; // manual summer-time hour shift on top of the device clock

  // alerts
  Map<String, PrayerAlert> alerts = {
    for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) p.name: PrayerAlert(mode: 3),
  };
  String adhanVoice = 'adhan_alafasy';
  String fajrVoice = 'fajr_makkah';
  bool vibrate = true;
  int vibePattern = 0; // the adhan's pulse: 0 «نبضة التكبير», 1 calm, 2 strong (the watch follows)
  int vibeAt = 0; // when it was last chosen here, so the newer choice wins between phone and watch
  bool adjustAdhanByVolume = false;
  bool stopByVolume = true, stopByFlip = true, stopByShake = false; // ways to stop the adhan without opening anything
  double adhanVolume = 0.8; // Sakina's own adhan volume (0..1); -1 = follow the phone's alarm volume
  bool adhanLoud = false; // the adhan sounds even in silent mode and Do Not Disturb
  bool adhanMedia = false; // the adhan on the media stream (the volume keys reach it with the phone locked) instead of the alarm's
  int adhanStream = 0; // 0 alarm, 1 notification, 2 media (AlMosaly's "sound pattern")
  bool morningReminder = false;
  bool eveningReminder = false;
  bool kahfReminder = false;
  bool wirdReminder = false; // the khatma's daily wird, if a plan is running
  bool occasionReminder = false; // Arafah, Ashura, Ramadan, the white days…
  bool fridayHour = false; // the last hour of Friday, before maghrib (opt-in from 1.0.8: fewer notifications)
  bool salawatTenTarget = false;
  bool salawatDaily = false; // a salawat reminder once a day
  bool salawatFriday = false; // and twice on Friday («أكثروا عليّ من الصلاة يوم الجمعة»)
  bool fajrWakeBeforeSunrise = false;
  bool fajrWakeBeforeAdhan = false;
  int duhaReminder = 0;
  bool fajrWakeAdhan = false;
  int fajrWake = 0; // «منبّه الفجر»: minutes after the fajr adhan (0 = off)
  int postAdhanDuaMode = 2;
  String? postAdhanVoice;
  List<CustomVoice> postAdhanVoices = [];
  List<CustomVoice> ruqyahVoices = [];
  CustomVoice? get selectedPostAdhanVoice =>
      postAdhanVoices.where((voice) => voice.id == postAdhanVoice).firstOrNull;
  bool get playPostAdhanDua => postAdhanDuaMode == 0;
  int adhanLead = 0; // «مهلة قبل الأذان»: a soft bell and these seconds before the adhan starts (0 = off)
  int quietFrom = 23 * 60; // minutes after midnight; nothing but the adhan from here until Fajr
  int dailyCap = 4; // reminders a day at most (the adhan is never counted)
  bool openChime = false; // a soft chime when the app opens
  bool floatOn = false; // «السبحة العائمة» over other apps (FloatOrb.kt)
  bool accountPitched = false; // the welcome + account page was shown once
  Set<String> quranDays = {}, adhkarDays = {};
  Map<String, String> adhkarDone = {}; // 'morning' / 'evening' → the day they were read
  String muteUntil = ''; // ISO time; adhan alerts are silent until then
  bool ongoingNext = false; // persistent notification with the countdown to the next prayer
  // «صامت وقت الصلاة»: the phone goes quiet by itself a little after each adhan
  bool updateCheck = true; // tell me when a new version is on GitHub
  // «التخصيص»: everything here is the owner's choice, off by default
  bool adhkarDayLight = false; // morning adhkar on a light, paper-like page
  bool adhkarNightDark = false; // evening adhkar on a deeper, near-black page
  bool endReminder = false; // a quarter of an hour before a prayer's time ends, if not prayed yet
  bool prayedAsk = false; // opt-in from 1.0.8 (existing users keep their choice); // «صلّيت؟» a quarter of an hour after the iqama (twice at most), and the night's recap
  bool sunriseAlert = false; // a soft alert at sunrise (Fajr's time is over)
  bool sunriseOnWatch = false;
  bool get phoneSunriseAlert => sunriseAlert && !sunriseOnWatch;
  bool get watchSunriseAlert => sunriseAlert && sunriseOnWatch;
  bool nahyChip = true; // «وقت نهي» on Today during the three times prayer is forbidden
  String? preSound; // a sound file of the user's for «قبل الأذان» (null: Sakina's bell)
  String preSoundName = '';
  bool fajrChallenge = false; // the Fajr adhan stops only after solving a small sum
  bool shortSpoken = false; // «أذان قصير» says «حان الآن موعد أذان …» instead of two takbirs
  bool mushafLight = false; // the mushaf on a light (paper) page
  bool mushafVertical = false; // pages scroll up and down in one stream instead of turning sideways
  double dim = 0; // «تعتيم الخلفية»: a soft dark veil with grain over the painting, under the glass (0–0.6)
  double quranScale = 1; // «حجم الخط» of the Qur'an, the same in pages and in the long scroll (1 = as printed)
  bool mushafOffered = false; // the Qur'an tab offered the whole-mushaf download once
  int mushafTint = 0; // the mushaf ornaments: 0 with the sky, 1 gold, 2 green, 3 silver
  bool hifz = false;
  // «أذكاري»: the owner's own adhkar, in their order; optionally read at the end of the morning / evening ones
  List<Map<String, dynamic>> myAdhkar = []; // {'t': text, 'n': count}
  bool myAdhkarInDaily = true;
  // «أذكار على جنب الشاشة»
  bool tourSeen = false; // «جولة في سكينة» shown once
  bool sideOn = false;
  int sideEvery = 300; // seconds between cards
  int sideFrom = 8 * 60, sideTo = 22 * 60; // minutes of the day
  bool sideSalawat = true; // the salawat wird spread through the day
  bool sideDaily = true; // morning / evening adhkar one by one in their time // «وضع الحفظ»: ayat hidden to their first letters until tapped
  bool wholeSurah = false; // recitation: the surah as one continuous recording, not ayah by ayah
  int skyScene = 0; // «السما»: 0 follows the time of day, 1–4 a family, 5 «سمايا» (the owner's own picks)
  List<int> myPaintings = [3, 12, 13, 14, 7]; // «سمايا»: a painting (1–20) for each main page
  int skyMotion = -1; // -1 automatic (lighter on slow phones), 0 full, 1 lighter, 2 still
  bool slowPhone = false; // measured once: frames took too long with the full sky

  /// 0 full, 1 lighter (fewer frames, no shooting stars), 2 still.
  int get motion => skyMotion >= 0 ? skyMotion : (slowPhone ? 1 : 0);
  /// «الحركة: مقفولة» (or a phone measured too slow): no page transitions or animations.
  bool get still => skyMotion == 2 || (skyMotion < 0 && slowPhone);
  bool prayerQuiet = false;
  bool quietVibrate = false; // vibrate instead of fully silent
  int quietAfter = 5; // minutes after the adhan
  int quietFor = 25; // minutes
  int quietJumuah = 60; // minutes, Friday dhuhr
  List<CustomVoice> customVoices = [];

  // reading
  String reciter = 'mishary-alafasy/r1';
  double dhikrSize = 26;
  bool dhikrBold = false; // the adhkar in Uthman Taha's bold cut
  double dhikrLine = 2.0; // line height of the adhkar: 1.7 close, 2.0 normal, 2.4 airy
  bool showVirtue = true; // the hadith on a dhikr's virtue, under it

  // worship tracking
  Map<String, bool> prayedToday = {};
  Map<String, Map<String, bool>> prayerHistory = {};
  String prayedDay = '';
  List<int> qada = [0, 0, 0, 0, 0];
  int tasbihTotal = 0;
  List<Map<String, dynamic>> tasbihMine = []; // the tasbih's own phrases: {'t': text, 'n': round}
  bool prayerFloatOn = false;
  Set<String> favouriteDuas = {};
  Set<String> favourites = {'أذكار الصباح'};
  Set<String> ayahBookmarks = {}; // "surah:ayah"

  late SharedPreferences _sp;

  DateTime? get muteUntilTime => muteUntil.isEmpty ? null : DateTime.tryParse(muteUntil);
  bool get muted => (muteUntilTime?.isAfter(DateTime.now())) ?? false;

  Future<void> load() async {
    _sp = await SharedPreferences.getInstance();
    final raw = _sp.getString(_key);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      onboarded = j['onboarded'] ?? false;
      guest = j['guest'] ?? true;
      name = j['name'] ?? '';
      streak = j['streak'] ?? 0;
      streakDay = j['streakDay'] ?? '';
      totalPrayed = j['totalPrayed'] ?? 0;
      city = j['city'] ?? city;
      lat = (j['lat'] ?? lat).toDouble();
      lng = (j['lng'] ?? lng).toDouble();
      manualLocation = j['manual'] ?? false;
      method = j['method'] ?? method;
      hanafiAsr = j['hanafi'] ?? false;
      offsets = Map<String, int>.from(j['offsets'] ?? offsets);
      hijriAdjust = j['hijriAdj'] ?? 0;
      highLat = j['highLat'] ?? 'auto';
      fajrAngle = (j['fajrAngle'] as num?)?.toDouble();
      ishaAngle = (j['ishaAngle'] as num?)?.toDouble();
      ishaInterval = j['ishaInterval'] ?? 0;
      ramadanIsha = j['ramadanIsha'] ?? true;
      dstShift = j['dst'] ?? 0;
      final a = j['alerts'] as Map<String, dynamic>?;
      if (a != null) alerts = a.map((k, v) => MapEntry(k, PrayerAlert.fromJson(Map<String, dynamic>.from(v))));
      adhanVoice = j['voice2'] ?? adhanVoice;
      fajrVoice = j['fajrVoice2'] ?? fajrVoice;
      if (_retiredAdhanVoices.contains(adhanVoice)) adhanVoice = 'adhan_alafasy';
      if (_retiredAdhanVoices.contains(fajrVoice)) fajrVoice = 'fajr_makkah';
      for (final alert in alerts.values) {
        if (_retiredAdhanVoices.contains(alert.voice)) alert.voice = null;
      }
      vibrate = j['vibrate'] ?? true;
      vibePattern = j['vibePattern'] ?? 0;
      vibeAt = j['vibeAt'] ?? 0;
      adhanStream = (j['stream'] as int? ?? 0).clamp(0, 2);
      adhanVolume = (j['adhanVol'] ?? 0.8).toDouble();
      stopByVolume = j['stopVol'] ?? true;
      adjustAdhanByVolume = !stopByVolume && (j['adjustAdhanVol'] ?? true);
      stopByFlip = j['stopFlip'] ?? true;
      stopByShake = j['stopShake'] ?? false;
      adhanLoud = j['adhanLoud'] ?? false;
      adhanMedia = j['adhanMedia'] ?? false;
      morningReminder = j['morning'] ?? false;
      eveningReminder = j['evening'] ?? false;
      kahfReminder = j['kahf'] ?? false;
      wirdReminder = j['wird'] ?? false;
      occasionReminder = j['occasions'] ?? false;
      fridayHour = j['fridayHour'] ?? false;
      salawatTenTarget = j['salawatTenTarget'] ?? false;
      salawatDaily = j['salawatDaily'] ?? false;
      salawatFriday = j['salawatFriday'] ?? false;
      fajrWake = j['fajrWake'] ?? 0;
      fajrWakeBeforeSunrise = j['fajrWakeBeforeSunrise'] == true;
      fajrWakeBeforeAdhan = j['fajrWakeBeforeAdhan'] == true;
      final duha = j['duhaReminder'];
      duhaReminder = duha is int && (duha == 25 || duha == 30) ? duha : 0;
      fajrWakeAdhan = j['fajrWakeAdhan'] == true;
      postAdhanVoice = j['postAdhanVoice'] as String?;
      postAdhanVoices = [
        for (final v in (j['postAdhanVoices'] as List? ?? []))
          CustomVoice.fromJson(Map<String, dynamic>.from(v)),
      ];
      ruqyahVoices = [
        for (final v in (j['ruqyahVoices'] as List? ?? []))
          CustomVoice.fromJson(Map<String, dynamic>.from(v)),
      ];
      postAdhanDuaMode = (j['postAdhanDuaMode'] as int? ?? 2).clamp(0, 2);
      adhanLead = j['adhanLead'] ?? 0;
      quietFrom = j['quietFrom'] ?? quietFrom;
      dailyCap = j['dailyCap'] ?? dailyCap;
      openChime = j['chime'] ?? false;
      floatOn = j['floatOn'] ?? false;
      accountPitched = j['pitched'] ?? false;
      adhkarDone = Map<String, String>.from(j['adhkarDone'] ?? {});
      quranDays = Set<String>.from(j['quranDays'] ?? []);
      adhkarDays = Set<String>.from(j['adhkarDays'] ?? adhkarDone.values);
      muteUntil = j['muteUntil'] ?? '';
      ongoingNext = j['ongoing'] ?? false;
      updateCheck = j['updates'] ?? true;
      adhkarDayLight = j['adhkarDay'] ?? false;
      adhkarNightDark = j['adhkarNight'] ?? false;
      skyScene = j['skyScene'] ?? 0;
      if (skyScene > 5) skyScene = 0; // 0.9.4 saved a single painting; now it's a family (1–4) or «سمايا» (5)
      final mp = [for (final v in (j['myPaintings'] as List? ?? [])) (v as num).toInt()];
      if (mp.length == 5 && mp.every((v) => v >= 1 && v <= 20)) myPaintings = mp;
      wholeSurah = j['wholeSurah'] ?? false;
      hifz = j['hifz'] ?? false;
      mushafLight = j['mushafLight'] ?? false;
      mushafVertical = j['mushafVertical'] ?? false;
      mushafOffered = j['mushafOffered'] ?? false;
      quranScale = (j['quranScale'] ?? 1).toDouble();
      dim = (j['dim'] ?? 0).toDouble();
      mushafTint = j['mushafTint'] ?? 0;
      fajrChallenge = j['fajrChallenge'] ?? false;
      endReminder = j['endReminder'] ?? false;
      prayedAsk = j['prayedAsk'] ?? false;
      sunriseAlert = j['sunriseAlert'] ?? false;
      sunriseOnWatch = j['sunriseOnWatch'] ?? false;
      nahyChip = j['nahy'] ?? true;
      preSound = j['preSound'];
      preSoundName = j['preSoundName'] ?? '';
      myAdhkar = [for (final m in (j['myAdhkar'] as List? ?? [])) Map<String, dynamic>.from(m)];
      myAdhkarInDaily = j['myAdhkarInDaily'] ?? true;
      sideOn = j['sideOn'] ?? false;
      tourSeen = j['tourSeen'] ?? false;
      sideEvery = j['sideEvery'] ?? 300;
      sideFrom = j['sideFrom'] ?? 8 * 60;
      sideTo = j['sideTo'] ?? 22 * 60;
      sideSalawat = j['sideSalawat'] ?? true;
      sideDaily = j['sideDaily'] ?? true;
      shortSpoken = j['shortSpoken'] ?? false;
      skyMotion = j['skyMotion'] ?? -1;
      slowPhone = j['slowPhone'] ?? false;
      prayerQuiet = j['pQuiet'] ?? false;
      quietVibrate = j['pQuietVib'] ?? false;
      quietAfter = j['pQuietAfter'] ?? 5;
      quietFor = j['pQuietFor'] ?? 25;
      quietJumuah = j['pQuietJum'] ?? 60;
      customVoices = [for (final v in (j['customVoices'] as List? ?? [])) CustomVoice.fromJson(Map<String, dynamic>.from(v))];
      reciter = j['reciter'] ?? reciter;
      dhikrSize = (j['dhikrSize'] ?? 26).toDouble();
      dhikrBold = j['dhikrBold'] ?? false;
      dhikrLine = (j['dhikrLine'] ?? 2.0).toDouble();
      showVirtue = j['showVirtue'] ?? true;
      prayedToday = Map<String, bool>.from(j['prayed'] ?? {});
      prayerHistory = {
        for (final entry in (j['prayerHistory'] as Map<String, dynamic>? ?? {}).entries)
          entry.key: Map<String, bool>.from(entry.value as Map),
      };
      prayedDay = j['prayedDay'] ?? '';
      qada = List<int>.from(j['qada'] ?? qada);
      tasbihTotal = j['tasbih'] ?? 0;
      tasbihMine = [for (final m in (j['tasbihMine'] as List? ?? [])) Map<String, dynamic>.from(m)];
      favourites = Set<String>.from(j['favs'] ?? favourites);
      prayerFloatOn = j['prayerFloatOn'] == true;
      favouriteDuas = Set<String>.from(j['favouriteDuas'] ?? const []);
      ayahBookmarks = Set<String>.from(j['ayahBm'] ?? []);
    } catch (_) {}
    _rollDay();
  }

  void _rollDay() {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (prayedDay != today) {
      // a full day of five prayers keeps the streak going
      if (prayedToday.values.where((v) => v).length >= 5) {
        streak = streakDay.isEmpty ? 1 : streak + 1;
        streakDay = prayedDay;
      } else if (prayedDay.isNotEmpty) {
        streak = 0;
      }
      if (prayedDay.isNotEmpty && prayedToday.isNotEmpty) {
        prayerHistory[prayedDay] = prayedToday;
      }
      prayedDay = today;
      prayedToday = {};
    }
  }

  /// Called after a prayer is marked, so the watch hears about it (set in main.dart).
  static void Function()? onPrayed;

  String adhanVoiceFor(Prayer prayer) => alerts[prayer.name]?.voice ??
      (prayer == Prayer.fajr ? fajrVoice : adhanVoice);

  void useFullAdhan(String id, {Prayer? prayer}) {
    if (prayer != null) {
      alerts[prayer.name]!
        ..voice = id
        ..mode = 3;
      return;
    }
    adhanVoice = fajrVoice = id;
    for (final alert in alerts.values) {
      alert
        ..voice = null
        ..mode = 3;
    }
  }

  bool prayedOn(String prayer, DateTime date) {
    _rollDay();
    final key = dayKey(date);
    return (key == prayedDay ? prayedToday : prayerHistory[key])?[prayer] == true;
  }

  void markPrayed(String p, bool v, {DateTime? date}) {
    _rollDay();
    final key = dayKey(date);
    if (key.compareTo(prayedDay) > 0) return;
    final record = key == prayedDay ? prayedToday : prayerHistory.putIfAbsent(key, () => {});
    final was = record[p] ?? false;
    if (v) {
      record[p] = true;
    } else {
      record.remove(p);
    }
    if (v && !was) totalPrayed++;
    if (!v && was && totalPrayed > 0) totalPrayed--;
    save().then((_) => onPrayed?.call());
  }

  static String dayKey([DateTime? d]) => (d ?? DateTime.now()).toIso8601String().substring(0, 10);

  /// Morning / evening adhkar finished today (from the app or the «قريت ✓» button on the watch).
  bool adhkarRead(String which) => adhkarDone[which] == dayKey();
  void markAdhkar(String which) {
    adhkarDone[which] = dayKey();
    adhkarDays.add(dayKey());
    save();
  }

  void markQuranReading() {
    if (quranDays.add(dayKey())) save();
  }

  static Map<String, Object> readingStreak(Set<String> days, DateTime now) {
    var day = DateTime(now.year, now.month, now.day);
    if (!days.contains(dayKey(day))) {
      day = DateTime(day.year, day.month, day.day - 1);
    }
    final last = dayKey(day);
    var count = 0;
    while (days.contains(dayKey(day))) {
      count++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return {'day': last, 'count': count};
  }

  /// Forget the in-memory copy and read what other isolates (notification buttons, the watch) wrote.
  Future<void> reload() async {
    await _sp.reload();
    await load();
    notifyListeners();
  }

  Future<void> save() async {
    _rollDay();
    await _sp.setString(
        _key,
        jsonEncode({
          'onboarded': onboarded,
          'guest': guest,
          'name': name,
          'streak': streak,
          'streakDay': streakDay,
          'totalPrayed': totalPrayed,
          'city': city,
          'lat': lat,
          'lng': lng,
          'manual': manualLocation,
          'method': method,
          'hanafi': hanafiAsr,
          'offsets': offsets,
          'hijriAdj': hijriAdjust,
          'highLat': highLat,
          'fajrAngle': fajrAngle,
          'ishaAngle': ishaAngle,
          'ishaInterval': ishaInterval,
          'ramadanIsha': ramadanIsha,
          'dst': dstShift,
          'alerts': alerts.map((k, v) => MapEntry(k, v.toJson())),
          'voice2': adhanVoice,
          'fajrVoice2': fajrVoice,
          'vibrate': vibrate,
          'vibePattern': vibePattern,
          'vibeAt': vibeAt,
          'stream': adhanStream,
          'adhanVol': adhanVolume,
          'stopVol': stopByVolume,
          'adjustAdhanVol': adjustAdhanByVolume,
          'stopFlip': stopByFlip,
          'stopShake': stopByShake,
          'adhanLoud': adhanLoud,
          'adhanMedia': adhanMedia,
          'morning': morningReminder,
          'evening': eveningReminder,
          'kahf': kahfReminder,
          'wird': wirdReminder,
          'occasions': occasionReminder,
          'fridayHour': fridayHour,
          'salawatTenTarget': salawatTenTarget,
          'salawatDaily': salawatDaily,
          'salawatFriday': salawatFriday,
          'fajrWake': fajrWake,
          'fajrWakeBeforeSunrise': fajrWakeBeforeSunrise,
          'fajrWakeBeforeAdhan': fajrWakeBeforeAdhan,
          'duhaReminder': duhaReminder,
          'fajrWakeAdhan': fajrWakeAdhan,
          'postAdhanDuaMode': postAdhanDuaMode,
          'postAdhanVoice': postAdhanVoice,
          'postAdhanVoices': [for (final v in postAdhanVoices) v.toJson()],
          'ruqyahVoices': [for (final v in ruqyahVoices) v.toJson()],
          'adhanLead': adhanLead,
          'quietFrom': quietFrom,
          'dailyCap': dailyCap,
          'chime': openChime,
          'floatOn': floatOn,
          'pitched': accountPitched,
          'adhkarDone': adhkarDone,
          'quranDays': quranDays.toList(),
          'adhkarDays': adhkarDays.toList(),
          'muteUntil': muteUntil,
          'ongoing': ongoingNext,
          'updates': updateCheck,
          'adhkarDay': adhkarDayLight,
          'adhkarNight': adhkarNightDark,
          'skyScene': skyScene,
          'myPaintings': myPaintings,
          'wholeSurah': wholeSurah,
          'hifz': hifz,
          'mushafLight': mushafLight,
          'mushafVertical': mushafVertical,
          'mushafOffered': mushafOffered,
          'quranScale': quranScale,
          'dim': dim,
          'mushafTint': mushafTint,
          'fajrChallenge': fajrChallenge,
          'endReminder': endReminder,
          'prayedAsk': prayedAsk,
          'sunriseAlert': sunriseAlert,
          'sunriseOnWatch': sunriseOnWatch,
          'nahy': nahyChip,
          'preSound': preSound,
          'preSoundName': preSoundName,
          'myAdhkar': myAdhkar,
          'myAdhkarInDaily': myAdhkarInDaily,
          'sideOn': sideOn,
          'tourSeen': tourSeen,
          'sideEvery': sideEvery,
          'sideFrom': sideFrom,
          'sideTo': sideTo,
          'sideSalawat': sideSalawat,
          'sideDaily': sideDaily,
          'shortSpoken': shortSpoken,
          'skyMotion': skyMotion,
          'slowPhone': slowPhone,
          'pQuiet': prayerQuiet,
          'pQuietVib': quietVibrate,
          'pQuietAfter': quietAfter,
          'pQuietFor': quietFor,
          'pQuietJum': quietJumuah,
          'customVoices': [for (final v in customVoices) v.toJson()],
          'reciter': reciter,
          'dhikrSize': dhikrSize,
          'dhikrBold': dhikrBold,
          'dhikrLine': dhikrLine,
          'showVirtue': showVirtue,
          'prayed': prayedToday,
          'prayerHistory': prayerHistory,
          'prayedDay': prayedDay,
          'qada': qada,
          'tasbih': tasbihTotal,
          'tasbihMine': tasbihMine,
          'favs': favourites.toList(),
          'prayerFloatOn': prayerFloatOn,
          'favouriteDuas': favouriteDuas.toList(),
          'ayahBm': ayahBookmarks.toList(),
        }));
    notifyListeners();
  }

  /// Back to the calculation defaults (keeps location, alerts and history).
  void resetCalculation() {
    method = 'egyptian';
    hanafiAsr = false;
    offsets = {for (final p in Prayer.values) p.name: 0};
    highLat = 'auto';
    fajrAngle = null;
    ishaAngle = null;
    ishaInterval = 0;
    dstShift = 0;
  }
}

/// Adhan recordings bundled with the app (Android raw resources, so they work as alarm sounds).
class Voice {
  const Voice(this.id, this.title, this.origin, {this.fajr = false});
  final String id;
  final String title;
  final String origin;
  final bool fajr;
}

const voices = [
  Voice('adhan_alafasy', 'مشاري راشد العفاسي', 'الكويت'),
  Voice('adhan_makkah', 'أذان المسجد الحرام', 'مكة المكرمة'),
  Voice('adhan_madinah', 'أذان المسجد النبوي', 'المدينة المنورة'),
  Voice('adhan_abdulbasit', 'عبد الباسط عبد الصمد', 'مصر'),
  Voice('adhan_egypt', 'الأذان المصري', 'مصر'),
  Voice('adhan_minshawi', 'محمد صديق المنشاوي', 'مصر'),
  Voice('adhan_aqsa', 'أذان المسجد الأقصى', 'القدس'),
  Voice('adhan_nafees', 'أحمد النفيس', 'الكويت'),
  Voice('adhan_zahrani', 'منصور الزهراني', 'السعودية'),
  Voice('adhan_refaat', 'محمد رفعت · أذان رمضان', 'مصر'),
  Voice('adhan_aaqib', 'أذان عاقب عزيز', 'Wikimedia Commons'),
  Voice('fajr_malmo', 'أذان الفجر · بسيم أزمي', 'مالمو', fajr: true),
  Voice('fajr_makkah', 'أذان الفجر · الحرم المكي', 'مكة المكرمة', fajr: true),
  Voice('fajr_madinah', 'أذان الفجر · الحرم المدني', 'المدينة المنورة', fajr: true),
  Voice('fajr_abdulbasit', 'أذان الفجر · عبد الباسط', 'مصر', fajr: true),
  Voice('fajr_alafasy', 'أذان الفجر · العفاسي', 'الكويت', fajr: true),
  Voice('adhan_short', 'تكبيرتان (قصير)', 'العفاسي'),
];

String voiceTitle(String id) {
  for (final v in voices) {
    if (v.id == id) return v.title;
  }
  for (final v in Settings.I.customVoices) {
    if (v.id == id) return v.title;
  }
  return 'الأذان';
}

const methods = {
  'egyptian': 'الهيئة المصرية العامة للمساحة',
  'umm_al_qura': 'أم القرى (مكة)',
  'muslim_world_league': 'رابطة العالم الإسلامي',
  'karachi': 'جامعة العلوم الإسلامية، كراتشي',
  'dubai': 'دبي',
  'kuwait': 'الكويت',
  'qatar': 'قطر',
  'singapore': 'سنغافورة / ماليزيا',
  'turkey': 'تركيا (ديانت)',
  'tehran': 'طهران',
  'north_america': 'أمريكا الشمالية (ISNA)',
  'moon_sighting_committee': 'لجنة رؤية الهلال',
};

const highLatNames = {
  'auto': 'تلقائي',
  'middle': 'منتصف الليل',
  'seventh': 'سُبع الليل',
  'twilight': 'زاوية الشفق',
};

class City {
  const City(this.name, this.lat, this.lng, [this.method = 'egyptian']);
  final String name;
  final double lat;
  final double lng;
  final String method;
}

const cities = [
  City('القاهرة', 30.0444, 31.2357),
  City('الجيزة', 30.0131, 31.2089),
  City('البدرشين', 29.8520, 31.2770),
  City('الإسكندرية', 31.2001, 29.9187),
  City('المنصورة', 31.0409, 31.3785),
  City('طنطا', 30.7865, 31.0004),
  City('الزقازيق', 30.5877, 31.5020),
  City('بورسعيد', 31.2653, 32.3019),
  City('السويس', 29.9668, 32.5498),
  City('الإسماعيلية', 30.5965, 32.2715),
  City('الفيوم', 29.3084, 30.8428),
  City('بني سويف', 29.0661, 31.0994),
  City('المنيا', 28.1099, 30.7503),
  City('أسيوط', 27.1809, 31.1837),
  City('سوهاج', 26.5591, 31.6957),
  City('قنا', 26.1551, 32.7160),
  City('الأقصر', 25.6872, 32.6396),
  City('أسوان', 24.0889, 32.8998),
  City('الغردقة', 27.2579, 33.8116),
  City('شرم الشيخ', 27.9158, 34.3300),
  City('مكة المكرمة', 21.4225, 39.8262, 'umm_al_qura'),
  City('المدينة المنورة', 24.4672, 39.6111, 'umm_al_qura'),
  City('الرياض', 24.7136, 46.6753, 'umm_al_qura'),
  City('جدة', 21.4858, 39.1925, 'umm_al_qura'),
  City('دبي', 25.2048, 55.2708, 'dubai'),
  City('أبوظبي', 24.4539, 54.3773, 'dubai'),
  City('الكويت', 29.3759, 47.9774, 'kuwait'),
  City('الدوحة', 25.2854, 51.5310, 'qatar'),
  City('عمّان', 31.9454, 35.9284, 'muslim_world_league'),
  City('القدس', 31.7683, 35.2137, 'muslim_world_league'),
  City('بيروت', 33.8938, 35.5018, 'muslim_world_league'),
  City('بغداد', 33.3152, 44.3661, 'muslim_world_league'),
  City('الخرطوم', 15.5007, 32.5599, 'egyptian'),
  City('طرابلس', 32.8872, 13.1913, 'egyptian'),
  City('تونس', 36.8065, 10.1815, 'muslim_world_league'),
  City('الجزائر', 36.7538, 3.0588, 'muslim_world_league'),
  City('الدار البيضاء', 33.5731, -7.5898, 'muslim_world_league'),
  City('إسطنبول', 41.0082, 28.9784, 'turkey'),
  City('لندن', 51.5072, -0.1276, 'muslim_world_league'),
  City('باريس', 48.8566, 2.3522, 'muslim_world_league'),
  City('نيويورك', 40.7128, -74.0060, 'north_america'),
];

/// Picks the calculation method most countries' mosques follow, from coordinates (rough boxes).
String methodFor(double lat, double lng) {
  bool box(double a, double b, double c, double d) => lat >= a && lat <= b && lng >= c && lng <= d;
  if (box(22, 31.7, 24.7, 36.9)) return 'egyptian'; // Egypt
  if (box(16, 32.2, 34.5, 55.7)) return 'umm_al_qura'; // Saudi Arabia
  if (box(22.6, 26.1, 51.5, 56.4)) return 'dubai'; // UAE
  if (box(28.5, 30.1, 46.5, 48.5)) return 'kuwait';
  if (box(24.4, 26.2, 50.7, 51.7)) return 'qatar';
  if (box(35.8, 42.2, 25.6, 44.8)) return 'turkey';
  if (box(24, 40, 44, 63.5)) return 'tehran';
  if (box(23.5, 37.1, 60.8, 77.9)) return 'karachi';
  if (box(-11, 7.5, 95, 141)) return 'singapore';
  if (box(14, 72, -170, -50)) return 'north_america';
  return 'muslim_world_league';
}
