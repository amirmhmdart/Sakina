import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/prayer.dart';
import '../data/settings.dart';
import 'live_sky.dart';

/// «السما»: ten looping skies, all in Sakina's palette (aubergine night, candle warmth, lilac light),
/// all with the orb or the moon always in view above the sheet. Scene 0 is «تلقائي»: it follows the
/// day (stars before Fajr, mist at Fajr, dunes by day, the great orb at Maghrib, the crescent at night).
///
/// Every scene is two layers: a still one (sky, haze, far land) painted once, and a light moving one
/// (the orb breathing, drifting dunes or water, twinkling stars) redrawn at most 30 times a second,
/// or 12 in «مخففة», or never in «ثابتة». No live blur anywhere; soft light comes from gradients.
class SkyScene {
  const SkyScene(this.name, {required this.top, required this.mid, required this.hor, required this.body, required this.kind, required this.ground, this.x = 0.5, this.y = 0.55, this.r = 0.11, this.glow = 0.8, this.stars = 0.0, this.life = const {}, this.ix, this.iy, this.ir, this.crest});
  final String name;
  final Color top, mid, hor, body;
  final Body kind;
  final Ground ground;
  final double x, y; // the orb, as shares of the sky band (y: 0 top of the band, 1 the horizon)
  final double r; // radius, share of the screen width
  final double glow; // how much it lights the sky
  final double stars; // 0..1
  final Set<Life> life;

  /// On a painted backdrop: the orb sits on the painting's own glow (shares of the picture), radius in screen widths.
  final double? ix, iy, ir;

  /// Where the land meets the sky in the portrait painting (share of its height).
  final double? crest;

  static const auto = 0;

  /// «الألوان الذكية»: the colour the whole app's glass picks up from this sky (its middle, warmed by
  /// the sun or the moon), and the deep colour of the sheets under it.
  Color get tint => Color.lerp(Color.lerp(mid, hor, 0.35)!, body, 0.18)!;
  Color get deep => Color.lerp(const Color(0xFF140B22), mid, 0.38)!;

  /// The interaction colour (Sakina's lilac in the night, the sky's own hue otherwise), light and calm
  /// so it reads on the glass: hue from the disc, lightness 0.80, saturation at most 0.6.
  Color get ui {
    final h = HSLColor.fromColor(Color.lerp(body, const Color(0xFFC9B6FF), 0.35)!);
    return h.withLightness(0.80).withSaturation(h.saturation.clamp(0.3, 0.6)).toColor();
  }

  /// The colour of action buttons under this sky: the light of its disc, met halfway with Sakina's
  /// candle, then lifted until it reads clearly on the dark glass (lightness ≥ 0.74).
  Color get accent {
    final h = HSLColor.fromColor(Color.lerp(body, const Color(0xFFFFC48A), 0.45)!);
    return h.withLightness(h.lightness.clamp(0.74, 0.86)).withSaturation(h.saturation.clamp(0.35, 0.85)).toColor();
  }

  /// The painted backdrop (sky and land, Codex, WebP) under the moving layer, or null for code only.
  static String? backdrop(int i) => i >= 1 && i <= 20 ? 'assets/sky/v2/p${i.toString().padLeft(2, '0')}.webp' : null;


  /// Where the land meets the sky in the painted backdrops, as a share of the picture's height.
  static const backdropHorizon = 0.68;



