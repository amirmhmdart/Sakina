import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';

import 'live_sky.dart';
import 'sky_scenes.dart';

/// The full-screen painted sky behind every screen, and a softened copy of it that the glass shows
/// through. Frosted glass here costs (almost) nothing: instead of blurring live every frame, each glass
/// surface draws the part of the pre-blurred painting that lies right behind it.
class Backdrop {
  /// The paintings are 2:3 portrait (1024×1536); on the phone they cover the screen, top-aligned.
  static const aspect = 2 / 3;

  /// The softened painting for the sky on screen (null while loading or for code-only skies).
  static final blurred = ValueNotifier<ui.Image?>(null);

  /// The painting itself, for the «clear» look (loaded only when that look is used).
  static final sharpImage = ValueNotifier<ui.Image?>(null);
  static int _loaded = -1;

  /// The screen in logical pixels (set by the sky).
  static Size screen = const Size(412, 915);

  /// «تعتيم الخلفية» (0–0.6): the glass carries the same veil as the sky around it.
  static double get dim => Settings.I.dim;

  static String? sharp(int scene) => scene >= 1 && scene <= 20 ? 'assets/sky/v2/p${scene.toString().padLeft(2, '0')}.webp' : null;
  static String? soft(int scene) => scene >= 1 && scene <= 20 ? 'assets/sky/v2/p${scene.toString().padLeft(2, '0')}_blur.webp' : null;

  /// One fixed line for the whole app: content always starts here (a share of the screen height),
  /// whatever the sky or the page.
  static const baseline = 0.25; // the top quarter is the painting's moment; content starts right under it

  /// Where the painting lies on the screen: it covers the screen with a little room to spare (×1.2)
  /// and slides up or down so that its own land line falls exactly on [baseline].
  static Rect rect([Size? s, int? scene]) {
    final w = (s ?? screen).width, h = (s ?? screen).height;
    final cover = (w / aspect > h) ? w : h * aspect;
    final pw = cover * 1.25, ph = pw / aspect;
    final crest = SkyScene.all[scene ?? Sky.scene.value].crest ?? 0.42;
    final top = (h * baseline - crest * ph).clamp(h - ph, 0.0);
    return Rect.fromLTWH((w - pw) / 2, top, pw, ph);
  }

  /// «خط الأفق هو الـ baseline»: where the painting's land line falls on this screen (logical px from the
  /// top). Pages start their content right on it, so words never sit on the light of the sky.
  static double horizonY(Size size, [int? scene]) => size.height * baseline;

  /// Brightness behind a rectangle of the screen (the 95th-percentile linear luminance of the painting
  /// there, from a small map made with the painting), 0..1; null while it's loading.
  static double? lightBehind(Rect r) {
    final m = lum;
    if (m == null) return null;
    final pr = rect();
    final x0 = (((r.left - pr.left) / pr.width) * m.w).floor().clamp(0, m.w - 1);
    final x1 = (((r.right - pr.left) / pr.width) * m.w).ceil().clamp(1, m.w);
    final y0 = (((r.top - pr.top) / pr.height) * m.h).floor().clamp(0, m.h - 1);
    final y1 = (((r.bottom - pr.top) / pr.height) * m.h).ceil().clamp(1, m.h);
    var mx = 0.0;
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        final v = m.y[y * m.w + x];
        if (v > mx) mx = v;
      }
    }
    return mx;
  }

  static LumMap? lum;

  static Future<void> load(int scene) async {
    if (_loaded == scene) return;
    _loaded = scene;
    final p = soft(scene);
    if (p == null) {
      blurred.value = null;
      return;
    }
    try {
      final data = await rootBundle.load(p);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final f = await codec.getNextFrame();
      try {
        final j = jsonDecode(await rootBundle.loadString('assets/sky/v2/p${scene.toString().padLeft(2, '0')}_lum.json')) as Map<String, dynamic>;
        if (_loaded == scene) lum = LumMap(j['w'] as int, j['h'] as int, [for (final v in j['y'] as List) (v as num).toDouble()]);
      } catch (_) {
        lum = null;
      }
      if (_loaded == scene) blurred.value = f.image;
      if (GlassLook.style == 1) {
        final sd = await rootBundle.load(sharp(scene)!);
        final sc = await ui.instantiateImageCodec(sd.buffer.asUint8List(), targetWidth: 720);
        final sf = await sc.getNextFrame();
        if (_loaded == scene) sharpImage.value = sf.image;
      }
    } catch (_) {
      blurred.value = null;
    }
  }
}

