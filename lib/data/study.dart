import 'dart:convert';
import 'dart:io' show gzip;

import 'package:flutter/services.dart';

/// Offline study notes for every ayah, from Quranpedia's open data (quranpedia.net, free inside apps):
/// التفسير الميسّر (مجمع الملك فهد), معاني الكلمات من «السراج في بيان غريب القرآن», and
/// «أسباب نزول القرآن» للواحدي (only the ayat that have a reported cause of revelation).
class Study {
  static Map<String, dynamic>? _d;

  static Future<void> load() async {
    if (_d != null) return;
    final bytes = await rootBundle.load('assets/quran/study.json.gz');
    _d = jsonDecode(utf8.decode(gzip.decode(bytes.buffer.asUint8List()))) as Map<String, dynamic>;
  }

  static String? _get(String book, int s, int a) {
    final b = _d?[book] as Map<String, dynamic>?;
    final i = (b?['k'] as Map<String, dynamic>?)?['$s:$a'] as int?;
    return i == null ? null : (b!['t'] as List)[i] as String;
  }

  static String? tafsir(int s, int a) => _get('m', s, a);
  static String? meanings(int s, int a) => _get('w', s, a);
  static String? asbab(int s, int a) => _get('n', s, a);
}
