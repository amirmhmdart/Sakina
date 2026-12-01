import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'settings.dart';

/// One place in the Arab world: an area, a town or a city, with where it sits and how its
/// prayer times are worked out. From GeoNames (CC BY 4.0), names reviewed in Arabic.
class Place {
  Place(this.name, this.gov, this.country, this.method, this.lat, this.lng, this.pop, this.latin)
      : key = Places.norm(name),
        all = '${Places.norm('$name $gov $country')} $latin';
  final String name, gov, country, method, latin;
  final double lat, lng;
  final int pop;
  final String key, all; // normalised, for search

  /// «القاهرة · مصر»: where it is, under its name.
  String get where => gov == 'أماكن تانية' || gov == name ? country : '$gov · $country';
  City get city => City(name, lat, lng, method);
}

class Gov {
  Gov(this.name, this.places);
  final String name;
  final List<Place> places; // biggest first
}

class Country {
  Country(this.cc, this.name, this.method, this.govs);
  final String cc, name, method;
  final List<Gov> govs; // biggest first
}

/// The places database, read once (off the main thread) when it's first needed.
class Places {
  static List<Country>? all;
  static Future<List<Country>>? _loading;

  static Future<List<Country>> load() => _loading ??= () async {
        final s = await rootBundle.loadString('assets/places/places.json');
        final list = await compute(_parse, s);
        all = list;
        return list;
      }();

  static List<Country> _parse(String s) {
    final j = jsonDecode(s) as Map<String, dynamic>;
    return [
      for (final c in j['c'] as List)
        Country(c['cc'] as String, c['n'] as String, c['m'] as String, [
          for (final g in c['g'] as List)
            Gov(g[0] as String, [
              for (final p in g[1] as List)
                Place(p[0] as String, g[0] as String, c['n'] as String, c['m'] as String, (p[1] as num) / 1e4, (p[2] as num) / 1e4, p[3] as int, p[4] as String),
            ]),
        ]),
    ];
  }

  /// Arabic folded for matching: no harakat, one alef, ة as ه, ى as ي, hamza seats dropped.
  static String norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[ً-ٰٟـ]'), '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll(RegExp(r'[-،,.·]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Places matching what was typed, best first: the name starting with it, then a word of the
  /// name, then anywhere (name, governorate, country or the Latin spelling); bigger places first.
  static List<Place> search(String q, {int limit = 40}) {
    final list = all;
    if (list == null) return const [];
    final n = norm(q);
    if (n.isEmpty) return const [];
    final words = n.split(' ');
    final hits = <(int, Place)>[];
    for (final c in list) {
      for (final g in c.govs) {
        for (final p in g.places) {
          int rank;
          if (p.key.startsWith(n)) {
            rank = 0;
          } else if (p.key.contains(' $n')) {
            rank = 1;
          } else if (words.every((w) => p.all.startsWith(w) || p.all.contains(' $w'))) {
            rank = p.latin.startsWith(n) ? 1 : 2;
          } else {
            continue;
          }
          hits.add((rank, p));
        }
      }
    }
    final home = countryAt(Settings.I.lat, Settings.I.lng)?.name;
    // a big city still beats a hamlet at home: size counts in orders of magnitude, home adds a step
    double weight(Place p) => math.log(p.pop + 10) / math.ln10 + (p.country == home ? 1.5 : 0);
    hits.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : weight(b.$2).compareTo(weight(a.$2)));
    return [for (final h in hits.take(limit)) h.$2];
  }

  /// The nearest known place, if one is within [km].
  static Place? nearest(double lat, double lng, {double km = 20}) {
    final list = all;
    if (list == null) return null;
    Place? best;
    var bd = double.infinity;
    final k = math.cos(lat * math.pi / 180);
    for (final c in list) {
      for (final g in c.govs) {
        for (final p in g.places) {
          final dy = p.lat - lat, dx = (p.lng - lng) * k;
          final d = dy * dy + dx * dx;
          if (d < bd) {
            bd = d;
            best = p;
          }
        }
      }
    }
    return best != null && math.sqrt(bd) * 111 <= km ? best : null;
  }

  /// The country you're in (from the nearest place within ~300 km), for its calculation method.
  static Country? countryAt(double lat, double lng) {
    final p = nearest(lat, lng, km: 300);
    if (p == null) return null;
    return all!.firstWhere((c) => c.name == p.country);
  }
}