  /// The scenes, in the order the button cycles through them (0 = تلقائي).
  static const all = <SkyScene>[
    SkyScene('تلقائي', top: Color(0xFF170E36), mid: Color(0xFF2A1858), hor: Color(0xFF4A2C7E), body: Color(0xFFECE6FF), kind: Body.crescent, ground: Ground.dome),
    // 1 is the original «سما سكينة» (the layered day-and-night sky in live_sky.dart); its fields here are unused
    SkyScene('سما سكينة', top: Color(0xFF150C30), mid: Color(0xFF2A1755), hor: Color(0xFF4B2B7A), body: Color(0xFFF1ECFF), kind: Body.crescent, ground: Ground.dome, x: 0.7, y: 0.42, r: 0.065, glow: 0.35, stars: 1, life: {Life.twinkle, Life.shooting}, ix: 0.649, iy: 0.252, ir: 0.055, crest: 0.409),
    SkyScene('شمس الكثبان', top: Color(0xFF1C0F2E), mid: Color(0xFF5A1E3C), hor: Color(0xFFD9564F), body: Color(0xFFFF8A5B), kind: Body.sun, ground: Ground.dunes, x: 0.36, y: 0.86, r: 0.14, glow: 0.95, life: {Life.breathe, Life.drift}, ix: 0.313, iy: 0.37, ir: 0.13, crest: 0.408),
    SkyScene('البدر', top: Color(0xFF14102E), mid: Color(0xFF2B2152), hor: Color(0xFF6A5290), body: Color(0xFFFFF1DA), kind: Body.moon, ground: Ground.dunes, x: 0.3, y: 0.55, r: 0.075, glow: 0.45, stars: 0.6, life: {Life.twinkle, Life.drift, Life.haze}, ix: 0.312, iy: 0.242, ir: 0.065, crest: 0.408),
    SkyScene('سما النجوم', top: Color(0xFF0B0A26), mid: Color(0xFF16154A), hor: Color(0xFF2E2D78), body: Color(0xFFD6D2FF), kind: Body.star, ground: Ground.plain, x: 0.5, y: 0.82, r: 0.04, glow: 0.7, stars: 2.2, life: {Life.twinkle, Life.shooting, Life.breathe}, ix: 0.311, iy: 0.243, ir: 0.03, crest: 0.436),
    SkyScene('الكوكب الكبير', top: Color(0xFF1A0B24), mid: Color(0xFF52163A), hor: Color(0xFFB8384A), body: Color(0xFFFF7A4D), kind: Body.planet, ground: Ground.dome, x: 0.5, y: 1.08, r: 0.3, glow: 0.9, stars: 0.4, life: {Life.breathe, Life.twinkle}, ix: 0.496, iy: 0.47, ir: 0.3, crest: 0.408),
    SkyScene('ضباب الفجر', top: Color(0xFF150B28), mid: Color(0xFF221741), hor: Color(0xFF432E5F), body: Color(0xFFE8A0B0), kind: Body.mist, ground: Ground.mist, x: 0.5, y: 0.62, r: 0.14, glow: 1, life: {Life.rise, Life.haze}, ix: 0.82, iy: 0.12, ir: 0.02, crest: 0.406),
    SkyScene('البحيرة', top: Color(0xFF101433), mid: Color(0xFF1D2552), hor: Color(0xFF3B4C82), body: Color(0xFFF4F0FF), kind: Body.moon, ground: Ground.water, x: 0.3, y: 0.55, r: 0.06, glow: 0.4, stars: 0.9, life: {Life.ripple, Life.twinkle}, ix: 0.307, iy: 0.242, ir: 0.06, crest: 0.406),
    SkyScene('النهار الهادي', top: Color(0xFF1D2036), mid: Color(0xFF2B2F47), hor: Color(0xFF3F415C), body: Color(0xFFFFB878), kind: Body.sun, ground: Ground.peaks, x: 0.4, y: 0.52, r: 0.065, glow: 0.85, life: {Life.breathe, Life.haze}, ix: 0.165, iy: 0.153, ir: 0.03, crest: 0.406),
    SkyScene('الشفق', top: Color(0xFF0E0B24), mid: Color(0xFF1E1748), hor: Color(0xFF3E2C72), body: Color(0xFFE8E0FF), kind: Body.crescent, ground: Ground.dome, x: 0.3, y: 0.55, r: 0.055, glow: 0.35, stars: 0.8, life: {Life.aurora, Life.twinkle}, ix: 0.27, iy: 0.2, ir: 0.05, crest: 0.421),
    SkyScene('العصر', top: Color(0xFF12202A), mid: Color(0xFF1C2934), hor: Color(0xFF322D45), body: Color(0xFFF2CF8A), kind: Body.sun, ground: Ground.ridge, x: 0.34, y: 0.62, r: 0.045, glow: 0.55, stars: 0.2, life: {Life.drift, Life.breathe}, ix: 0.5, iy: 0.15, ir: 0.03, crest: 0.406),
    // 11–20: the second set, in Sakina 0.9's style (a clear disc behind one hill, no glare)
    SkyScene('وردة الفجر', top: Color(0xFF130530), mid: Color(0xFF1E0B31), hor: Color(0xFF1A092C), body: Color(0xFFFF9FB3), kind: Body.sun, ground: Ground.dome, glow: 0.6, crest: 0.309),
    SkyScene('الضحى', top: Color(0xFF081D2D), mid: Color(0xFF1A112C), hor: Color(0xFF180E29), body: Color(0xFFFFD9A0), kind: Body.sun, ground: Ground.dome, glow: 0.6, crest: 0.309),
    SkyScene('العصر الكهرماني', top: Color(0xFF1B0B23), mid: Color(0xFF200E26), hor: Color(0xFF1B0B24), body: Color(0xFFFFB066), kind: Body.sun, ground: Ground.dome, glow: 0.6, crest: 0.307),
    SkyScene('الشمس الحمراء', top: Color(0xFF230515), mid: Color(0xFF1C0A1F), hor: Color(0xFF18081F), body: Color(0xFFFF6A3A), kind: Body.sun, ground: Ground.dome, glow: 0.6, crest: 0.307),
    SkyScene('القمر الليلكي', top: Color(0xFF110724), mid: Color(0xFF170928), hor: Color(0xFF150825), body: Color(0xFFD9CCFF), kind: Body.sun, ground: Ground.dome, glow: 0.6, crest: 0.306),
    SkyScene('الغروب النحاسي', top: Color(0xFF250619), mid: Color(0xFF2F091E), hor: Color(0xFF431126), body: Color(0xFFFF8A5C), kind: Body.sun, ground: Ground.dome, glow: 0.6, ix: 0.62, iy: 0.405, ir: 0.04, crest: 0.405),
    SkyScene('ضباب الخوخ', top: Color(0xFF331635), mid: Color(0xFF24133A), hor: Color(0xFF1E0E31), body: Color(0xFFFFB08A), kind: Body.sun, ground: Ground.dome, glow: 0.6, crest: 0.265),
    SkyScene('الشمس الرملية', top: Color(0xFF29091F), mid: Color(0xFF3A1126), hor: Color(0xFF48182F), body: Color(0xFFFFC07A), kind: Body.sun, ground: Ground.dome, glow: 0.6, ix: 0.206, iy: 0.281, ir: 0.035, crest: 0.405),
    SkyScene('الكرة', top: Color(0xFF1D1548), mid: Color(0xFF1C0A2E), hor: Color(0xFF19082A), body: Color(0xFFFFB38A), kind: Body.sun, ground: Ground.dome, glow: 0.6, crest: 0.278),
    SkyScene('الوهج الفوشيا', top: Color(0xFF180723), mid: Color(0xFF1B0926), hor: Color(0xFF180723), body: Color(0xFFE7A6FF), kind: Body.sun, ground: Ground.dome, glow: 0.6, crest: 0.278),
  ];