/// The three kinds of glass, one system for the whole app.
/// clear: see-through with a lit rim (chips, small buttons over the sky).
/// frosted: the sky softened behind it (cards, info bars, the tab bar).
/// blur: softened and deeper (big panels, sheets, long lists).
enum GlassKind { clear, frosted, blur }

/// The four looks offered for the whole app's glass (one is chosen; previews render each):
/// 0 frosted (soft sky, a little deeper), 1 clear (the sharp sky through glass, iOS), 2 milky (bright
/// One UI blur), 3 smoke (deep, with a candle-and-lilac rim), 4 frosted and bevelled (the app's look:
/// adaptive depth, a light top-left edge and a shaded bottom-right one, like cut glass).
class GlassLook {
  static int style = 4; // «frosted, bevelled» (Amir, 2026-11-30, after «clear»)
}

/// One glass surface. Draws, in order: the softened sky behind it (frosted, blur), a tint in the
/// colour of the sky, a light lip at the top, the child, and a rim of light on the edges.
class GlassSurface extends SingleChildRenderObjectWidget {
  const GlassSurface({super.key, required this.kind, required this.radius, required this.tint, this.fixed, super.child});
  final GlassKind kind;
  final double radius;
  final Color tint; // the sky's colour
  final Color? fixed; // a caller's own fill (keeps old looks where asked for)

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGlass(kind, radius, tint, fixed, Scrollable.maybeOf(context)?.position);

  @override
  void updateRenderObject(BuildContext context, _RenderGlass r) {
    r
      ..kind = kind
      ..radius = radius
      ..tint = tint
      ..fixed = fixed
      ..scroll = Scrollable.maybeOf(context)?.position;
  }
}

class _RenderGlass extends RenderProxyBox {
  _RenderGlass(this._kind, this._radius, this._tint, this._fixed, this._scroll);
  GlassKind _kind;
  double _radius;
  Color _tint;
  Color? _fixed;
  ScrollPosition? _scroll;

  set kind(GlassKind v) {
    if (v == _kind) return;
    _kind = v;
    markNeedsPaint();
  }

  set radius(double v) {
    if (v == _radius) return;
    _radius = v;
    markNeedsPaint();
  }

  set tint(Color v) {
    if (v == _tint) return;
    _tint = v;
    markNeedsPaint();
  }

  set fixed(Color? v) {
    if (v == _fixed) return;
    _fixed = v;
    markNeedsPaint();
  }
  set scroll(ScrollPosition? v) {
    if (v == _scroll) return;
    if (attached) _scroll?.removeListener(markNeedsPaint);
    _scroll = v;
    if (attached) _scroll?.addListener(markNeedsPaint);
  }

