import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/adhkar.dart';
import '../data/prayer.dart';
import '../data/settings.dart';
import '../services/notify.dart';
import '../theme.dart';
import '../widgets/living_bg.dart';
import 'hisn.dart';

/// Full-screen adhan, shown over the lock screen when the alarm fires (or from "test adhan").
class AdhanScreen extends StatefulWidget {
  const AdhanScreen({super.key, required this.prayer});
  final String prayer;
  @override
  State<AdhanScreen> createState() => _AdhanScreenState();
}

class _AdhanScreenState extends State<AdhanScreen> {
  // the adhan itself plays from the alarm notification (works with the app closed); this screen controls it
  bool playing = true;

  Prayer get p => Prayer.values.firstWhere((e) => e.name == widget.prayer, orElse: () => Prayer.maghrib);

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
    await _silence();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final t = PrayerEngine.today().times[p]!;
    final name = prayerLabel(p, now);
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: LivingBackground(image: 'assets/bg/${p.name}.jpg', nearness: 1, orbAt: top + 200)),
        Align(
          alignment: Alignment.bottomCenter,
          child: Sheet(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('حان الآن موعد', style: SK.t(13, c: SK.candle)),
                  Text('أذان $name', style: SK.t(36, w: FontWeight.w200, h: 1.25)),
                ])),
                Text(fmtTime(t), style: SK.t(20, w: FontWeight.w300, c: SK.text2)),
              ]),
              const SizedBox(height: 12),
              Glass(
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
              Row(children: [
                Expanded(child: PearlButton(playing ? 'إيقاف' : 'تمام', onTap: _stop)),
                const SizedBox(width: 10),
                Expanded(
                  child: GlassButton('صلّيت', onTap: () {
                    HapticFeedback.mediumImpact();
                    Settings.I.markPrayed(p.name, true);
                    _stop();
                  }),
                ),
              ]),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () async {
                  await _silence();
                  if (!context.mounted) return;
                  Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => AdhkarReader(chapter: chapters.firstWhere((c) => c.title == 'الأذكار بعد السلام'))));
                },
                child: Text('الأذكار بعد الصلاة', style: SK.t(14, c: SK.lilac)),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
