// Writes the adhkar the watch shows (with their sources) to the wear module, from lib/data/adhkar.dart,
// so both apps always carry the same, sourced text. Run: dart run tool/export_wear_adhkar.dart
import 'dart:convert';
import 'dart:io';

import 'package:sakina/data/adhkar.dart';

void main() {
  // Keep existing indexes stable for saved progress and notification routes.
  final existing = ['أذكار الصباح', 'أذكار المساء', 'أذكار النوم', 'الأذكار بعد السلام', 'دعاء الكرب', 'الهم والحزن', ruqyahChapter.title];
  final target = File('android/wear/src/main/assets/adhkar.json');
  final previous = target.existsSync() ? (jsonDecode(target.readAsStringSync()) as List) : const [];
  final order = previous.isEmpty ? existing : previous.map((c) => c['title'] as String).toList();
  final sorted = [
    for (final title in order) ...chapters.where((c) => c.title == title),
    ...chapters.where((c) => !order.contains(c.title)),
  ];
  final out = [
    for (final c in sorted)
      {
        'title': c.title,
        'items': [for (final d in c.items) {'text': d.text, 'count': d.count, 'source': d.source}],
      }
  ];
  target.writeAsStringSync(jsonEncode(out));
  stdout.writeln('wrote ${out.length} chapters');
}
