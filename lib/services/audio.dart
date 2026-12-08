import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/settings.dart';

/// One downloadable adhan in the online catalog.
class RemoteAdhan {
  const RemoteAdhan(this.id, this.title, this.origin, this.url, {this.fajr = false});
  final String id;
  final String title;
  final String origin;
  final String url;
  final bool fajr;
}

const _pt = 'https://praytimes.org/audio/sunni/';
const _al = 'https://cdn.aladhan.com/audio/adhans/';
const _pl = 'https://prayertime.live/audio/adhan/';

/// Sources chosen by the owner: praytimes.org, aladhan.com, prayertime.live, and Sakina's own «voices»
/// release on GitHub (files the owner added, AAC for size). Personal use.
const _gh = 'https://github.com/amirmhmdart/Sakina/releases/download/voices/';

const adhanCatalog = [
  RemoteAdhan('dl_abumuawiya', 'محمد أبو معاوية', 'أذان', '${_gh}abu-muawiya-adhan.m4a'),
  RemoteAdhan('dl_alafasy_dubai', 'مشاري العفاسي · دبي', 'الكويت', '${_al}a4.mp3'),
  RemoteAdhan('dl_alafasy_2', 'مشاري العفاسي · 2', 'الكويت', '${_al}a7.mp3'),
  RemoteAdhan('dl_ozcan', 'حافظ مصطفى أوزجان', 'تركيا', '${_al}a2.mp3'),
  RemoteAdhan('dl_halab', 'أذان حلب', 'سوريا', '${_pt}Adhan-Halab.mp3'),
  RemoteAdhan('dl_hussaini', 'الحسيني', 'مصر', '${_pt}Al-Hussaini.mp3'),
  RemoteAdhan('dl_hafez', 'حافظ', 'مصر', '${_pt}Hafez.mp3'),
  RemoteAdhan('dl_saber', 'صابر', 'مصر', '${_pt}Saber.mp3'),
  RemoteAdhan('dl_naghshbandi', 'سيد النقشبندي', 'مصر', '${_pt}Naghshbandi.mp3'),
  RemoteAdhan('dl_abdulghaffar', 'عبد الغفار', 'مصر', '${_pt}Abdul-Ghaffar.mp3'),
  RemoteAdhan('dl_abdulhakam', 'عبد الحكم', 'مصر', '${_pt}Abdul-Hakam.mp3'),
  RemoteAdhan('dl_bakirbash', 'بكر باش', 'تركيا', '${_pt}Bakir-Bash.mp3'),
  RemoteAdhan('dl_hafizmurad', 'حافظ مراد', 'تركيا', '${_pt}Hafiz-Murad.mp3'),
  RemoteAdhan('dl_sharifdoman', 'شريف دومان', 'تركيا', '${_pt}Sharif-Doman.mp3'),
  RemoteAdhan('dl_yusufislam', 'يوسف إسلام', 'بريطانيا', '${_pt}Yusuf-Islam.mp3'),
  RemoteAdhan('dlf_abdulbasit6', 'فجر · عبد الباسط 2', 'مصر', '${_pl}022-abdulbasit-abdusamad-6-fajr.mp3', fajr: true),
  RemoteAdhan('dlf_mejlad', 'فجر · أحمد نواف المجلاد', 'الكويت', '${_pl}074-ahmad-nawaf-al-mejlad-2-fajr.mp3', fajr: true),
  RemoteAdhan('dlf_trablsy', 'فجر · أحمد الطرابلسي', 'الكويت', '${_pl}075-ahmd-at-trablsy-fajr.mp3', fajr: true),
  RemoteAdhan('dlf_aburaheq', 'فجر · إبراهيم جبر أبو راهق', '', '${_pl}134-ibraheem-jabr-abu-raheq-fajr.mp3', fajr: true),
  RemoteAdhan('dlf_alafasy4', 'فجر · العفاسي 2', 'الكويت', '${_pl}158-mishary-rashid-alafasy-4-fajr.mp3', fajr: true),
  RemoteAdhan('dlf_aassaf', 'فجر · ياسين العساف', 'العراق', '${_pl}225-yaseen-al-aassaf-2-fajr.mp3', fajr: true),
  RemoteAdhan('dlf_toubar', 'فجر · نصر الدين طوبار', 'مصر', '${_pl}110-nasreddine-toubar-fajr.mp3', fajr: true),
  RemoteAdhan('dlf_cairo', 'فجر · القاهرة', 'مصر', '${_pl}040-adhan-fajr-cairo-egypt.mp3', fajr: true),
  RemoteAdhan('dlf_kuwait', 'فجر · الكويت', 'الكويت', '${_pl}041-adhan-fajr-kuwait-1.mp3', fajr: true),
  RemoteAdhan('dlf_algeria', 'فجر · الجزائر', 'الجزائر', '${_pl}039-adhan-fajr-algeria.mp3', fajr: true),
];