  // what's behind moves when the content scrolls, the tabs slide or the sky changes: repaint then
  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scroll?.addListener(markNeedsPaint);
    Sky.camera.addListener(markNeedsPaint);
    Backdrop.blurred.addListener(markNeedsPaint);
    Backdrop.sharpImage.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _scroll?.removeListener(markNeedsPaint);
    Sky.camera.removeListener(markNeedsPaint);
    Backdrop.blurred.removeListener(markNeedsPaint);
    Backdrop.sharpImage.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = context.canvas;
    final box = offset & size;
    final rr = RRect.fromRectAndRadius(box, Radius.circular(_radius));
    final img = Backdrop.blurred.value;
    c.save();
    c.clipRRect(rr);
    final look = GlassLook.style;
    if (_fixed != null) {
      c.drawRect(box, Paint()..color = _fixed!);
    } else if (look == 1) {
      // clear: the sky itself through the glass, only lightly tinted
      final sharp = Backdrop.sharpImage.value;
      if (sharp != null) {
        final g = localToGlobal(Offset.zero) & size;
        final pr = Backdrop.rect();
        final sx = sharp.width / pr.width, sy = sharp.height / pr.height;
        c.drawImageRect(sharp, Rect.fromLTWH((g.left - pr.left) * sx, (g.top - pr.top) * sy, g.width * sx, g.height * sy), box, Paint()..filterQuality = FilterQuality.low);
      }
      if (Backdrop.dim > 0) c.drawRect(box, Paint()..color = const Color(0xFF0A0612).withValues(alpha: Backdrop.dim));
      // adaptive glass: it reads how bright the painting is right behind it and darkens itself just
      // enough for white text to stay at 4.5:1 or better; over dark land it stays almost clear
      final behind = (Backdrop.lightBehind(localToGlobal(Offset.zero) & size) ?? 0.2) * (1 - Backdrop.dim);
      const target = 0.18; // white on it ≥ 4.5:1
      final base = _kind == GlassKind.blur ? 0.30 : 0.10;
      final need = behind > target ? (behind - target) / (behind - 0.006) : 0.0;
      final a = need.clamp(base, 0.72);
      c.drawRect(box, Paint()..color = const Color(0xFF120A1C).withValues(alpha: a));
      final lip = 0.20 * (1 - a); // the white lip fades as the glass deepens, so it never lifts the light again
      c.drawRect(box, Paint()..shader = ui.Gradient.linear(box.topLeft, box.bottomRight, [Colors.white.withValues(alpha: lip), Colors.white.withValues(alpha: 0.02), Colors.white.withValues(alpha: lip * 0.5)], [0, 0.5, 1]));
    } else if (look == 4) {
      // «frosted, bevelled»: the sky softened behind it, deepened just enough for the text (it reads the
      // light behind it), a breath of white frost, and the sky's colour
      if (img != null) {
        final g = localToGlobal(Offset.zero) & size;
        final pr = Backdrop.rect();
        final sx = img.width / pr.width, sy = img.height / pr.height;
        c.drawImageRect(img, Rect.fromLTWH((g.left - pr.left) * sx, (g.top - pr.top) * sy, g.width * sx, g.height * sy), box, Paint()..filterQuality = FilterQuality.low);
      }
      if (Backdrop.dim > 0) c.drawRect(box, Paint()..color = const Color(0xFF0A0612).withValues(alpha: Backdrop.dim));
      final behind = (Backdrop.lightBehind(localToGlobal(Offset.zero) & size) ?? 0.15) * (1 - Backdrop.dim);
      const target = 0.16;
      final base = _kind == GlassKind.blur ? 0.42 : (_kind == GlassKind.clear ? 0.12 : 0.26);
      final need = behind > target ? (behind - target) / (behind - 0.006) : 0.0;
      c.drawRect(box, Paint()..color = const Color(0xFF120A1C).withValues(alpha: need.clamp(base, 0.8)));
      c.drawRect(box, Paint()..color = Colors.white.withValues(alpha: _kind == GlassKind.clear ? 0.04 : 0.06));
      c.drawRect(box, Paint()..shader = ui.Gradient.linear(box.topCenter, box.bottomCenter, [_tint.withValues(alpha: 0.16), _tint.withValues(alpha: 0.05)]));
    } else if (look == 2 || look == 3) {
      if (img != null) {
        final g = localToGlobal(Offset.zero) & size;
        final pr = Backdrop.rect();
        final sx = img.width / pr.width, sy = img.height / pr.height;
        c.drawImageRect(img, Rect.fromLTWH((g.left - pr.left) * sx, (g.top - pr.top) * sy, g.width * sx, g.height * sy), box, Paint()..filterQuality = FilterQuality.low);
      }
      if (look == 2) {
        // milky: bright and soft, like One UI
        c.drawRect(box, Paint()..color = Colors.white.withValues(alpha: _kind == GlassKind.blur ? 0.16 : 0.24));
        c.drawRect(box, Paint()..color = _tint.withValues(alpha: 0.12));
      } else {
        // smoke: deep, quiet glass
        c.drawRect(box, Paint()..color = const Color(0xFF120A1C).withValues(alpha: _kind == GlassKind.blur ? 0.74 : 0.64));
        c.drawRect(box, Paint()..shader = ui.Gradient.linear(box.topLeft, box.bottomRight, [_tint.withValues(alpha: 0.20), _tint.withValues(alpha: 0.04)]));
      }
    } else {
      if (_kind != GlassKind.clear && img != null) {
        // the part of the softened painting right behind this surface
        final g = localToGlobal(Offset.zero) & size;
        final pr = Backdrop.rect();
        final sx = img.width / pr.width, sy = img.height / pr.height;
        final src = Rect.fromLTWH((g.left - pr.left) * sx, (g.top - pr.top) * sy, g.width * sx, g.height * sy);
        c.drawImageRect(img, src, box, Paint()..filterQuality = FilterQuality.low);
      }
      // the tint: a little of the sky's colour, lighter for clear, deeper for blur
      final (a1, a2, dark) = switch (_kind) {
        GlassKind.clear => (0.16, 0.06, 0.0),
        GlassKind.frosted => (0.22, 0.10, 0.28),
        GlassKind.blur => (0.18, 0.10, 0.55),
      };
      if (dark > 0) c.drawRect(box, Paint()..color = const Color(0xFF120A1C).withValues(alpha: dark));
      c.drawRect(
        box,
        Paint()
          ..shader = ui.Gradient.linear(box.topLeft, box.bottomRight, [
            Color.alphaBlend(Colors.white.withValues(alpha: a1 * 0.45), _tint.withValues(alpha: a1)),
            _tint.withValues(alpha: a2),
            _tint.withValues(alpha: a1 * 0.8),
          ], [0, 0.55, 1]),
      );
      // frosted texture: a whisper of white on top
      if (_kind == GlassKind.frosted) c.drawRect(box, Paint()..color = Colors.white.withValues(alpha: 0.035));
    }
    c.restore();
    super.paint(context, offset);
    // rim of light, bright top-left and bottom-right, and a soft lip inside the top edge
    final rim = RRect.fromRectAndRadius(box.deflate(0.5), Radius.circular(_radius));
    context.canvas.drawRRect(
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = GlassLook.style == 1 ? 1.6 : (GlassLook.style == 3 ? 1.4 : 1)
        ..shader = ui.Gradient.linear(
          box.topLeft,
          box.bottomRight,
          GlassLook.style == 4
              ? [Colors.white.withValues(alpha: 0.55), Colors.white.withValues(alpha: 0.10), Colors.black.withValues(alpha: 0.35)]
              : GlassLook.style == 3
              ? [const Color(0xFFFFC48A).withValues(alpha: 0.85), Colors.white.withValues(alpha: 0.05), const Color(0xFFC9B6FF).withValues(alpha: 0.75)]
              : GlassLook.style == 1
                  ? [Colors.white.withValues(alpha: 0.7), Colors.white.withValues(alpha: 0.1), Colors.white.withValues(alpha: 0.4)]
                  : [Colors.white.withValues(alpha: 0.48), Colors.white.withValues(alpha: 0.08), Colors.white.withValues(alpha: 0.26)],
          [0, 0.5, 1],
        ),
    );
    context.canvas.save();
    context.canvas.clipRect(Rect.fromLTWH(box.left, box.top, box.width, _radius.clamp(6, box.height / 2)));
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(box.deflate(1.6), Radius.circular(_radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.white.withValues(alpha: 0.12),
    );
    context.canvas.restore();
  }
}

/// The sky's colour for the glass, following the scene on screen.
Color skyTint(int scene) => SkyScene.all[scene].tint;


/// A coarse map of the painting's brightness (linear luminance, 95th percentile per cell).
class LumMap {
  const LumMap(this.w, this.h, this.y);
  final int w, h;
  final List<double> y;
}
