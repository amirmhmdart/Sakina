import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show BuildContext, MediaQuery, Size;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// The printed Madinah mushaf: KFGQPC's page fonts (QCF v2, one font per page, each word one glyph)
/// laid out on the print's 15 lines. The layout ships with the app (assets/quran/mushaf_lines.json.gz,
/// from quran.com); the fonts (~250 KB a page) come the first time a page opens, or all at once
/// from «نزّل المصحف كله», and stay on the phone.
class MushafGroup {
  const MushafGroup(this.s, this.a, this.words, this.end);
  final int s, a;
  final String words; // the word glyphs, space separated ('' if this line holds only the ayah's end)
  final String end; // the ayah-end ornament glyph, '' if the ayah goes on to the next line
}

class MushafLine {
  const MushafLine(this.n, this.groups);
  final int n; // 1–15
  final List<MushafGroup> groups;
}

class Mushaf {
  static List<List<MushafLine>> pages = [];
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
        final b = await rootBundle.load('assets/quran/mushaf_lines.json.gz');
        final raw = jsonDecode(utf8.decode(gzip.decode(b.buffer.asUint8List()))) as List;
        pages = [
          for (final p in raw)
            [
              for (final l in p as List)
                MushafLine(l[0] as int, [for (final g in l[1] as List) MushafGroup(g[0] as int, g[1] as int, g[2] as String, g[3] as String)]),
            ],
        ];
      }();

  /// Lines on [p] (1–604) with no words: the surah frames and the basmalas, by what follows them.
  static Map<int, (String, int)> extras(int p) {
    final lines = pages[p - 1];
    final last = p <= 2 ? 8 : 15;
    final have = {for (final l in lines) l.n};
    final out = <int, (String, int)>{}; // line → ('frame' | 'basmala', surah)
    var n = 1;
    while (n <= last) {
      if (have.contains(n)) {
        n++;
        continue;
      }
      final from = n;
      while (n <= last && !have.contains(n)) {
        n++;
      }
      final gap = n - from;
      final next = n <= last ? lines.firstWhere((l) => l.n == n).groups.first : null;
      final s = next != null ? next.s : lines.last.groups.last.s + 1;
      if (s > 114) continue;
      if (gap >= 2) {
        out[from] = ('frame', s);
        if (s != 9 && s != 1) out[from + 1] = ('basmala', s);
      } else if (s == 1 || s == 9 || next == null || from > 1) {
        out[from] = ('frame', s);
      } else {
        out[from] = ('basmala', s); // the frame closed the page before
      }
    }
    return out;
  }

  /// Every ayah's glyphs by page, for the long scroll: (s, a) → [(page, words, end)].
  static List<(int, String, String)> ayah(int s, int a) {
    final out = <(int, String, String)>[];
    final idx = _index[(s, a)];
    if (idx == null) return out;
    for (final p in idx) {
      for (final l in pages[p - 1]) {
        for (final g in l.groups) {
          if (g.s == s && g.a == a) out.add((p, g.words, g.end));
        }
      }
    }
    return out;
  }

  static final Map<(int, int), List<int>> _index = {};
  static bool get indexed => _index.isNotEmpty;
  static Future<void> index() async {
    await load();
    if (_index.isNotEmpty) return;
    for (var p = 1; p <= pages.length; p++) {
      for (final l in pages[p - 1]) {
        for (final g in l.groups) {
          final k = (g.s, g.a);
          final list = _index.putIfAbsent(k, () => []);
          if (list.isEmpty || list.last != p) list.add(p);
        }
      }
    }
  }

  /// Pages of a surah (first to last).
  static List<int> pagesOf(int s) {
    final out = <int>{};
    for (final e in _index.entries) {
      if (e.key.$1 == s) out.addAll(e.value);
    }
    return out.toList()..sort();
  }

  // ---------- one size for both ways of reading ----------

  /// A full printed line at size 40 is about this wide (and a line this tall), in every page font.
  static const _w40 = 660.0, _h40 = 72.0;

  /// The space a mushaf page gets on this screen (under the top bar, above the player's room).
  static Size pageArea(BuildContext context) {
    final m = MediaQuery.of(context);
    return Size(m.size.width - 20, m.size.height - (m.padding.top + 74) - (44 + m.padding.bottom));
  }

  /// The text size and line height of the printed page in [area]: 15 lines fill it, the longest
  /// meets its width. The long scroll uses the same, so both read at one size.
  static (double, double) fit(Size area) {
    final rowH = area.height / 15;
    return (40.0 * math.min(area.width / _w40, rowH * 1.02 / _h40), rowH);
  }

  // ---------- page fonts ----------

  static final ready = <int>{};
  static final changed = ValueNotifier(0);
  static final _busy = <int, Future<bool>>{};
  /// Fetches the QCF V2 page font from Quran Foundation.
  static Future<List<int>?> _fetch(int p, Duration wait) async {
    try {
      final uri = Uri.https('verses.quran.foundation', '/fonts/quran/hafs/v2/ttf/p$p.ttf');
      final response = await http.get(uri).timeout(wait);
      if (response.statusCode == 200 && response.bodyBytes.length >= 10000) {
        return response.bodyBytes;
      }
    } catch (_) {}
    return null;
  }

  static Directory? _dir;

  static String family(int p) => 'QCF$p';

  static Future<Directory> _folder() async {
    if (_dir != null) return _dir!;
    final d = Directory('${(await getApplicationSupportDirectory()).path}/mushaf');
    if (!d.existsSync()) d.createSync(recursive: true);
    return _dir = d;
  }

  /// At start: the page fonts already on the phone are loaded lazily by [ensure]; nothing to do here
  /// but build the index once.
  static Future<void> warm() async {
    await index();
    // page 1 (al-Fatiha) ships with the app: it also gives every surah its basmala in the printed hand
    if (!ready.contains(1)) {
      try {
        await (FontLoader(family(1))..addFont(rootBundle.load('assets/quran/qcf_p1.ttf'))).load();
        ready.add(1);
        changed.value++;
      } catch (_) {}
    }
  }

  /// The basmala's glyphs (al-Fatiha 1:1 without its number), in the page-1 font.
  static String get basmala => pages.isEmpty ? '' : pages[0].expand((l) => l.groups).firstWhere((g) => g.s == 1 && g.a == 1).words;

  /// Whether this group holds the first word of its ayah (memorisation mode keeps that word clear).
  static bool startsAyah(int page, MushafGroup g) {
    final parts = ayah(g.s, g.a);
    return parts.isNotEmpty && parts.first.$1 == page && parts.first.$2 == g.words;
  }

  /// How many page fonts are on the phone.
  static Future<int> saved() async => (await _folder()).listSync().where((f) => f.path.endsWith('.ttf')).length;

  /// Makes page [p]'s font usable: from the phone, or downloaded (false when offline).
  static Future<bool> ensure(int p) {
    if (ready.contains(p)) return Future.value(true);
    return _busy[p] ??= () async {
      try {
        final f = File('${(await _folder()).path}/p$p.ttf');
        if (!f.existsSync() || f.lengthSync() < 10000) {
          final b = await _fetch(p, const Duration(seconds: 30));
          if (b == null) return false;
          await f.writeAsBytes(b, flush: true);
        }
        final bytes = await f.readAsBytes();
        await (FontLoader(family(p))..addFont(Future.value(ByteData.sublistView(bytes)))).load();
        ready.add(p);
        changed.value++;
        return true;
      } catch (_) {
        return false;
      } finally {
        _busy.remove(p);
      }
    }();
  }

  /// The whole-mushaf download, shared by the Qur'an tab's offer and «التخصيص»: null when idle,
  /// otherwise pages done of 604. It goes on while you move around the app.
  static final progress = ValueNotifier<int?>(null);
  static bool _stop = false;
  static bool allSaved = false;

  static Future<bool> startAll() async {
    if (progress.value != null) return false;
    _stop = false;
    progress.value = 0;
    final ok = await downloadAll((d) => progress.value = d, () => _stop);
    if (ok) allSaved = true;
    progress.value = null;
    changed.value++;
    return ok;
  }

  static void stopAll() => _stop = true;

  /// «نزّل المصحف كله»: every page font, four at a time; [progress] gets (done, 604).
  static Future<bool> downloadAll(void Function(int done) progress, bool Function() cancelled) async {
    var done = 0;
    var ok = true;
    final queue = [for (var p = 1; p <= 604; p++) p];
    Future<void> worker() async {
      while (queue.isNotEmpty && !cancelled()) {
        final p = queue.removeAt(0);
        final f = File('${(await _folder()).path}/p$p.ttf');
        if (!(f.existsSync() && f.lengthSync() >= 10000)) {
          try {
            final b = await _fetch(p, const Duration(seconds: 40));
            if (b != null) {
              await f.writeAsBytes(b, flush: true);
            } else {
              ok = false;
            }
          } catch (_) {
            ok = false;
          }
        }
        progress(++done);
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) worker()]);
    return ok && !cancelled();
  }
}
