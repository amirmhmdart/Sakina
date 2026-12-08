import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../data/prayer.dart';
import '../data/quran.dart';
import '../data/settings.dart';
import '../widgets/sky_scenes.dart';
import 'notify.dart';

/// The bridge to Sakina on the watch (Wearable Data Layer, in MainActivity / WearSync.kt).
/// The phone sends everything the watch needs to compute the same times on its own, plus the
/// next prayers as the phone computed them and today's «صلّيت» marks. The watch sends «صلّيت»
/// back; it lands in [Inbox] and is applied here.
class Wear {
  static const _ch = MethodChannel('sakina/wear');
  static bool _wired = false;
  static Timer? _readingSync;

  static void readingChanged() {
    _readingSync?.cancel();
    _readingSync = Timer(const Duration(seconds: 1), sync);
  }

  /// Lets the native side tell us the watch sent something while the app is open.
  static void listen(void Function() changed) {
    if (_wired) return;
    _wired = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'inbox' && await Inbox.drain()) {
        changed();
        await sync();
      }
      return null;
    });
  }

  static Map<String, dynamic> state() {
    final s = Settings.I;
    final bookmark = ReadMark.notifier.value;
    return {
      'v': 1,
      'city': s.city,
      'lat': s.lat,
      'lng': s.lng,
      'method': s.method,
      'hanafi': s.hanafiAsr,
      'fajrAngle': s.fajrAngle,
      'ishaAngle': s.ishaAngle,
      'ishaInterval': s.ishaInterval,
      'highLat': s.highLat,
      'dst': s.dstShift,
      'offsets': s.offsets,
      'alerts': {for (final e in s.alerts.entries) e.key: e.value.mode},
      // the adhan is silent until then (the phone shows a tone instead); the watch follows
      'muteUntil': s.muteUntilTime?.millisecondsSinceEpoch ?? 0,
      // pre-adhan, iqama and the day's reminders: the watch shows them itself, on time, even away from the phone
      if (Notify.watchPlanned) 'items': Notify.watchItems,
      'vibrate': s.vibrate,
      // the latest phone features on the wrist: the «وقت نهي» chip, the sunrise bell, and «ذكر من عندك» in the tasbih
      'nahy': s.nahyChip,
      'sunriseAlert': s.watchSunriseAlert,
      'endReminder': s.endReminder,
      'sunriseManagedByPhone': true,
      'tasbihMine': s.tasbihMine,
      if (s.vibeAt > 0) 'pulse': s.vibePattern,
      if (s.vibeAt > 0) 'pulseAt': s.vibeAt,
      'day': Settings.dayKey(),
      'prayed': s.prayedToday,
      'progressProtocol': 1,
      'adhkarRead': {for (final kind in ['morning', 'evening']) kind: s.adhkarRead(kind)},
      'kahfReminder': s.kahfReminder,
      'fridayHour': s.fridayHour,
      if (bookmark != null) 'quranPosition': '${bookmark.s}:${bookmark.a}:${bookmark.at.millisecondsSinceEpoch}',
      'upcoming': [for (final e in Notify.upcoming(30)) {'p': e.$1.name, 'n': prayerLabel(e.$1, e.$2), 't': e.$2.millisecondsSinceEpoch}],
      'qibla': PrayerEngine.qibla(),
      // the same sky on the wrist: the family fixed on the phone (-1 follows the time; «سمايا» → its Today painting's family)
      'family': s.skyScene >= 1 && s.skyScene <= 4 ? s.skyScene - 1 : (s.skyScene == 5 ? SkyScene.families.indexWhere((f) => f.$2.contains(s.myPaintings[0])) : -1),
    };
  }

  /// «جرّب تنبيهات الساعة»: the watch shows its own alert of [kind] now (adhan, pre, iqama, morning).
  /// Returns whether Sakina's watch app was seen last time we looked.
  static Future<bool> test(String kind) async {
    try {
      return await _ch.invokeMethod<bool>('test', {'kind': kind}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> sync() async {
    try {
      await _ch.invokeMethod('sync', {'json': jsonEncode(state())});
    } catch (_) {}
  }
}
