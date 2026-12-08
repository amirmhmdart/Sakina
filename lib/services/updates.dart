import 'package:path_provider/path_provider.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';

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
const kGitHubStore = appFlavor == 'github';
const kPlayStore = !kGitHubStore;

class Updates {
  static const _api = 'https://api.github.com/repos/amirmhmdart/Sakina/releases?per_page=6';
  static const _page = 'https://github.com/amirmhmdart/Sakina/releases/latest';
  static const _lastKey = 'updates.last';
  static const _skipKey = 'updates.skip';
  static const _seenKey = 'updates.seen'; // the version whose «what's new» was shown
  static const _playKey = 'updates.play'; // Sakina's Google Play link, once it's announced on GitHub
  static const _playShownKey = 'updates.playShown'; // when the «move to Play» note was last shown

  /// The Google Play link to offer (GitHub builds only), at most once every 3 days, or null.
  static Future<String?> playMove() async {
    if (kPlayStore) return null;
    final sp = await SharedPreferences.getInstance();
    final url = sp.getString(_playKey);
    if (url == null) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (sp.getInt(_playShownKey) ?? 0) < const Duration(days: 3).inMilliseconds) return null;
    await sp.setInt(_playShownKey, now);
    return url;
  }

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
    if (!kGitHubStore) return null;
    final version = AppVersion.installed;
    if (version == null) return null;
    final sp = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - (sp.getInt(_lastKey) ?? 0) < const Duration(hours: 12).inMilliseconds) return null;
    try {
      final r = await http.get(Uri.parse(_api), headers: {'Accept': 'application/vnd.github+json', 'User-Agent': 'Sakina-app'}).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      await sp.setInt(_lastKey, now);
      final list = jsonDecode(r.body) as List;
      // Sakina moved to Google Play: a Play link in the newest release's notes turns on the «move to Play» note
      for (final e in list) {
        final j = e as Map<String, dynamic>;
        if (j['draft'] == true) continue;
        final m = RegExp(r'https://play\.google\.com/[^\s)\]>"]+').firstMatch(j['body'] as String? ?? '');
        if (m != null) {
          await sp.setString(_playKey, m.group(0)!);
        } else {
          await sp.remove(_playKey);
        }
        break;
      }
      for (final e in list) {
        final j = e as Map<String, dynamic>;
        if (j['draft'] == true) continue;
        final tag = (j['tag_name'] ?? j['name'] ?? '') as String;
        if (!newer(tag, version)) return null; // the newest one isn't newer: nothing to say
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
    if (!kGitHubStore) return 'حدّث سكينة من المتجر';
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

  /// Fresh installs and upgrades use the same marker after entering the home screen.
  static Future<bool> firstRunOfVersion() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getString(_seenKey) != _notesMark;
  }

  /// The version name alone was reused across builds (1.0.7 shipped as 3025, 3027, 3028), so a phone
  /// that already had one 1.0.7 never saw the notes again. The mark is the version plus a fingerprint
  /// of the notes themselves: new notes always show once, the same notes never repeat.
  static String get _notesMark {
    var h = 0;
    for (final card in [...whatsNew, ...whatsNewBefore]) {
      for (final u in '$card'.codeUnits) {
        h = (h * 31 + u) & 0x3fffffff;
      }
    }
    return '${AppVersion.installed ?? ''}#${h.toRadixString(36)}';
  }

  /// Records cards as read after the release sheet has been shown.
  static Future<void> markSeen() async => (await SharedPreferences.getInstance()).setString(_seenKey, _notesMark);
}

enum WhatsNewTarget { today, prayerTracking, settings, fajrWake, adhanSound, diagnosis, voices, reciters, adhkar, quran, tajweed, tajweedPdf, notifications, appearance, tour, watchInfo, quranSettings }

/// Release cards shown once after entering Sakina, with a destination for each card.
const whatsNew = [
  ('إيقاف الأذان من الهاتف', 'تحكّم في الأذان من أزرار الصوت من غير واجهة البث، أو اقلب الهاتف لو مستشعر الحركة متاح.', WhatsNewTarget.adhanSound),
  ('قارئ مصحف التجويد', 'نزّل النسخة الكاملة مرة واحدة من داخل سكينة، واقرأ الصفحات وكبّرها من غير إنترنت.', WhatsNewTarget.tajweedPdf),
  ('مشغّل الرقية الشرعية', 'استمع لآيات الرقية بأصوات قرّاء جاهزة، أو أضف تسجيلًا من جهازك.', WhatsNewTarget.adhkar),
  ('مراجعة تسجيلات الأذان', 'اتشالت تسجيلات كانت بتبدأ من منتصف الأذان. سكينة ترجع للصوت الأساسي لو كان واحد منها مختار عندك.', WhatsNewTarget.voices),
  ('تنبيهات أهدأ من أول استخدام', 'الأذان هو التنبيه الأساسي. اختار التذكيرات الإضافية من الإعدادات، واسمع دعاء الشيخ الشعراوي والأصوات الجاهزة قبل الاختيار، أو أضف تسجيلاتك.', WhatsNewTarget.adhanSound),
  ('منبّه السَّحَر والفجر', 'اضبط منبّهك قبل أذان الفجر أو بعده أو قبل الشروق. وشوف وقت الضحى التقريبي في شاشة اليوم وفعّل تذكيره من الإعدادات.', WhatsNewTarget.fajrWake),
  ('متابعة صلوات الأيام السابقة', 'ارجع لأي يوم من شاشة اليوم وراجع الصلوات المسجّلة، أو سجّل صلاة فاتك تسجيلها أو صلّيتها قضاءً.', WhatsNewTarget.today),
  ('أيام القراءة والأذكار المتتابعة', 'تابع أيامك المتواصلة من ويدجت وِردك وويدجت ذكر الوقت على الشاشة الرئيسية.', WhatsNewTarget.tour),
  ('أرباع المصحف', 'انتقل من تبويب القرآن إلى بداية أي ربع، وشوف اسم السورة ورقم الآية.', WhatsNewTarget.quran),
  ('معاينات الساعة بالسحب', 'تنقّل بين صور فعلية لشاشات الصلاة والقرآن والأذكار داخل إطار دائري.', WhatsNewTarget.watchInfo),
  ('تحسينات اليوم والأذكار والقبلة', 'ألوان زجاجية محايدة، وترتيب أوضح للأذكار، وإرشادات لضبط بوصلة القبلة، وتذكير بسنّة فجر الجمعة.', WhatsNewTarget.today),
  ('المساجد القريبة', 'ابدأ البحث من قسم المزيد وافتح النتائج في خرائط Google.', WhatsNewTarget.tour),
];