class Reciter {
  const Reciter(this.id, this.name, this.server, this.everyAyah, {this.missing = const {}, this.timingAsset});
  final String id;
  final String name;
  final String server; // mp3quran: <server>/<001>.mp3
  final String everyAyah; // everyayah.com folder, for single ayat ('' = whole surahs only)
  /// Surahs this recording doesn't have yet; those play in the first reciter's voice.
  final Set<int> missing;

  /// Recordings that exist only as whole surahs (another riwayah, an old recording).
  bool get surahOnly => everyAyah.isEmpty && timingAsset == null;
  final String? timingAsset;
}

const _mq = 'https://cdn.mp3quran.net/audio/';
const reciters = [
  Reciter('mishary-alafasy/r1', 'مشاري راشد العفاسي', '${_mq}mishary-alafasy/r1/', 'Alafasy_128kbps'),
  Reciter('abdulbasit-abdulsamad/r3', 'عبد الباسط عبد الصمد · مرتل', '${_mq}abdulbasit-abdulsamad/r3/', 'Abdul_Basit_Murattal_192kbps'),
  Reciter('abdulbasit-abdulsamad/r1', 'عبد الباسط عبد الصمد · مجوّد', '${_mq}abdulbasit-abdulsamad/r1/', 'AbdulSamad_64kbps_QuranExplorer.Com'),
  Reciter('muhammad-minshawi/r1', 'محمد صديق المنشاوي · مرتل', '${_mq}muhammad-minshawi/r1/', 'Minshawy_Murattal_128kbps'),
  Reciter('muhammad-minshawi/r2', 'محمد صديق المنشاوي · مجوّد', '${_mq}muhammad-minshawi/r2/', 'Minshawy_Mujawwad_192kbps'),
  Reciter('mahmoud-husary/r1', 'محمود خليل الحصري · مرتّل (مصحف الإذاعة)', '${_mq}mahmoud-husary/r1/', 'Husary_128kbps'),
  Reciter('mahmoud-husary/r2', 'محمود خليل الحصري · المصحف المجوّد', '${_mq}mahmoud-husary/r2/', 'Husary_Mujawwad_64kbps'),
  Reciter('mahmoud-banna/r1', 'محمود علي البنا', '${_mq}mahmoud-banna/r1/', 'mahmoud_ali_al_banna_32kbps'),
  Reciter('muhammad-tablawi/r1', 'محمد الطبلاوي', '${_mq}muhammad-tablawi/r1/', 'Mohammad_al_Tablaway_128kbps'),
  Reciter('maher-muaiqly/r1', 'ماهر المعيقلي', '${_mq}maher-muaiqly/r1/', 'MaherAlMuaiqly128kbps'),
  Reciter('saud-shuraim/r1', 'سعود الشريم', '${_mq}saud-shuraim/r1/', 'Saood_ash-Shuraym_128kbps'),
  Reciter('yasser-dosari/r1', 'ياسر الدوسري', '${_mq}yasser-dosari/r1/', 'Yasser_Ad-Dussary_128kbps'),
  Reciter('nasser-qatami/r1', 'ناصر القطامي', '${_mq}nasser-qatami/r1/', 'Nasser_Alqatami_128kbps'),
  Reciter('ali-hudhaifi/r1', 'علي الحذيفي', '${_mq}ali-hudhaifi/r1/', 'Hudhaify_128kbps'),
  Reciter('mustafa-ismail/r1', 'مصطفى إسماعيل · مرتل', '${_mq}mustafa-ismail/r1/', 'Mustafa_Ismail_48kbps'),
  Reciter('abdulrahman-sudais/r1', 'عبد الرحمن السديس', '${_mq}abdulrahman-sudais/r1/', 'Abdurrahmaan_As-Sudais_192kbps'),
  Reciter('saad-ghamdi/r1', 'سعد الغامدي', '${_mq}saad-ghamdi/r1/', 'Ghamadi_40kbps'),
  Reciter('ahmad-ajmi/r1', 'أحمد العجمي', '${_mq}ahmad-ajmi/r1/', 'Ahmed_ibn_Ali_al-Ajamy_128kbps_ketaballah.net'),
  Reciter('abubakr-shatri/r1', 'أبو بكر الشاطري', '${_mq}abubakr-shatri/r1/', 'Abu_Bakr_Ash-Shaatree_128kbps'),
  Reciter('muhammad-ayyub/r1', 'محمد أيوب', '${_mq}muhammad-ayyub/r1/', 'Muhammad_Ayyoub_128kbps'),
  Reciter('muhammad-jibreel/r1', 'محمد جبريل', '${_mq}muhammad-jibreel/r1/', 'Muhammad_Jibreel_128kbps'),
  Reciter('salah-budair/r1', 'صلاح البدير', '${_mq}salah-budair/r1/', 'Salah_Al_Budair_128kbps'),
  Reciter('abdullah-juhani/r1', 'عبد الله الجهني', '${_mq}abdullah-juhani/r1/', 'Abdullaah_3awwaad_Al-Juhaynee_128kbps'),
  Reciter('hani-rifai/r1', 'هاني الرفاعي', '${_mq}hani-rifai/r1/', 'Hani_Rifai_192kbps'),
  Reciter('abdullah-basfar/r1', 'عبد الله بصفر', '${_mq}abdullah-basfar/r1/', 'Abdullah_Basfar_192kbps'),
  Reciter('fares-abbad/r1', 'فارس عباد', '${_mq}fares-abbad/r1/', 'Fares_Abbad_64kbps'),
  Reciter('khalid-qahtani/r1', 'خالد القحطاني', '${_mq}khalid-qahtani/r1/', 'Khaalid_Abdullaah_al-Qahtaanee_192kbps'),
  Reciter('islam-sobhi/r1', 'إسلام صبحي · مرتل', '', '', timingAsset: 'assets/quran/islam_sobhi.json'),
  // whole surahs (mp3quran.net, all 114)
  Reciter('mustafa-ismail/r2', 'مصطفى إسماعيل · مجوّد', '${_mq}mustafa-ismail/r2/', ''),
  Reciter('khalid-jalil/r1', 'خالد الجليل', '${_mq}khalid-jalil/r1/', ''),
  Reciter('raad-kurdi/r1', 'رعد محمد الكردي', '${_mq}raad-kurdi/r1/', ''),
  Reciter('muhammad-muhaisni/r1', 'محمد المحيسني', '${_mq}muhammad-muhaisni/r1/', ''),
  Reciter('ahmad-nufais/r1', 'أحمد النفيس', '${_mq}ahmad-nufais/r1/', ''),
  Reciter('peshawa-kurdi/r1', 'بيشه وا قادر الكردي', '${_mq}peshawa-kurdi/r1/', ''),
  Reciter('muhammad-luhaidan/r1', 'محمد اللحيدان', '${_mq}muhammad-luhaidan/r1/', ''),
  Reciter('idrees-abkar/r1', 'إدريس أبكر', '${_mq}idrees-abkar/r1/', ''),
  Reciter('ali-jaber/r1', 'علي جابر', '${_mq}ali-jaber/r1/', ''),
  Reciter('abdullah-matrood/r1', 'عبد الله المطرود', '${_mq}abdullah-matrood/r1/', ''),
  Reciter('abdullah-mousa/r1', 'عبد الله الموسى', '${_mq}abdullah-mousa/r1/', ''),
  Reciter('salah-bukhatir/r1', 'صلاح بو خاطر', '${_mq}salah-bukhatir/r1/', ''),
  Reciter('haitham-dukhain/r1', 'هيثم الدخين · حفص', '${_mq}haitham-dukhain/r1/', ''),
  Reciter('abdulrasheed-sufi/r3', 'عبد الرشيد صوفي · حفص', '${_mq}abdulrasheed-sufi/r3/', ''),
  Reciter('ayman-suwaid/r1', 'أيمن رشدي سويد · المصحف المعلّم', 'https://server15.mp3quran.net/a-rushdi/Almusshaf-Al-Mo-lim/', ''),
  // whole surahs only: Minshawi's 1387 AH recording and other riwayat (mp3quran.net)
  Reciter('muhammad-minshawi/r4', 'المنشاوي · تسجيل 1387هـ', '${_mq}muhammad-minshawi/r4/', '', missing: {16, 23, 24, 35}),
  Reciter('mahmoud-husary/r3', 'الحصري · ورش عن نافع', '${_mq}mahmoud-husary/r3/', ''),
  Reciter('mahmoud-husary/r5', 'الحصري · قالون عن نافع', '${_mq}mahmoud-husary/r5/', ''),
  Reciter('mahmoud-husary/r4', 'الحصري · الدوري عن أبي عمرو', '${_mq}mahmoud-husary/r4/', ''),
  Reciter('ahmad-deeban/r2', 'أحمد ديبان · شعبة عن عاصم', '${_mq}ahmad-deeban/r2/', ''),
  Reciter('ahmad-deeban/r4', 'أحمد ديبان · البزي عن ابن كثير', '${_mq}ahmad-deeban/r4/', ''),
];

