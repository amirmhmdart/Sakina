import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../data/quran.dart';
import '../theme.dart';

// HTTPS endpoint operated by Sakina that authenticates to Quran Foundation server-side.
// It accepts page_number and returns the Quran Foundation verse-level response unchanged.
const _endpoint = String.fromEnvironment('SAKINA_TAJWEED_ENDPOINT');

const tajweedColors = <String, (String, Color, Color)>{
  'madda_normal': ('مد طبيعي', Color(0xFFBA2442), Color(0xFFFF91A5)),
  'madda_permissible': ('مد جائز', Color(0xFF934A00), Color(0xFFFFBB79)),
  'madda_obligatory': ('مد واجب', Color(0xFF513DA5), Color(0xFFCBB8FF)),
  'madda_necessary': ('مد لازم', Color(0xFF8B275F), Color(0xFFFF9DDF)),
  'qalaqah': ('قلقلة', Color(0xFF006290), Color(0xFF90D7FF)),
  'ikhafa': ('إخفاء', Color(0xFF835100), Color(0xFFFFCE77)),
  'ikhafa_shafawi': ('إخفاء شفوي', Color(0xFF805100), Color(0xFFFFD58F)),
  'iqlab': ('إقلاب', Color(0xFF006B69), Color(0xFF8DE8E1)),
  'idgham_shafawi': ('إدغام شفوي', Color(0xFF176936), Color(0xFF95E9A6)),
  'idgham_ghunnah': ('إدغام بغنّة', Color(0xFF10693D), Color(0xFF83E8B0)),
  'idgham_wo_ghunnah': (
    'إدغام بغير غنّة',
    Color(0xFF435F20),
    Color(0xFFD0ECA1),
  ),
  'idgham_mutajanisayn': (
    'إدغام متجانسين',
    Color(0xFF526723),
    Color(0xFFD7E894),
  ),
  'idgham_mutaqaribayn': (
    'إدغام متقاربين',
    Color(0xFF3C682C),
    Color(0xFFB0E99B),
  ),
  'ghunnah': ('غنّة', Color(0xFF9C4300), Color(0xFFFFB487)),
};

List<(String, String?)> tajweedRuns(String markup) {
  final runs = <(String, String?)>[];
  void walk(dom.Node node, String? rule) {
    if (node is dom.Text) {
      if (node.data.isNotEmpty) runs.add((node.data, rule));
      return;
    }
    if (node is! dom.Element) return;
    if (node.localName == 'span' && node.classes.contains('end')) return;
    if (node.localName != 'tajweed' && node.localName != 'rule') {
      throw const FormatException('Unexpected verse markup');
    }
    for (final candidate in node.classes) {
      if (tajweedColors.containsKey(candidate)) {
        rule = candidate;
        break;
      }
    }
    for (final child in node.nodes) {
      walk(child, rule);
    }
  }

  for (final node in html.parseFragment(markup).nodes) {
    walk(node, null);
  }
  return runs;
}