  /// «السما» is a family of five paintings, one for each main page (Today, Qur'an, Adhkar, Qibla,
  /// More), so moving around the app never repeats the same picture, and the mood stays one.
  static const families = <(String, List<int>)>[
    ('الفجر', [11, 6, 1, 17, 20]),
    ('النهار', [12, 10, 13, 18, 8]),
    ('المغرب', [14, 2, 5, 16, 19]),
    ('الليل', [15, 3, 7, 4, 9]),
  ];

  /// The family for this hour: Fajr until the morning, the day until Asr, Maghrib's warmth until Isha,
  /// then the night.
  static int familyForNow(DateTime t) {
    final d = PrayerEngine.forDate(t).times;
    if (t.isBefore(d[Prayer.fajr]!)) return 3;
    if (t.isBefore(d[Prayer.sunrise]!.add(const Duration(minutes: 50)))) return 0;
    if (t.isBefore(d[Prayer.asr]!)) return 1;
    if (t.isBefore(d[Prayer.isha]!)) return 2;
    return 3;
  }

  /// The chosen family (Settings.skyScene 1–4), or the one for this hour (0).
  static int family([DateTime? t]) {
    final pick = Settings.I.skyScene;
    if (pick >= 1 && pick <= families.length) return pick - 1;
    return familyForNow(t ?? DateTime.now());
  }

  /// The painting on a main page ([page] 0–4); other screens use the page they were opened from.
  static int current([DateTime? t, int? page]) {
    final i = (page ?? Sky.page).clamp(0, 4);
    if (Settings.I.skyScene == 5) return Settings.I.myPaintings[i];
    return families[family(t)].$2[i];
  }

  /// The name of the owner's choice: «تلقائي», a family, or «سمايا».
  static String choiceName() => switch (Settings.I.skyScene) {
        0 => 'تلقائي (حسب الوقت)',
        5 => 'سمايا',
        final f => families[f - 1].$1,
      };

  /// Kept for older call sites: the Today painting for this hour.
  static int forNow(DateTime t) => families[familyForNow(t)].$2[0];
}

enum Body { sun, moon, crescent, star, planet, mist }