Reciter reciterById(String id) => reciters.firstWhere((r) => r.id == id, orElse: () => reciters.first);
String _p3(int n) => n.toString().padLeft(3, '0');
String surahUrl(Reciter r, int n) => r.missing.contains(n) ? surahUrl(reciters.first, n) : '${r.server}${_p3(n)}.mp3';
Future<String> reciterPreviewUrl(Reciter reciter) async {
  final asset = reciter.timingAsset;
  return asset == null ? surahUrl(reciter, 1) : (await _TimedChapter.load(asset, 1)).url;
}

String ayahUrl(Reciter r, int s, int a) => 'https://everyayah.com/data/${r.everyAyah}/${_p3(s)}${_p3(a)}.mp3';

/// Timing offsets belong to the exact recording URL in the same chapter entry.
class _TimedChapter {
  const _TimedChapter(this.url, this.ayat);
  final String url;
  final List<({int start, int end})> ayat;

  static final _catalogs = <String, Map<String, dynamic>>{};

  static Future<_TimedChapter> load(String asset, int surah) async {
    final chapters = _catalogs[asset] ??=
        jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>;
    final chapter = chapters['$surah'] as List<dynamic>;
    return _TimedChapter(chapter[0] as String, [
      for (final range in chapter[1] as List<dynamic>)
        (start: range[0] as int, end: range[1] as int),
    ]);
  }
}

