import 'package:path_provider/path_provider.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/about.dart' show appVersion;

/// A newer Sakina on GitHub: its version, what's new (plain text), and where to get it.
class Release {
  Release(this.version, this.notes, this.url);
  final String version;
  final String notes;
  final String url;
}

/// Checks Sakina's GitHub releases (at most twice a day, only the public release list; nothing about
/// the user is sent) and remembers which version the user chose to skip.
/// The Google Play build (flutter build appbundle --flavor play --dart-define=STORE=play): Play delivers
/// updates, so Sakina never looks for or installs one itself.
const kPlayStore = String.fromEnvironment('STORE') == 'play';

class Updates {
  static const _api = 'https://api.github.com/repos/amirmhmdart/Sakina/releases?per_page=6';
  static const _page = 'https://github.com/amirmhmdart/Sakina/releases/latest';
  static const _lastKey = 'updates.last';
  static const _skipKey = 'updates.skip';
  static const _seenKey = 'updates.seen'; // the version whose «what's new» was shown

  /// 0.9.10 > 0.9.2; "v0.9.3-beta" → [0, 9, 3].
  static List<int> _parts(String v) => RegExp(r'\d+').allMatches(v).take(3).map((m) => int.parse(m.group(0)!)).toList();
  static bool newer(String a, String b) {
    final x = _parts(a), y = _parts(b);
    for (var i = 0; i < 3; i++) {
      final p = i < x.length ? x[i] : 0, q = i < y.length ? y[i] : 0;
      if (p != q) return p > q;
    }
    return false;
  }

  /// A newer release the user hasn't skipped, or null. [force] ignores the twice-a-day limit.
  static Future<Release?> check({bool force = false}) async {
    final sp = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - (sp.getInt(_lastKey) ?? 0) < const Duration(hours: 12).inMilliseconds) return null;
    try {
      final r = await http.get(Uri.parse(_api), headers: {'Accept': 'application/vnd.github+json', 'User-Agent': 'Sakina-app'}).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      await sp.setInt(_lastKey, now);
      for (final e in jsonDecode(r.body) as List) {
        final j = e as Map<String, dynamic>;
        if (j['draft'] == true) continue;
        final tag = (j['tag_name'] ?? j['name'] ?? '') as String;
        if (!newer(tag, appVersion)) return null; // the newest one isn't newer: nothing to say
        final v = _parts(tag).join('.');
        if (!force && sp.getString(_skipKey) == v) return null;
        // the phone APK (not the watch one), else the release page
        var url = (j['html_url'] as String?) ?? _page;
        for (final a in (j['assets'] as List? ?? [])) {
          final name = ((a as Map)['name'] as String? ?? '').toLowerCase();
          if (name.endsWith('.apk') && !name.contains('wear') && !name.contains('watch')) {
            url = a['browser_download_url'] as String? ?? url;
            break;
          }
        }
        return Release(v, plain(j['body'] as String? ?? ''), url);
      }
    } catch (_) {
      // offline or rate-limited: try again next time
    }
    return null;
  }

  /// Downloads the APK into the app's cache (with progress 0..1) and opens Android's installer.
  /// Returns an Arabic error, or null when the installer opened.
  static Future<String?> install(Release r, void Function(double) progress) async {
    if (!r.url.endsWith('.apk')) return 'التحديث ده من غير ملف تسطيب، هنفتح صفحته';
    try {
      final client = http.Client();
      final res = await client.send(http.Request('GET', Uri.parse(r.url)));
      if (res.statusCode != 200) return 'التحميل ماكملش، جرّب تاني';
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/sakina-update.apk');
      final sink = f.openWrite();
      final total = res.contentLength ?? 0;
      var got = 0;
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) progress(got / total);
      }
      await sink.close();
      client.close();
      await const MethodChannel('sakina/files').invokeMethod('installApk', {'path': f.path});
      return null;
    } catch (_) {
      return 'التحميل ماكملش، اتأكد من النت';
    }
  }

  static Future<void> skip(String version) async => (await SharedPreferences.getInstance()).setString(_skipKey, version);

  /// Release notes written in Markdown, as calm plain lines (no #, *, links or images).
  static String plain(String md) {
    final out = <String>[];
    for (var l in const LineSplitter().convert(md)) {
      l = l.trim();
      if (l.isEmpty || l.startsWith('![') || l.startsWith('<') || l.startsWith('---') || l.startsWith('```')) continue;
      l = l.replaceAll(RegExp(r'^#+\s*'), '').replaceAll(RegExp(r'^[-*+]\s+'), '• ');
      l = l.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m.group(1)!).replaceAll(RegExp(r'[*_`]'), '');
      if (l.isNotEmpty) out.add(l);
    }
    return out.take(14).join('\n');
  }

  /// Whether this person used Sakina before this launch (set in main.dart, before onboarding).
  static bool existingUser = false;

  /// True once per version: right after an update, to show what's new (never on a fresh install).
  static Future<bool> firstRunOfVersion() async {
    final sp = await SharedPreferences.getInstance();
    final seen = sp.getString(_seenKey);
    await sp.setString(_seenKey, appVersion);
    if (seen == null) return existingUser; // updated from a version before this check existed
    return seen != appVersion;
  }

  /// Marks the current version as seen without showing anything (fresh installs).
  static Future<void> markSeen() async => (await SharedPreferences.getInstance()).setString(_seenKey, appVersion);
}