enum Ground { dome, dunes, plain, mist, water, peaks, ridge }

enum Life { twinkle, shooting, breathe, drift, haze, rise, ripple, aurora }

Color _a(Color c, double a) => c.withValues(alpha: a.clamp(0.0, 1.0));
const _night = Color(0xFF120A1C);

/// The sky band: from the top of the screen to the horizon, where every sheet starts.
class SceneGeo {
  const SceneGeo(this.w, this.h, this.top, this.horizonShare, {this.imgTop, this.imgH, this.imgLeft = 0, this.imgW});
  final double w, h, top, horizonShare;
  final double? imgTop, imgH; // the painted backdrop's rectangle, when there is one
  final double imgLeft;
  final double? imgW; // set for the full-screen portrait paintings (they may be wider than the screen)
  double get horizon => top + h * horizonShare;
  Offset orb(SkyScene s, [double lift = 0]) {
    if (imgTop != null && s.ix != null) return Offset(imgLeft + s.ix! * (imgW ?? w), imgTop! + (s.iy! - lift * 0.5) * imgH!);
    return Offset(s.x * w, top + (horizon - top) * (s.y - lift));
  }

  double radius(SkyScene s) => (imgW ?? w) * (imgTop != null && s.ir != null ? s.ir! : s.r);
  @override
  bool operator ==(Object o) => o is SceneGeo && o.w == w && o.h == h && o.top == top && o.horizonShare == horizonShare && o.imgTop == imgTop && o.imgH == imgH && o.imgW == imgW;
  @override
  int get hashCode => Object.hash(w, h, top, horizonShare, imgTop, imgH);
}

class _Star {
  const _Star(this.p, this.r, this.a, this.ph, this.sp, this.bright);
  final Offset p;
  final double r, a, ph, sp;
  final bool bright;
}

final _starCache = <String, List<_Star>>{};
List<_Star> _stars(SceneGeo g, double density) => _starCache.putIfAbsent('${g.w.round()}:${g.h.round()}:$density', () {
      if (_starCache.length > 8) _starCache.clear();
      final rnd = math.Random(29), out = <_Star>[];
      final n = (140 * density).round();
      for (var i = 0; i < n; i++) {
        final x = rnd.nextDouble() * g.w;
        final y = math.pow(rnd.nextDouble(), 1.4) * (g.horizon * 0.95);
        final z = rnd.nextDouble();
        out.add(_Star(Offset(x, y.toDouble()), (z > 0.95 ? 1.5 : (z > 0.8 ? 1.0 : 0.6)) * g.w / 400, 0.35 + rnd.nextDouble() * 0.6, rnd.nextDouble() * 6.28, 1 + rnd.nextDouble() * 2.5, z > 0.9));
      }
      return out;
    });

/// The still layer: sky gradient, still stars, the orb's light over the sky, haze at the horizon.
class SceneBackPainter extends CustomPainter {
  SceneBackPainter(this.s, this.g, {this.painted = false});
  final SkyScene s;
  final SceneGeo g;
  final bool painted; // a painted backdrop is underneath: only the still stars are added

  @override
  void paint(Canvas c, Size size) {
    final full = Offset.zero & size;
    if (painted) {
      if (s.stars > 0) {
        for (final st in _stars(g, s.stars)) {
          if (!st.bright) c.drawCircle(st.p, st.r, Paint()..color = Color.fromRGBO(244, 240, 255, st.a * 0.7));
        }
      }
      return;
    }
    c.drawRect(full, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, g.horizon * 1.05), [s.top, s.mid, s.hor], [0, 0.55, 1]));
    final o = g.orb(s);
    c.drawRect(full, Paint()..shader = ui.Gradient.radial(o, g.w * 0.9, [_a(s.body, 0.42 * s.glow), _a(s.body, 0.12 * s.glow), _a(s.body, 0)], [0, 0.35, 1]));
    if (s.stars > 0) {
      for (final st in _stars(g, s.stars)) {
        if (st.bright) continue;
        c.drawCircle(st.p, st.r, Paint()..color = Color.fromRGBO(244, 240, 255, st.a * 0.8));
      }
    }
    final hz = g.horizon;
    c.drawRect(Rect.fromLTRB(0, hz - g.h * 0.09, size.width, hz + 2), Paint()..shader = ui.Gradient.linear(Offset(0, hz - g.h * 0.09), Offset(0, hz), [_a(s.hor, 0), _a(Color.lerp(s.hor, s.body, 0.3)!, 0.35 * s.glow + 0.08)]));
  }

  @override
  bool shouldRepaint(SceneBackPainter o) => o.s != s || o.g != g || o.painted != painted;
}