/// One shared player for recitation and dua audio, so only one thing plays at a time.
class Listen {
  static final player = AudioPlayer();
  static final now = ValueNotifier<String?>(null); // key of what's playing
  static bool _wired = false;

  static Future<void> toggle(String key, String url, {String? filePath}) async {
    if (Recitation.I.playing) await Recitation.I.stop();
    if (!_wired) {
      _wired = true;
      player.onPlayerComplete.listen((_) => now.value = null);
    }
    if (now.value == key) {
      await player.stop();
      now.value = null;
      return;
    }
    now.value = key;
    try {
      final local = await localFile(key);
      if (filePath != null || await local.exists()) {
        await player.play(DeviceFileSource(filePath ?? local.path));
      } else {
        await player.play(UrlSource(url));
      }
    } catch (_) {
      now.value = null;
    }
  }

  static Future<void> stop() async {
    await player.stop();
    now.value = null;
  }
}

/// Ayah-by-ayah recitation: plays a queue of ayat, exposes the one being read (for highlighting),
/// can repeat the current ayah, and uses downloaded files when present (offline).
class Recitation extends ChangeNotifier {
  static final I = Recitation._();
  Recitation._() {
    _p.positionUpdater = TimerPositionUpdater(
      getPosition: _p.getCurrentPosition,
      interval: const Duration(milliseconds: 60),
    );
    _p.onPositionChanged.listen(_followTimedPosition);
    _p.onPositionChanged.listen(_saveListeningPosition);
    _p.onPlayerComplete.listen((_) {
      if (_pendingRequest != null) return;
      _loadedTimedSurah = null;
      _next();
    });
  }
  final _p = AudioPlayer();
  _TimedChapter? _timedChapter;
  int? _loadedTimedSurah;
  int _request = 0;
  int? _pendingRequest;
  Future<void> _playerActions = Future.value();
  List<(int, int)> queue = [];
  int index = -1;
  bool repeatAyah = false;
  String reciterId = reciters.first.id;
  double speed = 1.0;
  static const speeds = [0.75, 1.0, 1.25, 1.5];