const whatsNewBeforeVersion = '1.1.2';
final whatsNewBefore = [
  for (final (title, body, _) in _release112) (title, body),
];

const _release112 = [
  ('إعدادات المصحف من الترس', 'المشغّل بيتبع وضع المصحف. ومن الترس تقدر تفتح قارئ PDF لمصحف التجويد.', WhatsNewTarget.quranSettings),
  ('الجديد في أي وقت', 'ابحث عن إعداد، وراجع تفاصيل آخر ثلاثة إصدارات في أي وقت.', WhatsNewTarget.settings),
  ('دعاء بعد الأذان', 'صوت الشيخ الشعراوي هو الاختيار الأساسي، وتقدر تختار النص فقط أو الإيقاف.', WhatsNewTarget.adhanSound),
  ('متابعة الصلاة', 'شوف اللي سجّلته من الخمس صلوات، وعلّم على كل صلاة من حسابك.', WhatsNewTarget.prayerTracking),
  ('جولة أسهل في سكينة', 'اختار الجزء اللي يهمك من فهرس الجولة.', WhatsNewTarget.tour),
  ('سكينة على الساعة', 'شوف المزايا ومعاينات واجهة Wear OS من صفحة عن سكينة.', WhatsNewTarget.watchInfo),
];

const _release111 = [
  ('الإعدادات بقت أسهل توصل لها', 'افتحها من أول «المزيد» أو من علامة الترس في «اليوم». الأذان والإشعارات والمواقيت والمظهر في أقسام واضحة.', WhatsNewTarget.settings),
  ('وطّي الأذان من الزراير', 'اختار لو الزرار يغيّر المستوى أو يوقف الأذان أو يفضل تحت تحكّم النظام. واختار قناة الصوت من نفس الصفحة.', WhatsNewTarget.adhanSound),
  ('اعرف حالة الأذان واختبره', 'شوف الموعد القادم والأذونات. تقدر تجرّبه دلوقتي أو بعد دقيقة والشاشة مقفولة.', WhatsNewTarget.diagnosis),
  ('منبّه إيقاظ للفجر', 'اختار المدة قبل الشروق أو بعد الأذان، وصوت نغمة أو صوت أذان الفجر.', WhatsNewTarget.fajrWake),
  ('أصوات أذان جديدة', 'أصوات منها محمد جازي عبدالله، وتقدر تختار ملف من موبايلك لكل الصلوات أو لصلاة واحدة.', WhatsNewTarget.voices),
  ('٣ قرّاء جدد', 'اسمع هيثم الدخين وعبد الرشيد صوفي والمصحف المعلّم بصوت أيمن رشدي سويد.', WhatsNewTarget.reciters),
  ('أذكار أكتر وأسهل توصل لها', 'اتوسّعت أذكار الصباح والمساء والنوم وتعويذ الأطفال. الدعاء والتسبيح والمفضّلة جنب البحث في «الأذكار».', WhatsNewTarget.adhkar),
  ('المصحف والختمة في مكان واحد', 'الختمة والمحفوظات في تبويب القرآن. افتح إعدادات القراءة والحفظ، أو نزّل خطوط الصفحات من Quran Foundation للقراءة من غير نت.', WhatsNewTarget.quran),
  ('دليل التجويد', 'شرح مختصر لأحكام التجويد الأساسية وأمثلة من القرآن برواية حفص.', WhatsNewTarget.tajweed),
  ('الإشعارات مرتبة حسب اللي يهمك', 'تنبيهات الصلاة الأول، وبعدها تذكيرات الأذكار والختمة، والجمعة والمناسبات وساعات الهدوء.', WhatsNewTarget.notifications),
  ('عبارة متجددة لكل صلاة', 'نفس العبارة تظهر في اليوم وشاشة الأذان والإشعار الموسّع. الآية أو الحديث معاهم المصدر.', WhatsNewTarget.today),
  ('المظهر في صفحة مستقلة', 'غيّر السما والتعتيم والحركة من «المظهر». المؤقّت والسبحة والذكر الجانبي ليهم صفحة الإضافات العائمة.', WhatsNewTarget.appearance),
];

final whatsNewOlder = [
  for (final (title, body, _) in _release111) (title, body),
];
