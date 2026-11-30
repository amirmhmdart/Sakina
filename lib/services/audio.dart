import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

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
  RemoteAdhan('dl_abumuawiya', 'محمد أبو معاوية', 'Beautiful Azan', '${_gh}abu-muawiya-adhan.m4a'),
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
  const Reciter(this.id, this.name, this.server, this.everyAyah);
  final String id;
  final String name;
  final String server; // mp3quran: <server>/<001>.mp3
  final String everyAyah; // everyayah.com folder, for single ayat ('' = whole surahs only)

  /// Recordings that exist only as whole surahs (another riwayah, an old recording).
  bool get surahOnly => everyAyah.isEmpty;
}

const _mq = 'https://cdn.mp3quran.net/audio/';
const reciters = [
  Reciter('mishary-alafasy/r1', 'مشاري راشد العفاسي', '${_mq}mishary-alafasy/r1/', 'Alafasy_128kbps'),
  Reciter('abdulbasit-abdulsamad/r3', 'عبد الباسط عبد الصمد · مرتل', '${_mq}abdulbasit-abdulsamad/r3/', 'Abdul_Basit_Murattal_192kbps'),
  Reciter('abdulbasit-abdulsamad/r1', 'عبد الباسط عبد الصمد · مجوّد', '${_mq}abdulbasit-abdulsamad/r1/', 'AbdulSamad_64kbps_QuranExplorer.Com'),
  Reciter('muhammad-minshawi/r1', 'محمد صديق المنشاوي · مرتل', '${_mq}muhammad-minshawi/r1/', 'Minshawy_Murattal_128kbps'),
  Reciter('muhammad-minshawi/r2', 'محمد صديق المنشاوي · مجوّد', '${_mq}muhammad-minshawi/r2/', 'Minshawy_Mujawwad_192kbps'),
  Reciter('mahmoud-husary/r1', 'محمود خليل الحصري', '${_mq}mahmoud-husary/r1/', 'Husary_128kbps'),
  Reciter('mahmoud-banna/r1', 'محمود علي البنا', '${_mq}mahmoud-banna/r1/', 'mahmoud_ali_al_banna_32kbps'),
  Reciter('muhammad-tablawi/r1', 'محمد الطبلاوي', '${_mq}muhammad-tablawi/r1/', 'Mohammad_al_Tablaway_128kbps'),
  Reciter('maher-muaiqly/r1', 'ماهر المعيقلي', '${_mq}maher-muaiqly/r1/', 'MaherAlMuaiqly128kbps'),
  Reciter('saud-shuraim/r1', 'سعود الشريم', '${_mq}saud-shuraim/r1/', 'Saood_ash-Shuraym_128kbps'),
  Reciter('yasser-dosari/r1', 'ياسر الدوسري', '${_mq}yasser-dosari/r1/', 'Yasser_Ad-Dussary_128kbps'),
  Reciter('nasser-qatami/r1', 'ناصر القطامي', '${_mq}nasser-qatami/r1/', 'Nasser_Alqatami_128kbps'),
  Reciter('ali-hudhaifi/r1', 'علي الحذيفي', '${_mq}ali-hudhaifi/r1/', 'Hudhaify_128kbps'),
  // whole surahs only: Minshawi's 1387 AH recording and other riwayat (mp3quran.net)
  Reciter('muhammad-minshawi/r4', 'المنشاوي · تسجيل 1387هـ', '${_mq}muhammad-minshawi/r4/', ''),
  Reciter('mahmoud-husary/r3', 'الحصري · ورش عن نافع', '${_mq}mahmoud-husary/r3/', ''),
  Reciter('mahmoud-husary/r5', 'الحصري · قالون عن نافع', '${_mq}mahmoud-husary/r5/', ''),
  Reciter('mahmoud-husary/r4', 'الحصري · الدوري عن أبي عمرو', '${_mq}mahmoud-husary/r4/', ''),
  Reciter('ahmad-deeban/r2', 'أحمد ديبان · شعبة عن عاصم', '${_mq}ahmad-deeban/r2/', ''),
  Reciter('ahmad-deeban/r4', 'أحمد ديبان · البزي عن ابن كثير', '${_mq}ahmad-deeban/r4/', ''),
];

Reciter reciterById(String id) => reciters.firstWhere((r) => r.id == id, orElse: () => reciters.first);
String _p3(int n) => n.toString().padLeft(3, '0');
String surahUrl(Reciter r, int n) => '${r.server}${_p3(n)}.mp3';
String ayahUrl(Reciter r, int s, int a) => 'https://everyayah.com/data/${r.everyAyah}/${_p3(s)}${_p3(a)}.mp3';

/// One shared player for recitation and dua audio, so only one thing plays at a time.
class Listen {
  static final player = AudioPlayer();
  static final now = ValueNotifier<String?>(null); // key of what's playing
  static bool _wired = false;

  static Future<void> toggle(String key, String url) async {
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
      if (await local.exists()) {
        await player.play(DeviceFileSource(local.path));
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
    _p.onPlayerComplete.listen((_) => _next());
  }
  final _p = AudioPlayer();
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

  Future<void> start(List<(int, int)> ayat, String reciter, {int from = 0}) async {
    await Listen.stop();
    reciterId = reciter;
    if (ayat.isNotEmpty && (Settings.I.wholeSurah || reciterById(reciter).surahOnly)) {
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

  Future<void> _playWhole() async {
    final n = whole;
    if (n == null) return;
    final r = reciterById(reciterId);
    final f = await localFile('surah_${r.id}_$n');
    try {
      await _p.stop();
      await _p.play(await f.exists() ? DeviceFileSource(f.path) : UrlSource(surahUrl(r, n)));
      if (speed != 1.0) await _p.setPlaybackRate(speed);
    } catch (_) {
      await stop();
    }
  }

  Future<void> _play() async {
    final c = current;
    if (c == null) return;
    final r = reciterById(reciterId);
    final f = await localFile('ayah_${r.id}_${c.$1}_${c.$2}');
    try {
      await _p.stop();
      await _p.play(await f.exists() ? DeviceFileSource(f.path) : UrlSource(ayahUrl(r, c.$1, c.$2)));
      if (speed != 1.0) await _p.setPlaybackRate(speed);
    } catch (_) {
      await stop();
    }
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
    await _p.stop();
    await _p.setVolume(1);
    index = -1;
    queue = [];
    whole = null;
    notifyListeners();
  }

  /// Downloads every ayah of a surah for offline listening; returns false if it failed.
  static Future<bool> downloadSurah(String reciter, int surah, int count, void Function(double) progress) async {
    final r = reciterById(reciter);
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
    return (await localFile('ayah_${r.id}_${surah}_$count')).exists();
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
  try {
    final req = await http.Client().send(http.Request('GET', Uri.parse(url))..headers['User-Agent'] = 'Mozilla/5.0 Sakina');
    if (req.statusCode != 200) return null;
    final total = req.contentLength ?? 0;
    final sink = f.openWrite();
    var got = 0;
    await for (final chunk in req.stream) {
      sink.add(chunk);
      got += chunk.length;
      if (total > 0) progress?.call(got / total);
    }
    await sink.close();
    return f;
  } catch (_) {
    if (await f.exists()) await f.delete();
    return null;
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
  static Future<void> chime() async {
    try {
      await _ch.invokeMethod('chime');
    } catch (_) {}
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