  // ---- sleep timer: fades out over the last 10 seconds, or stops at the end of the surah ----
  DateTime? sleepAt;
  bool sleepEndOfSurah = false;
  Timer? _sleepT;
  bool get sleepOn => sleepAt != null || sleepEndOfSurah;

  /// Minutes left on the sleep timer (rounded up), or null.
  int? get sleepMinutes => sleepAt == null ? null : (sleepAt!.difference(DateTime.now()).inSeconds / 60).ceil().clamp(0, 999);

  void setSleep(Duration? d, {bool endOfSurah = false}) {
    _sleepT?.cancel();
    sleepAt = d == null ? null : DateTime.now().add(d);
    sleepEndOfSurah = endOfSurah;
    _p.setVolume(1);
    if (sleepAt != null) {
      var lastMin = sleepMinutes;
      _sleepT = Timer.periodic(const Duration(seconds: 1), (_) async {
        final left = sleepAt!.difference(DateTime.now()).inMilliseconds / 1000;
        if (left <= 0) {
          await stop();
          return;
        }
        if (left <= 10) await _p.setVolume((left / 10).clamp(0.0, 1.0));
        if (sleepMinutes != lastMin) {
          lastMin = sleepMinutes;
          notifyListeners();
        }
      });
    }
    notifyListeners();
  }

  /// Cycles the playback speed (0.75x → 1x → 1.25x → 1.5x).
  Future<void> cycleSpeed() async {
    speed = speeds[(speeds.indexOf(speed) + 1) % speeds.length];
    notifyListeners();
    try {
      await _p.setPlaybackRate(speed);
    } catch (_) {}
  }

  /// Jumps to the previous (-1) or next (+1) ayah in the queue.
  Future<void> skip(int d) async {
    if (!playing) return;
    if (whole != null) {
      // continuous: previous / next surah
      final n = (whole! + d).clamp(1, 114);
      if (n == whole) return;
      whole = n;
      notifyListeners();
      await _playWhole();
      return;
    }
    final i = (index + d).clamp(0, queue.length - 1);
    if (i == index) return;
    index = i;
    notifyListeners();
    await _play();
  }

  (int, int)? get current => index >= 0 && index < queue.length ? queue[index] : null;
  bool get playing => current != null || whole != null;

  /// The surah playing as one continuous recording (no ayah-by-ayah), when chosen or when the
  /// reciter only exists as whole surahs.
  int? whole;
  static const _resumeKey = 'quran.listening';
  int _savedSecond = -1;
  (String, int, int, int)? lastListening;

  Future<void> loadListeningPosition() async {
    final value = (await SharedPreferences.getInstance()).getStringList(_resumeKey);
    if (value == null || value.length != 4 || !reciters.any((r) => r.id == value.first)) return;
    final surah = int.tryParse(value[1]), ayah = int.tryParse(value[2]), ms = int.tryParse(value[3]);
    if (surah == null || surah < 1 || surah > 114 || ayah == null || ayah < 0 || ms == null || ms < 0) return;
    lastListening = (value.first, surah, ayah, ms);
    notifyListeners();
  }

