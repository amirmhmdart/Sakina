import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/adhkar.dart';
import '../data/prayer.dart';
import '../data/prayer_reflections.dart';
import '../data/settings.dart';
import '../services/notify.dart';
import '../theme.dart';
import '../widgets/living_bg.dart';
import 'hisn.dart';

/// Full-screen adhan, shown over the lock screen when the alarm fires (or from "test adhan").
class AdhanScreen extends StatefulWidget {
  const AdhanScreen({super.key, required this.prayer, this.scheduledAt, this.wake = false});
  final bool wake;
  final DateTime? scheduledAt;
  final String prayer;
  @override
  State<AdhanScreen> createState() => _AdhanScreenState();
}

class _AdhanScreenState extends State<AdhanScreen> {
  // the adhan itself plays from the alarm notification (works with the app closed); this screen controls it
  bool playing = true;

  Prayer get p => Prayer.values.firstWhere((e) => e.name == widget.prayer, orElse: () => Prayer.maghrib);

  // Nobody has to be there: once the adhan ends, the screen waits a little and hands the phone back
  // to its lock screen and sleep timer; the adhan notification stays to be seen later. A hard cap
  // covers the looping Fajr challenge too.
  Timer? _watch;
  int _quietFor = 0, _ticks = 0;
  static const _tick = Duration(seconds: 3);

  @override
  void initState() {
    super.initState();
    _watch = Timer.periodic(_tick, (_) async {
      _ticks++;
      final on = await AdhanNative.playing();
      if (!mounted) return;
      if (on != playing) setState(() => playing = on);
      _quietFor = on ? 0 : _quietFor + 1;
      // 15 s after it shows, the screen goes dark (the adhan keeps calling, the notification stays);
      // if the phone was in use (unlocked) it stays until the adhan ends, then ~20 s
      if (_ticks == 5) AdhanNative.release(away: true, ifLocked: true);
      if (_quietFor >= 7 || _ticks >= 200) _leave();
    });
  }

  Future<void> _leave() async {
    _watch?.cancel();
    if (_ticks >= 200) await AdhanNative.stop();
    await AdhanNative.release(away: true);
    if (mounted) Navigator.maybePop(context);
  }

  @override
  void dispose() {
    _watch?.cancel();
    AdhanNative.release();
    super.dispose();
  }

  Future<void> _silence() async {
    await AdhanNative.stop();
    try {
      final active = await Notify.plugin.getActiveNotifications();
      for (final n in active) {
        if (n.id != null) await Notify.plugin.cancel(id: n.id!);
      }
    } catch (_) {}
    if (mounted) setState(() => playing = false);
  }

  Future<void> _stop() async {
    if (!await _solved()) return;
    await _silence();
    if (mounted) Navigator.pop(context);
  }

  /// «تحدّي الفجر»: while the Fajr adhan calls, stopping it takes a small sum (to be really awake).
  Future<bool> _solved() async {
    if (!(playing && p == Prayer.fajr && Settings.I.fajrChallenge)) return true;
    final r = DateTime.now().microsecond;
    final x = 12 + r % 37, y = 7 + (r ~/ 37) % 29;
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: SK.plum,
        title: Text('اصحى الأول', style: SK.t(18)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('$x + $y = ؟', textDirection: TextDirection.ltr, style: SK.t(34, w: FontWeight.w300)),
          TextField(controller: ctl, autofocus: true, keyboardType: TextInputType.number, textAlign: TextAlign.center, style: SK.t(22)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('لسه', style: SK.t(14, c: SK.text3))),
          TextButton(onPressed: () => Navigator.pop(ctx, int.tryParse(ctl.text.trim()) == x + y), child: Text('تمام', style: SK.t(15, c: SK.candle))),
        ],
      ),
    );
    if (ok != true && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('مش مظبوطة، جرّب تاني', style: SK.t(13))));
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final t = widget.scheduledAt ?? PrayerEngine.today().times[p]!;
    final name = prayerLabel(p, widget.scheduledAt ?? now);
    final reflection = widget.wake ? null : prayerReflectionFor(p, widget.scheduledAt ?? now);
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: LivingBackground(image: 'assets/bg/${p.name}.jpg', nearness: 1, orbAt: top + 200)),
        Align(
          alignment: Alignment.bottomCenter,
          child: Sheet(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: (MediaQuery.sizeOf(context).height - top - MediaQuery.paddingOf(context).bottom - 70).clamp(0.0, double.infinity)),
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.wake ? 'تذكير شخصي' : 'حان الآن موعد', style: SK.t(13, c: SK.candle)),
                  Text(widget.wake ? 'منبّه الفجر' : 'أذان $name', style: SK.t(36, w: FontWeight.w200, h: 1.25)),
                ])),
                Text(fmtTime(widget.wake ? widget.scheduledAt ?? now : t), style: SK.t(20, w: FontWeight.w300, c: SK.text2)),
              ]),
              if (reflection != null) ...[
                const SizedBox(height: 8),
                Text(reflection.text, style: SK.t(13, c: SK.text2, h: 1.6)),
                if (reflection.source case final source?) Text(source, style: SK.t(11, c: SK.text3)),
              ],
              const SizedBox(height: 12),
              if (!widget.wake && Settings.I.postAdhanDuaMode != 2) Glass(
                radius: 24,
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('دعاء بعد الأذان', style: SK.t(12, c: SK.lilac)),
                  const SizedBox(height: 6),
                  Text(chapters.firstWhere((c) => c.title == 'الأذكار بعد الأذان').items.first.text, style: const TextStyle(fontFamily: SK.dhikr, fontFamilyFallback: [SK.naskh], fontSize: 19, height: 2.0, color: SK.pearl)),
                  Text('رواه البخاري', style: SK.t(12, c: SK.text3)),
                ]),
              ),
              const SizedBox(height: 14),
              // no «صلّيت» while it's still calling: Sakina asks after the iqama instead
              PearlButton(playing ? 'إيقاف' : 'تمام', onTap: _stop),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () async {
                  if (!await _solved()) return;
                  await _silence();
                  if (!context.mounted) return;
                  Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => AdhkarReader(chapter: chapters.firstWhere((c) => c.title == 'الأذكار بعد السلام'))));
                },
                child: Text('الأذكار بعد الصلاة', style: SK.t(14, c: SK.lilac)),
              ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
