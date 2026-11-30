// Writes the adhkar the watch shows (with their sources) to the wear module, from lib/data/adhkar.dart,
// so both apps always carry the same, sourced text. Run: dart run tool/export_wear_adhkar.dart
import 'dart:convert';
import 'dart:io';

import 'package:sakina/data/adhkar.dart';

void main() {
  const want = ['أذكار الصباح', 'أذكار المساء', 'أذكار النوم', 'الأذكار بعد السلام', 'دعاء الكرب', 'الهم والحزن'];
  final out = [
    for (final c in chapters.where((c) => want.contains(c.title)))
      {
        'title': c.title,
        'items': [for (final d in c.items) {'text': d.text, 'count': d.count, 'source': d.source}],
      }
  ];
  File('android/wear/src/main/assets/adhkar.json').writeAsStringSync(jsonEncode(out));
  stdout.writeln('wrote ${out.length} chapters');
}