  void _saveListeningPosition(Duration time) {
    if (_pendingRequest != null || !playing || time.inSeconds == _savedSecond) return;
    final verse = current;
    final surah = whole ?? verse!.$1;
    final ayah = whole == null ? verse!.$2 : 0;
    final reciter = reciterId, ms = time.inMilliseconds;
    _savedSecond = time.inSeconds;
    lastListening = (reciter, surah, ayah, ms);
    unawaited(SharedPreferences.getInstance().then((prefs) => prefs.setStringList(_resumeKey, [reciter, '$surah', '$ayah', '$ms'])));
  }

  Future<void> resumeListening(int ayahCount) async {
    final saved = lastListening;
    if (saved == null) return;
    final (reciter, surah, ayah, ms) = saved;
    await start(ayah == 0 ? [(surah, 1)] : [for (var i = ayah; i <= ayahCount; i++) (surah, i)], reciter, continuous: ayah == 0);
    if (reciterId == reciter && (whole == surah || current == (surah, ayah))) {
      await _p.seek(Duration(milliseconds: ms));
    }
  }

  /// Preview audio pauses the active recitation without clearing its queue or position.
  Future<void> Function() pauseForPreview() {
    final request = _request;
    final paused = _p.state == PlayerState.playing ? _p.pause() : null;
    return () async {
      await paused;
      if (paused != null && request == _request && _p.state == PlayerState.paused) await _p.resume();
    };
  }

  Future<void> start(List<(int, int)> ayat, String reciter, {int from = 0, bool? continuous}) async {
    await Listen.stop();
    reciterId = reciter;
    _savedSecond = -1;
    if (ayat.isNotEmpty && ((continuous ?? Settings.I.wholeSurah) || reciterById(reciter).surahOnly)) {
      queue = [];
      index = -1;
      whole = ayat[from.clamp(0, ayat.length - 1)].$1;
      notifyListeners();
      await _playWhole();
      return;
    }
    whole = null;
    queue = ayat;
    index = from;
    notifyListeners();
    await _play();
  }

  // Serialize player commands so a slow seek cannot finish after a newer stop or selection.
  Future<void> _updatePlayer(Future<void> Function() action) {
    final request = ++_request;
    _pendingRequest = request;
    return _playerActions = _playerActions.then((_) async {
      if (request != _request) return;
      try {
        await action();
      } catch (_) {
        if (request == _request && playing) unawaited(stop());
      } finally {
        if (_pendingRequest == request) _pendingRequest = null;
      }
    });
  }

  Future<Source> _chapterSource(Reciter reciter, int surah, _TimedChapter? chapter) async {
    // The older MP3Quran downloads have different timing offsets.
    final key = chapter == null ? 'surah_${reciter.id}_$surah' : 'timed_surah_${reciter.id}_$surah';
    final file = await localFile(key);
    return await file.exists()
        ? DeviceFileSource(file.path)
        : UrlSource(chapter?.url ?? surahUrl(reciter, surah));
  }

  Future<void> _playWhole() {
    _savedSecond = -1;
    final surah = whole;
    if (surah == null) return Future.value();
    final reciter = reciterById(reciterId);
    return _updatePlayer(() async {
      _timedChapter = null;
      _loadedTimedSurah = null;
      final asset = reciter.timingAsset;
      final chapter = asset == null ? null : await _TimedChapter.load(asset, surah);
      await _p.stop();
      await _p.play(await _chapterSource(reciter, surah, chapter));
      if (speed != 1.0) await _p.setPlaybackRate(speed);
    });
  }