/// The moving layer: the orb (breathing or rising), twinkles, a shooting star, aurora, the land
/// (drifting dunes, rippling water) and the fade into the night below the horizon.
class SceneLifePainter extends CustomPainter {
  SceneLifePainter(this.s, this.g, this.time, {this.painted = false, this.part = 0}) : super(repaint: time);
  /// 0 everything (code-only scenes); 1 the sky part (behind a painted land layer); 2 the front part (on top of it).
  final int part;

  /// The slow sway of the whole picture (a 24 s loop): the sky moves a little, the land a little more.
  static double sway(double t, double w, double depth) => math.sin(t * 2 * math.pi / 24) * w * depth;
  final SkyScene s;
  final SceneGeo g;
  final ValueNotifier<double> time;
  final bool painted; // the land is in the painted backdrop; only its living parts are drawn here

  @override
  void paint(Canvas c, Size size) {
    final t = time.value;
    final hz = g.horizon;
    // the loops are short (8–14 s) so the sky always feels alive, but slow enough to stay calm
    final breathe = s.life.contains(Life.breathe) ? math.sin(t * 2 * math.pi / 8) : 0.0;
    final lift = s.life.contains(Life.rise) ? 0.06 * (0.5 + 0.5 * math.sin(t * 2 * math.pi / 14)) : 0.0;
    final o = g.orb(s, lift) + Offset(painted ? sway(t, g.w, 0.006) : 0, 0);
    final r = g.radius(s) * (1 + 0.025 * breathe);
    if (part == 2) {
      _living(c, size, t, o, r);
      // the landscape paintings fade into the night here; the portrait ones are already dark below
      if (g.imgW == null) c.drawRect(Rect.fromLTRB(0, hz - 1, size.width, size.height), Paint()..shader = ui.Gradient.linear(Offset(0, hz), Offset(0, hz + g.h * 0.25), [_a(_night, 0), _night]));
      return;
    }

    if (s.life.contains(Life.aurora) && !painted) _aurora(c, t); // the painting has its own curtains
    if (s.stars > 0 && s.life.contains(Life.twinkle)) {
      for (final st in _stars(g, s.stars)) {
        if (!st.bright) continue;
        final a = st.a * (0.55 + 0.45 * math.sin(t * st.sp + st.ph));
        c.drawCircle(st.p, st.r * 5, Paint()..shader = ui.Gradient.radial(st.p, st.r * 5, [Color.fromRGBO(244, 240, 255, a * 0.3), const Color(0x00F4F0FF)]));
        c.drawCircle(st.p, st.r, Paint()..color = Color.fromRGBO(250, 246, 255, a));
      }
    }
    if (s.life.contains(Life.shooting)) _shooting(c, t);

    _body(c, o, r, breathe);
    if (part == 1) return; // the painted land goes on top of the orb, then part 2
    if (painted) {
      _living(c, size, t, o, r);
    } else {
      _ground(c, size, t, o, r);
    }

    // the land settles into the night where the sheet begins
    c.drawRect(Rect.fromLTRB(0, hz - 1, size.width, size.height), Paint()..shader = ui.Gradient.linear(Offset(0, hz), Offset(0, hz + g.h * 0.25), [_a(_night, 0), _night]));
  }

