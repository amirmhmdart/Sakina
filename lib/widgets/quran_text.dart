import 'package:material_ui/material_ui.dart';

import '../data/mushaf.dart';
import '../theme.dart';

/// An ayah anywhere in the app (آية اليوم, التفسير, البحث, المحفوظات) in the printed Madinah hand,
/// like the mushaf; in the Hafs font until its page font is on the phone (it comes by itself).
class QuranAyah extends StatelessWidget {
  const QuranAyah(this.s, this.a, {super.key, required this.fallback, this.size = 21, this.color = SK.pearl, this.accent, this.align = TextAlign.start, this.maxLines, this.height = 1.9, this.end = true});
  final int s, a;
  final String fallback; // the ayah's plain text (kept for callers; shown only through the printed hand)
  final double size, height;
  final Color color;
  final Color? accent;
  final TextAlign align;
  final int? maxLines;
  final bool end; // show the ayah-end ornament

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Mushaf.changed,
        builder: (_, _, _) {
          final parts = Mushaf.indexed ? Mushaf.ayah(s, a) : const <(int, String, String)>[];
          if (parts.isEmpty) {
            Mushaf.index().then((_) => Mushaf.changed.value++);
          } else if (parts.every((p) => Mushaf.ready.contains(p.$1))) {
            return Text.rich(
              TextSpan(children: [
                for (final (p, w, e) in parts) ...[
                  if (w.isNotEmpty) TextSpan(text: '$w ', style: TextStyle(fontFamily: Mushaf.family(p))),
                  if (end && e.isNotEmpty) TextSpan(text: e, style: TextStyle(fontFamily: Mushaf.family(p), color: accent ?? SK.candle)),
                ],
              ]),
              textAlign: align,
              textDirection: TextDirection.rtl,
              maxLines: maxLines,
              overflow: maxLines == null ? null : TextOverflow.ellipsis,
              style: TextStyle(fontSize: size, height: height, color: color),
            );
          } else {
            for (final p in parts) {
              Mushaf.ensure(p.$1);
            }
          }
          // its page is on the way (a second or two): faint lines in its place, never another hand
          final n = (maxLines ?? 2).clamp(1, 2);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            for (var k = 0; k < n; k++)
              SizedBox(
                height: size * height,
                child: Align(
                  alignment: align == TextAlign.center ? Alignment.center : AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: k == n - 1 && n > 1 ? 0.6 : 1,
                    child: Container(height: size * 0.32, decoration: BoxDecoration(color: color.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(99))),
                  ),
                ),
              ),
          ]);
        },
      );
}