  Future<void> _play() {
    _savedSecond = -1;
    final ayah = current;
    if (ayah == null) return Future.value();
    final reciter = reciterById(reciterId);
    return _updatePlayer(() async {
      final asset = reciter.timingAsset;
      if (asset != null) {
        final sameChapter = _loadedTimedSurah == ayah.$1 && _p.state == PlayerState.playing;
        final chapter = sameChapter ? _timedChapter! : await _TimedChapter.load(asset, ayah.$1);
        final start = Duration(milliseconds: chapter.ayat[ayah.$2 - 1].start);
        if (sameChapter) {
          await _p.seek(start);
        } else {
          await _p.stop();
          await _p.play(await _chapterSource(reciter, ayah.$1, chapter), position: start);
          if (speed != 1.0) await _p.setPlaybackRate(speed);
        }
        _timedChapter = chapter;
        _loadedTimedSurah = ayah.$1;
        return;
      }

      _timedChapter = null;
      _loadedTimedSurah = null;
      final f = await localFile('ayah_${reciter.id}_${ayah.$1}_${ayah.$2}');
      await _p.stop();
      await _p.play(await f.exists() ? DeviceFileSource(f.path) : UrlSource(ayahUrl(reciter, ayah.$1, ayah.$2)));
      if (speed != 1.0) await _p.setPlaybackRate(speed);
    });
  }

  void _followTimedPosition(Duration position) {
    final chapter = _timedChapter;
    final ayah = current;
    if (_pendingRequest != null || chapter == null || ayah == null || _loadedTimedSurah != ayah.$1) return;
    final range = chapter.ayat[ayah.$2 - 1];
    final now = position.inMilliseconds;
    if (now < range.end) return;
    final next = index + 1 < queue.length ? queue[index + 1] : null;
    if (!repeatAyah && next == (ayah.$1, ayah.$2 + 1)) {
      final nextStart = chapter.ayat[ayah.$2].start;
      // Keep the original recording continuous across short pauses between adjacent ayat.
      if (nextStart - range.end <= 1200) {
        if (now >= nextStart) {
          index++;
          notifyListeners();
        }
        return;
      }
    }
    _next();
  }

  void _next() {
    if (!playing) return;
    if (whole != null) {
      if (repeatAyah) {
        _playWhole(); // repeat the surah
      } else {
        stop();
      }
      return;
    }
    if (sleepEndOfSurah && !repeatAyah) {
      final c = current!;
      final nx = index + 1 < queue.length ? queue[index + 1] : null;
      if (nx == null || nx.$1 != c.$1) {
        stop();
        return;
      }
    }
    if (!repeatAyah) index++;
    notifyListeners();
    if (playing) {
      _play();
    } else {
      stop();
    }
  }

  void toggleRepeat() {
    repeatAyah = !repeatAyah;
    notifyListeners();
  }

  Future<void> stop() async {
    _sleepT?.cancel();
    sleepAt = null;
    sleepEndOfSurah = false;
    index = -1;
    queue = [];
    whole = null;
    notifyListeners();
    await _updatePlayer(() async {
      _timedChapter = null;
      _loadedTimedSurah = null;
      await _p.stop();
      await _p.setVolume(1);
    });
  }

  /// Downloads every ayah of a surah for offline listening; returns false if it failed.
  static Future<bool> downloadSurah(String reciter, int surah, int count, void Function(double) progress) async {
    final r = reciterById(reciter);
    final asset = r.timingAsset;
    if (asset != null || r.surahOnly) {
      final chapter = asset == null ? null : await _TimedChapter.load(asset, surah);
      final key = chapter == null ? 'surah_${r.id}_$surah' : 'timed_surah_${r.id}_$surah';
      final exists = await (await localFile(key)).exists();
      final ok = exists || await download(key, chapter?.url ?? surahUrl(r, surah), progress: progress) != null;
      if (ok) progress(1);
      return ok;
    }
    for (var a = 1; a <= count; a++) {
      final key = 'ayah_${r.id}_${surah}_$a';
      if (!await (await localFile(key)).exists()) {
        if (await download(key, ayahUrl(r, surah, a)) == null) return false;
      }
      progress(a / count);
    }
    return true;
  }

  static Future<bool> isDownloaded(String reciter, int surah, int count) async {
    final r = reciterById(reciter);
    final key = r.timingAsset != null
        ? 'timed_surah_${r.id}_$surah'
        : r.surahOnly
        ? 'surah_${r.id}_$surah'
        : 'ayah_${r.id}_${surah}_$count';
    return (await localFile(key)).exists();
  }
}