  void _body(Canvas c, Offset o, double r, double breathe) {
    final glow = s.glow * (1 + 0.12 * breathe);
    switch (s.kind) {
      case Body.sun:
      case Body.planet:
        c.drawCircle(o, r * 2.4, Paint()..shader = ui.Gradient.radial(o, r * 2.4, [_a(s.body, 0.38 * glow), _a(s.body, 0.1 * glow), _a(s.body, 0)], [0, 0.45, 1]));
        c.drawCircle(o, r, Paint()..shader = ui.Gradient.radial(o.translate(-r * 0.15, -r * 0.2), r * 1.15, [Color.lerp(s.body, const Color(0xFFFFF6E6), 0.45)!, s.body, Color.lerp(s.body, s.hor, 0.35)!], [0, 0.6, 1]));
      case Body.mist:
        // a soft, grainy orb with no edge, the light of Fajr through mist
        c.drawCircle(o, r * 2.2, Paint()..shader = ui.Gradient.radial(o, r * 2.2, [_a(Color.lerp(s.body, Colors.white, 0.4)!, 0.95), _a(s.body, 0.7), _a(Color.lerp(s.body, s.mid, 0.5)!, 0.25), _a(s.mid, 0)], [0, 0.28, 0.6, 1]));
      case Body.moon:
        c.drawCircle(o, r * 4, Paint()..shader = ui.Gradient.radial(o, r * 4, [_a(s.body, 0.22 * glow + 0.1), _a(s.body, 0)]));
        c.drawCircle(o, r, Paint()..shader = ui.Gradient.radial(o.translate(-r * 0.25, -r * 0.25), r * 1.3, [const Color(0xFFFFFCF4), s.body, Color.lerp(s.body, const Color(0xFFBDB2E0), 0.4)!], [0, 0.55, 1]));
        // two faint maria, so it reads as the moon and not a lamp
        c.drawCircle(o.translate(r * 0.25, -r * 0.1), r * 0.28, Paint()..color = const Color(0x14806FA8));
        c.drawCircle(o.translate(-r * 0.2, r * 0.3), r * 0.18, Paint()..color = const Color(0x10806FA8));
      case Body.crescent:
        c.drawCircle(o, r * 5, Paint()..shader = ui.Gradient.radial(o, r * 5, [_a(s.body, 0.2), _a(s.body, 0.2 * 0.12), _a(s.body, 0)], [0, 0.15, 1]));
        c.save();
        c.translate(o.dx, o.dy);
        c.rotate(0.55);
        final p = Path()
          ..moveTo(0, -r)
          ..arcTo(Rect.fromCircle(center: Offset.zero, radius: r), -math.pi / 2, math.pi, false)
          ..arcTo(Rect.fromLTRB(-r * 0.42, -r, r * 0.42, r), math.pi / 2, -math.pi, false)
          ..close();
        c.drawPath(p, Paint()..shader = ui.Gradient.radial(Offset(r * 0.6, 0), r * 1.2, [const Color(0xFFFFFAF0), s.body]));
        c.restore();
      case Body.star:
        // a bright planet low over the plain, Venus-like
        c.drawCircle(o, r * 6, Paint()..shader = ui.Gradient.radial(o, r * 6, [_a(s.body, 0.35 * glow), _a(s.body, 0)]));
        c.drawCircle(o, r * 0.35, Paint()..color = const Color(0xFFFFFCF4));
    }
  }

