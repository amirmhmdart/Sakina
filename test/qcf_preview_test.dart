// Preview only: the printed Madinah page (KFGQPC QCF v2, one font per page, 15 lines) in Sakina's reader.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/screens/quran_reader.dart';
import 'package:sakina/theme.dart';

Future<void> _font(String fam, Future<ByteData> b) async => (FontLoader(fam)..addFont(b)).load();

Widget page(bool light) {
  final d = jsonDecode(File('test/qcf/p458.json').readAsStringSync());
  final lines = <int, List<String>>{};
  for (final v in d['verses']) {
    for (final w in v['words']) {
      lines.putIfAbsent(w['line_number'] as int, () => []).add(w['code_v2'] as String);
    }
  }
  final ink = light ? const Color(0xFF231629) : const Color(0xFFF2EDE4);
  final bg = light ? const Color(0xFFF7F0E1) : const Color(0xFF120A1C);
  final accent = mushafAccent(light: light);
  return Container(
    color: bg,
    child: Column(children: [
      ReaderTopBar(title: 'سورة الزُّمَر', subtitle: 'الجزء ٢٣ · الحزب ٤٦ · صفحة ٤٥٨', actions: [BarIcon(light ? 'moon' : 'sun', tip: '', onTap: () {})]),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 40),
          child: LayoutBuilder(builder: (_, c) {
            final h = c.maxHeight / 15;
            return Column(children: [
              for (var l = 1; l <= 15; l++)
                SizedBox(
                  height: h,
                  child: lines[l] != null
                      ? FittedBox(
                          fit: BoxFit.contain,
                          child: Text(lines[l]!.join(' '), textDirection: TextDirection.rtl, style: TextStyle(fontFamily: 'QCF458', fontSize: 40, color: ink, height: 1.6)),
                        )
                      : l == 4
                          ? SurahFrame('الزُّمَر', ink: ink, accent: accent)
                          : Center(child: Text(bismillah, style: SK.q(h * 0.5, c: ink))),
                ),
            ]);
          }),
        ),
      ),
      Text('٤٥٨', style: SK.t(13, c: accent)),
      const SizedBox(height: 24),
    ]),
  );
}

void main() {
  testWidgets('qcf preview', (t) async {
    await t.runAsync(() async {
      await _font('QCF458', Future.value(ByteData.sublistView(File('test/qcf/p458.ttf').readAsBytesSync())));
      await _font('Plex', rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'));
    });
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.625;
    for (final light in [false, true]) {
      await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: SK.theme(), home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: page(light)))));
      await t.pump();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/qcf_458_${light ? 'day' : 'night'}.png'));
    }
  });
}