Future<Directory> _dir(String sub) async {
  final d = Directory('${(await getApplicationSupportDirectory()).path}/$sub');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

Future<File> localFile(String key) async => File('${(await _dir('audio')).path}/${key.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_')}.mp3');

/// Downloads [url] into the app's storage; reports 0..1 progress.
Future<File?> download(String key, String url, {void Function(double)? progress}) async {
  final f = await localFile(key);
  final client = http.Client();
  Directory? scratch;
  try {
    final req = await client.send(http.Request('GET', Uri.parse(url))..headers['User-Agent'] = 'Mozilla/5.0 Sakina');
    if (req.statusCode != 200) return null;
    final total = req.contentLength ?? 0;
    scratch = await f.parent.createTemp('audio-');
    final partial = File('${scratch.path}/partial');
    final sink = partial.openWrite();
    var got = 0;
    try {
      await for (final chunk in req.stream.timeout(const Duration(seconds: 25))) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) progress?.call((got / total).clamp(0.0, 1.0));
      }
    } finally {
      await sink.close();
    }
    if (got == 0 || (total > 0 && got != total)) return null;
    return await partial.rename(f.path);
  } catch (_) {
    return null;
  } finally {
    client.close();
    try {
      await scratch?.delete(recursive: true);
    } catch (_) {}
  }
}

/// Native helpers (MainActivity): a content:// URI the system can play as a notification sound.
class NativeFiles {
  static const _ch = MethodChannel('sakina/files');
  static Future<String?> soundUri(String path) async {
    try {
      return await _ch.invokeMethod<String>('soundUri', {'path': path});
    } catch (_) {
      return null;
    }
  }

  /// Copies a bundled raw sound to a playable file (for previews in the app).
  static Future<String?> rawFile(String name) async {
    try {
      return await _ch.invokeMethod<String>('rawFile', {'name': name});
    } catch (_) {
      return null;
    }
  }

  /// Pushes the upcoming prayers to the home-screen widget (JSON list of {n: name, t: epochMillis}).
  static Future<void> updateWidget(String json) async {
    try {
      await _ch.invokeMethod('widget', {'data': json});
    } catch (_) {}
  }

  /// The app-open basmala, Minshawi (res/raw/intro_basmala). The native side plays it only when the ringer is on.
  /// Returns true when the voice actually started (ringer on), so the splash can wait for «الرحيم».
  static Future<bool> chime() async {
    try {
      return await _ch.invokeMethod('chime') == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openAutostart() async {
    try {
      await _ch.invokeMethod('autostart');
    } catch (_) {}
  }
}

/// Hisn al-Muslim chapter audio from hisnmuslim.com, matched to our chapters by their titles.
class HisnAudio {
  static List<(String, String)>? _doors;

  static Future<String?> urlFor(String chapterTitle) async {
    try {
      if (_doors == null) {
        final r = await http.get(Uri.parse('https://www.hisnmuslim.com/api/ar/husn_ar.json'));
        final j = jsonDecode(utf8.decode(r.bodyBytes).replaceFirst('﻿', '')) as Map<String, dynamic>;
        _doors = [for (final d in (j.values.first as List)) (d['TITLE'] as String, (d['AUDIO_URL'] as String).replaceFirst('http://', 'https://'))];
      }
      String norm(String s) => s.replaceAll(RegExp('[أإآ]'), 'ا').replaceAll('ة', 'ه').replaceAll('ى', 'ي');
      final words = norm(chapterTitle).split(' ').where((w) => w.length > 2 && w != 'الاذكار' && w != 'اذكار' && w != 'دعاء').toList();
      (String, String)? best;
      var score = 0;
      for (final d in _doors!) {
        final t = norm(d.$1);
        final s = words.where((w) => t.contains(w.replaceFirst('ال', ''))).length;
        if (s > score) {
          score = s;
          best = d;
        }
      }
      return best?.$2;
    } catch (_) {
      return null;
    }
  }
}
