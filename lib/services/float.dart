import 'dart:convert';

import 'package:flutter/services.dart';

import '../data/settings.dart';
import 'audio.dart';

/// «السبحة العائمة»: the moon of Sakina over any app (android FloatOrb.kt). Tap to count, long press
/// for the card, drag onto × to close. Counts made there join the tasbih total when the app opens.
class Float {
  static const _ch = MethodChannel('sakina/float');
  static const fixed = ['سُبْحَانَ اللهِ', 'الْحَمْدُ لِلَّهِ', 'اللهُ أَكْبَرُ', 'لَا إِلَهَ إِلَّا اللهُ', 'أَسْتَغْفِرُ اللهَ', 'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ'];
  static bool _listening = false;

  static Future<T?> _call<T>(String m, [Map<String, dynamic>? a]) async {
    try {
      return await _ch.invokeMethod<T>(m, a);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> canDraw() async => await _call<bool>('canDraw') ?? false;
  static Future<void> ask() => _call('ask');

  /// The six phrases, then the owner's own («ذكر من عندك») with their rounds.
  static Future<void> configure() => _call('configure', {
        'json': jsonEncode({
          'presets': [
            for (final t in fixed) {'t': t, 'n': 33},
            for (final m in Settings.I.tasbihMine) {'t': m['t'], 'n': m['n'] ?? 33},
          ],
        }),
      });

  /// Turn it on (asks for «الظهور فوق التطبيقات» the first time) or off. Returns whether it's showing.
  static Future<bool> set(bool on) async {
    final s = Settings.I;
    if (!on) {
      await _call('hide');
      s.floatOn = false;
      await s.save();
      return false;
    }
    if (!await canDraw()) {
      await ask();
      return false; // the owner comes back from settings and taps again
    }
    await configure();
    final shown = await _call<bool>('show') ?? false;
    s.floatOn = shown;
    await s.save();
    return shown;
  }

  static Future<bool> setPrayerTimer(bool on) async {
    if (on && !await canDraw()) {
      await ask();
      return false;
    }
    await _call('prayerTimer', {'enabled': on});
    Settings.I.prayerFloatOn = on;
    await Settings.I.save();
    return on;
  }

  /// On start and on every return to the app: take the moon's counts, follow a close from its ×,
  /// bring it back if it's on (after a restart), and keep it told whether a recitation plays.
  static Future<void> sync() async {
    final s = Settings.I;
    await _call('prayerTimer', {'enabled': s.prayerFloatOn});
    final added = await _call<int>('drain') ?? 0;
    var dirty = added > 0;
    if (added > 0) s.tasbihTotal += added;
    if (await _call<bool>('closedByHand') ?? false) {
      s.floatOn = false;
      dirty = true;
    }
    if (s.floatOn && !(await _call<bool>('shown') ?? false)) {
      if (await canDraw()) {
        await configure();
        await _call('show');
      }
    }
    if (dirty) await s.save();
    if (!_listening) {
      _listening = true;
      _ch.setMethodCallHandler((c) async {
        if (c.method == 'stopRecitation') await Recitation.I.stop();
        return null;
      });
      var was = false;
      Recitation.I.addListener(() {
        final now = Recitation.I.playing;
        if (now != was) _call('reciting', {'on': was = now});
      });
    }
  }
}