/// What's new in this version (shown once after updating).
/// Everything since the last GitHub release (0.9.3), short and in order of what people feel first.
const whatsNew = [
  ('الساعة بتنبّهك في وقتها', 'الأذان على ساعتك في كل صلاة، حتى لو الموبايل بعيد. وكل تنبيه ليه شاشته ونبضته: «نبضة التكبير» للأذان، نقرتين قبله، و3 للإقامة، ولمسة للأذكار.'),
  ('قبل الأذان والإقامة والأذكار على الساعة', 'بشاشات سكينة نفسها: عدّاد لحد الأذان، و«صلّيت» في الإقامة، وأول الذكر مع «اقرأ». ومن صفحة «التنبيهات» على الساعة اختار النبضة والصوت وكل صلاة.'),
  ('أنعم من الأول للآخر', 'تقليب المصحف من غير نتشة، والسكرول أخف، والرجوع لأي تاب فوري ومكانك محفوظ، والأبلكيشن بيفتح أسرع.'),
  ('المصحف صفحات', 'كل سورة بتفتح في المصحف صفحات زي الورقي، تقلّب يمين وشمال، في القراءة وفي الختمة.'),
  ('الأذكار أريح', 'العداد والأزرار تحت صباعك، واسحب يمين وشمال تنقل. وفضل كل ذكر باين بالدهبي، ومن «Aa» كبّر الخط وخليه عريض.'),
  ('مكانك في أي بلد عربي', 'دوّر على منطقتك من بين أكتر من 20 ألف مكان في 22 دولة، أو اختارها من بلدك ومحافظتك. وطريقة الحساب بتتظبط على بلدك، واسم منطقتك بيظهر حتى من غير نت.'),
  ('جرس سكينة', 'التنبيه قبل الأذان والإقامة بقى ليهم جرس خاص مختلف عن إشعارات الموبايل. وتقدر تختار صوت من عندك للتنبيه قبل الأذان.'),
  ('مصحف المدينة', 'نفس خط المصحف المطبوع في كل القرآن. كبّر الخط على مزاجك، ونزّل المصحف كله عشان يفتح من غير نت.'),
  ('الأذان أهدى', 'الشاشة بتطفي لوحدها بعد 15 ثانية. وقّفه بزرار الصوت أو اقلب الموبايل. ولكل صلاة مؤذن ودرجة صوت، وأذان النفيس من غير سكوت في أوله.'),
  ('شكل جديد', '20 لوحة للسما بألوان بتمشي معاها، وزجاج في كل حتة، و«سمايا» تختار لوحة لكل صفحة، وتعتيم للخلفية لو عايز الكلام أوضح.'),
  ('مكانك بالظبط', 'اسم منطقتك زي المعادي أو 15 مايو، والمواقيت بتتظبط لوحدها لو اتنقلت. والإشعارات بتتطلب لوحدها لو مقفولة.'),
  ('حاجات صغيرة حلوة', '«آية اليوم» بتتغير لما تدوس عليها، وأيقونة الكعبة في القبلة، والزكاة بسعر الذهب النهارده، والبحث في القرآن بالسورة أو الآية أو الكلمات، والأرقام بقت 1 2 3.'),
];