// The API and the local Madani edition encode dagger alif and undotted ya
// differently. Normalize only for verification. The rendered text is untouched.
String _baseLetters(String text) => text
    .replaceAll('ـ', '')
    .replaceAll('ٰ', 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ٱ', 'ا')
    .replaceAll(RegExp('[ٲٳ]'), 'ا')
    .replaceAll(RegExp('[^ء-غف-ي]'), '');


class TajweedReader extends StatefulWidget {
  const TajweedReader({super.key, this.initialPage = 1, this.light = true});
  final int initialPage;
  final bool light;

  static bool get available {
    final uri = Uri.tryParse(_endpoint);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  @override
  State<TajweedReader> createState() => _TajweedReaderState();
}

class _TajweedReaderState extends State<TajweedReader> {
  final _client = http.Client();
  late int _page = widget.initialPage;
  late bool _light = widget.light;
  late Future<List<((int, int), List<(String, String?)>)>> _verses = _fetch(
    _page,
  );

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  void _go(int page) {
    if (page < 1 || page > 604) return;
    setState(() {
      _page = page;
      _verses = _fetch(page);
    });
  }

  Future<List<((int, int), List<(String, String?)>)>> _fetch(int page) async {
    final uri = Uri.parse(_endpoint);
    final response = await _client
        .get(
          uri.replace(
            queryParameters: {...uri.queryParameters, 'page_number': '$page'},
          ),
        )
        .timeout(const Duration(seconds: 14));
    if (response.statusCode != 200)
      throw const FormatException('Page unavailable');
    final body =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final rows = body['verses'] as List;
    final surahs = await Quran.load();
    await QuranMeta.load();
    final expected = QuranMeta.ayatOn(page, surahs);
    if (rows.length != expected.length)
      throw const FormatException('Page verse count mismatch');
    return [
      for (var i = 0; i < rows.length; i++)
        _validated(rows[i] as Map<String, dynamic>, expected[i], surahs),
    ];
  }

  ((int, int), List<(String, String?)>) _validated(
    Map<String, dynamic> row,
    (int, int) ref,
    List<Surah> surahs,
  ) {
    if (row['verse_key'] != '${ref.$1}:${ref.$2}')
      throw const FormatException('Verse reference mismatch');
    final runs = tajweedRuns(row['text_uthmani_tajweed'] as String);
    final verse = surahs[ref.$1 - 1].ayat[ref.$2 - 1];
    if (_baseLetters(runs.map((run) => run.$1).join()) != _baseLetters(verse)) {
      throw const FormatException('Verse text mismatch');
    }
    return (ref, runs);
  }

  Color _ruleColor((String, Color, Color) rule) => _light ? rule.$2 : rule.$3;

  @override
  Widget build(BuildContext context) {
    final ink = _light ? const Color(0xFF2B2220) : const Color(0xFFF1E9E1);
    return Scaffold(
      backgroundColor: _light
          ? const Color(0xFFFFF7EC)
          : const Color(0xFF1C1424),
      appBar: AppBar(
        title: Text('المصحف بالتجويد · ${arabicDigits(_page)}'),
        actions: [
          IconButton(
            tooltip: 'مفتاح الألوان',
            icon: const Icon(Icons.palette_outlined),
            onPressed: _showKey,
          ),
          IconButton(
            tooltip: _light ? 'الوضع الليلي' : 'الوضع النهاري',
            icon: Icon(
              _light ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            ),
            onPressed: () => setState(() => _light = !_light),
          ),
        ],
      ),
      body: FutureBuilder(
        key: ValueKey(_page),
        future: _verses,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData) {
            return Center(
              child: TextButton(
                onPressed: () => _go(_page),
                child: const Text('تعذّر تحميل صفحة التجويد · حاول تاني'),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(18),
            children: [
              for (final (ref, runs) in snapshot.data!)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        for (final (text, rule) in runs)
                          TextSpan(
                            text: text,
                            style: switch (tajweedColors[rule]) {
                              final color? => TextStyle(
                                color: _ruleColor(color),
                              ),
                              null => null,
                            },
                          ),
                        TextSpan(text: ' ﴿${arabicDigits(ref.$2)}﴾'),
                      ],
                    ),
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: SK.naskh,
                      fontSize: 27,
                      height: 1.95,
                      color: ink,
                    ),
                  ),
                ),
              Text(
                'بيانات التجويد مقدّمة من Quran Foundation',
                textAlign: TextAlign.center,
                style: TextStyle(color: ink),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            TextButton(
              onPressed: _page > 1 ? () => _go(_page - 1) : null,
              child: const Text('الصفحة السابقة'),
            ),
            TextButton(
              onPressed: _page < 604 ? () => _go(_page + 1) : null,
              child: const Text('الصفحة التالية'),
            ),
          ],
        ),
      ),
    );
  }

  void _showKey() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _light
          ? const Color(0xFFFFF7EC)
          : const Color(0xFF1C1424),
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .65,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'مفتاح ألوان التجويد',
                style: TextStyle(color: _light ? Colors.black : Colors.white),
              ),
              for (final rule in tajweedColors.values)
                ListTile(
                  leading: Icon(Icons.circle, color: _ruleColor(rule)),
                  title: Text(
                    rule.$1,
                    style: TextStyle(
                      color: _light ? Colors.black : Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