  void _ground(Canvas c, Size size, double t, Offset o, double r) {
    final hz = g.horizon, w = size.width;
    Color land(double k) => Color.lerp(Color.lerp(s.mid, _night, 0.45)!, _night, k)!;
    // the land's lit edge facing the orb
    Paint rim(double k) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = ui.Gradient.radial(o, g.w * 0.8, [_a(s.body, 0.55 * s.glow * k), _a(s.body, 0)]);
    final drift = s.life.contains(Life.drift) ? t * 2 * math.pi / 12 : 0.0;

    Path wave(double base, double amp, List<(double, double, double)> parts, double phase) {
      final p = Path()..moveTo(0, size.height);
      for (var i = 0; i <= 60; i++) {
        final x = w * i / 60;
        var y = base;
        for (final (k, a, ph) in parts) {
          y -= amp * a * math.sin(2 * math.pi * k * x / w + ph + phase * k);
        }
        p.lineTo(x, y);
      }
      return p
        ..lineTo(w, size.height)
        ..close();
    }

    switch (s.ground) {
      case Ground.dome:
        final rect = Rect.fromCenter(center: Offset(w * 0.5, hz + g.h * 0.2), width: w * 2.1, height: g.h * 0.5);
        c.drawOval(rect, Paint()..shader = ui.Gradient.linear(Offset(0, rect.top), Offset(0, hz + g.h * 0.1), [land(0.1), land(0.6)]));
        c.drawArc(rect, math.pi * 1.1, math.pi * 0.8, false, rim(1));
      case Ground.dunes:
        // three ranges, the nearer the darker; they slide past each other on a seamless loop
        final far = wave(hz - g.h * 0.035, g.h * 0.012, const [(1, 1, 0.3), (2, 0.5, 1.4)], drift * 0.3);
        final mid = wave(hz - g.h * 0.012, g.h * 0.016, const [(1, 0.8, 2.0), (3, 0.4, 0.2)], drift * 0.6);
        final near = wave(hz + g.h * 0.012, g.h * 0.02, const [(1, 1, 4.0), (2, 0.6, 1.0)], drift);
        c.drawPath(far, Paint()..color = Color.lerp(land(0.05), s.hor, 0.35)!);
        c.drawPath(far, rim(0.7));
        c.drawPath(mid, Paint()..color = land(0.3));
        c.drawPath(mid, rim(0.5));
        c.drawPath(near, Paint()..color = land(0.6));
      case Ground.ridge:
        // one long winding ridge, lit on one flank (the reference's «dune path»)
        final ridge = wave(hz - g.h * 0.01, g.h * 0.03, const [(1, 1, 0.6), (2, 0.35, 2.2)], drift * 0.5);
        c.drawPath(ridge, Paint()..shader = ui.Gradient.linear(Offset(0, hz - g.h * 0.05), Offset(w, hz + g.h * 0.04), [Color.lerp(s.body, s.hor, 0.55)!, land(0.2), land(0.7)], [0, 0.45, 1]));
        c.drawPath(ridge, rim(1));
      case Ground.peaks:
        // three soft ranges, pastel to dark, rounded like painted hills (no sharp triangles)
        for (final (base, k, ph, n) in const [(-0.05, 0.12, 0.0, 3), (-0.025, 0.38, 1.7, 4), (0.005, 0.68, 3.1, 3)]) {
          final p = Path()..moveTo(0, size.height);
          for (var i = 0; i <= 48; i++) {
            final x = w * i / 48;
            final u = x / w * n * math.pi + ph;
            final hgt = g.h * 0.028 * math.pow(math.sin(u).abs(), 0.8) * (0.7 + 0.3 * math.sin(u * 0.5 + ph));
            p.lineTo(x, hz + g.h * base - hgt);
          }
          p
            ..lineTo(w, size.height)
            ..close();
          c.drawPath(p, Paint()..color = Color.lerp(Color.lerp(s.hor, s.mid, 0.4)!, _night, k)!);
        }
      case Ground.mist:
        // no hard land: layers of mist that breathe
        for (var i = 0; i < 3; i++) {
          final y = hz - g.h * (0.03 - i * 0.02) + math.sin(t * 2 * math.pi / 10 + i) * g.h * 0.004;
          c.drawRect(Rect.fromLTRB(0, y - g.h * 0.06, w, size.height), Paint()..shader = ui.Gradient.linear(Offset(0, y - g.h * 0.06), Offset(0, y + g.h * 0.03), [_a(s.hor, 0), _a(Color.lerp(s.hor, _night, 0.25 + i * 0.25)!, 0.85)]));
        }
      case Ground.water:
        final shore = hz - g.h * 0.03;
        c.drawRect(Rect.fromLTRB(0, shore, w, size.height), Paint()..shader = ui.Gradient.linear(Offset(0, shore), Offset(0, hz + g.h * 0.1), [Color.lerp(s.hor, s.mid, 0.5)!, land(0.5)]));
        // far bank
        c.drawPath(wave(shore + 1, g.h * 0.006, const [(2, 1, 0.5), (5, 0.4, 1.0)], 0), Paint()..color = land(0.35));
        // the moon's path on the water, shimmering
        final ripple = s.life.contains(Life.ripple);
        for (var i = 0; i < 9; i++) {
          final y = shore + g.h * 0.006 + i * g.h * 0.006;
          final wob = ripple ? math.sin(t * 2.4 + i * 1.7) : 0.0;
          final half = r * (1.1 - i * 0.06) * (1 + 0.25 * wob);
          c.drawLine(Offset(o.dx - half, y), Offset(o.dx + half, y), Paint()
            ..strokeWidth = 1.3
            ..color = _a(s.body, (0.55 - i * 0.05) * (0.7 + 0.3 * wob)));
        }
      case Ground.plain:
        c.drawRect(Rect.fromLTRB(0, hz - g.h * 0.012, w, size.height), Paint()..color = land(0.55));
        c.drawLine(Offset(0, hz - g.h * 0.012), Offset(w, hz - g.h * 0.012), Paint()
          ..strokeWidth = 1.2
          ..shader = ui.Gradient.linear(Offset.zero, Offset(w, 0), [_a(s.hor, 0), _a(Color.lerp(s.hor, Colors.white, 0.3)!, 0.7), _a(s.hor, 0)], [0, 0.5, 1]));
    }
    if (s.life.contains(Life.haze)) {
      final y = hz - g.h * 0.05 + math.sin(t * 2 * math.pi / 12) * g.h * 0.006;
      final x = (t * w / 24) % (w * 2) - w * 0.5;
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w * 1.2, height: g.h * 0.03), Paint()..shader = ui.Gradient.radial(Offset(x, y), w * 0.6, [_a(Color.lerp(s.hor, Colors.white, 0.4)!, 0.14), _a(s.hor, 0)]));
    }
  }

  /// Over a painted backdrop: just what moves (light on the water, drifting haze).
  void _living(Canvas c, Size size, double t, Offset o, double r) {
    final hz = g.horizon, w = size.width;
    if (s.ground == Ground.water) {
      final shore = hz - g.h * 0.02;
      for (var i = 0; i < 9; i++) {
        final y = shore + g.h * 0.006 + i * g.h * 0.006;
        final wob = math.sin(t * 2.4 + i * 1.7);
        final half = r * (1.1 - i * 0.06) * (1 + 0.25 * wob);
        c.drawLine(Offset(o.dx - half, y), Offset(o.dx + half, y), Paint()
          ..strokeWidth = 1.2
          ..color = _a(s.body, (0.45 - i * 0.04) * (0.7 + 0.3 * wob)));
      }
    }
    if (s.life.contains(Life.haze) || s.life.contains(Life.drift)) {
      final y = hz - g.h * 0.04 + math.sin(t * 2 * math.pi / 12) * g.h * 0.006;
      final x = (t * w / 24) % (w * 2) - w * 0.5;
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w * 1.2, height: g.h * 0.03), Paint()..shader = ui.Gradient.radial(Offset(x, y), w * 0.6, [_a(Color.lerp(s.hor, Colors.white, 0.4)!, 0.12), _a(s.hor, 0)]));
    }
  }

  void _shooting(Canvas c, double t) {
    const period = 7.0, life = 0.9;
    final cycle = (t / period).floor();
    final age = t - cycle * period;
    if (age > life) return;
    final rnd = math.Random(cycle * 7919 + 5);
    final p = Curves.easeOutCubic.transform(age / life);
    final start = Offset(g.w * (0.4 + rnd.nextDouble() * 0.55), g.top + (g.horizon - g.top) * (0.05 + rnd.nextDouble() * 0.35));
    final dir = Offset(-math.cos(0.45), math.sin(0.45));
    final head = start + dir * (g.w * 0.4 * p);
    final tail = head - dir * (g.w * 0.14 * (1 - p * 0.4));
    final fade = age < life * 0.75 ? 1.0 : (life - age) / (life * 0.25);
    c.drawLine(tail, head, Paint()
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..shader = ui.Gradient.linear(tail, head, [const Color(0x00FFFFFF), Color.fromRGBO(255, 248, 235, 0.9 * fade)]));
  }

  void _aurora(Canvas c, double t) {
    // three soft ribbons of lilac and candle light, waving on a 12 s loop
    final band = g.horizon - g.top;
    const cols = [Color(0xFFC9B6FF), Color(0xFF9B82F0), Color(0xFFFFC48A)];
    for (var k = 0; k < 3; k++) {
      final p = Path();
      final base = g.top + band * (0.3 + k * 0.12);
      for (var i = 0; i <= 40; i++) {
        final x = g.w * i / 40;
        final y = base + band * 0.08 * math.sin(2 * math.pi * x / g.w * (1 + k * 0.5) + t * 2 * math.pi / 12 + k);
        i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
      }
      c.drawPath(p, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band * (0.16 - k * 0.03)
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(Offset(0, base - band * 0.1), Offset(0, base + band * 0.1), [_a(cols[k], 0), _a(cols[k], 0.32 - k * 0.06), _a(cols[k], 0)], [0, 0.5, 1]));
    }
  }

  @override
  bool shouldRepaint(SceneLifePainter o) => o.s != s || o.g != g || o.painted != painted || o.part != part;
}

/// A still little picture of a scene, for the picker in «التخصيص».
class SkyThumb extends StatelessWidget {
  const SkyThumb(this.index, {super.key});
  final int index;
  static final _t = ValueNotifier<double>(3.0);
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final s = SkyScene.all[index];
        final g = SceneGeo(c.maxWidth, c.maxHeight, 0, 0.72);
        final bd = SkyScene.backdrop(index);
        return RepaintBoundary(
          child: Stack(fit: StackFit.expand, children: [
            if (bd != null) Image.asset(bd, fit: BoxFit.cover, cacheWidth: 300, alignment: const Alignment(0, -0.35)),
            if (bd == null) CustomPaint(painter: SceneBackPainter(s, g)),
            if (bd == null) CustomPaint(painter: SceneLifePainter(s, g, _t)),
          ]),
        );
      });
}
