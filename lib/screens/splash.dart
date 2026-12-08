import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../theme.dart';
import '../services/audio.dart';
import '../services/notify.dart';
import 'home.dart';
import 'onboarding.dart';

/// «النجمة الهادية» (~2.6 s, then a short hold): on a dawn sky that slowly lightens, a star crosses
/// with a fine trail of light, settles in the dome of the logo and blooms; a ring of candle light
/// then spreads from it across the letters and reveals the mark. The ring follows
/// assets/brand/logo_reveal_star.png (tool/splash_star_map.py): each logo pixel's moment to light.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.launchPayload});
  final String? launchPayload;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashArt {
  _SplashArt(this.logo, this.map, this.sky, ui.FragmentProgram program)
      : logoShader = program.fragmentShader() {
    logoShader
      ..setImageSampler(0, logo)
      ..setImageSampler(1, map);
  }

  final ui.Image logo, map, sky;
  final ui.FragmentShader logoShader;

  void dispose() {
    logoShader.dispose();
    logo.dispose();
    map.dispose();
    sky.dispose();
  }

  static Future<_SplashArt> load() async {
    Future<ui.Image> img(String path) async {
      final codec = await ui.instantiateImageCodec((await rootBundle.load(path)).buffer.asUint8List());
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    }

    final program = await ui.FragmentProgram.fromAsset('shaders/splash_logo.frag');
    final images = await Future.wait([
      img('assets/brand/logo.png'),
      img('assets/brand/logo_reveal_star.png'),
      img('assets/sky/v2/p11.webp'),
    ], cleanUp: (image) => image.dispose());
    return _SplashArt(images[0], images[1], images[2], program);
  }
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  // Silent: 2.6 s of motion + a short hold. With the basmala (Minshawi, speech 0.3–3.65 s of
  // res/raw/intro_basmala) the same motion is stretched so each word has its beat: the star flies on
  // «بسم الله», the ring reveals the mark on «الرحمن», the name settles on «الرحيم», and the app
  // opens just after the last word ends.
  double _motion = 2.6, _total = 2.95; // seconds
  late final AnimationController c = AnimationController(vsync: this);
  _SplashArt? art;

  /// A breath of sound on opening; never for an adhan launch, never in silent or vibrate mode.
  bool get _wantsVoice => Settings.I.openChime && Settings.I.onboarded && !(widget.launchPayload?.startsWith('adhan:') ?? false);

  @override
  void initState() {
    super.initState();
    _SplashArt.load().then((a) async {
      if (!mounted) {
        a.dispose();
        return;
      }
      final playVoice = _wantsVoice && await NativeFiles.chime();
      if (!mounted) {
        a.dispose();
        return;
      }
      if (playVoice) {
        _motion = 3.5;
        _total = 3.8;
      }
      c.duration = Duration(milliseconds: (_total * 1000).round());
      setState(() => art = a);
      c.forward().whenComplete(_go);
    }).catchError((_) {
      if (mounted) _go(); // never hold the app on a splash that can't draw
    });
  }

  void _go() {
    if (!mounted) return;
    final p = widget.launchPayload;
    final s = Settings.I;
    // guests from older versions see the welcome + account page once
    Widget next = !s.onboarded ? const OnboardingFlow() : (s.guest && !s.accountPitched && p == null ? const AccountPitchScreen() : const HomeShell());
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 420),
      pageBuilder: (_, _, _) => next,
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
    ));
    // opened from a notification: go where it points once home is up
    if (p != null) Future.delayed(const Duration(milliseconds: 450), () => Notify.onOpen?.call(p));
  }

  @override
  void dispose() {
    c.dispose();
    art?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF0E0816),
        body: art == null
            ? const SizedBox.expand()
            : AnimatedBuilder(
                animation: c,
                builder: (_, _) => CustomPaint(size: Size.infinite, painter: _GuidingStar(art!, c.value * _total / _motion)),
              ),
      );
}

double _iv(double t, double a, double b, [Curve c = Curves.easeInOutCubic]) => c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

class _GuidingStar extends CustomPainter {
  _GuidingStar(this.a, this.x);
  final _SplashArt a;
  final double x; // 0..1 over the motion (a little over 1 during the hold)

  void _drawLogo(Canvas canvas, Rect bounds, double progress) {
    if (progress <= 0) return;
    final lilac = SK.lilacSoft;
    final shader = a.logoShader
      ..setFloat(0, bounds.width)
      ..setFloat(1, bounds.height)
      ..setFloat(2, progress)
      ..setFloat(3, lilac.r)
      ..setFloat(4, lilac.g)
      ..setFloat(5, lilac.b)
      ..setFloat(6, SK.candle.r)
      ..setFloat(7, SK.candle.g)
      ..setFloat(8, SK.candle.b);
    canvas.save();
    canvas.translate(bounds.left, bounds.top);
    canvas.drawRect(Offset.zero & bounds.size, Paint()..shader = shader);
    canvas.restore();
  }

  void _glint(Canvas canvas, Offset c, double size, double alpha) {
    if (alpha <= 0) return;
    canvas.drawCircle(c, size * 2.2, Paint()..shader = ui.Gradient.radial(c, size * 2.2, [SK.candle.withValues(alpha: 0.45 * alpha), SK.candle.withValues(alpha: 0)]));
    final p = Paint()..color = Colors.white.withValues(alpha: 0.9 * alpha);
    for (final ang in [0.0, math.pi / 2]) {
      final dx = math.cos(ang), dy = math.sin(ang), l = size * 1.6, w = size * 0.12;
      canvas.drawPath(
        Path()
          ..moveTo(c.dx - dx * l, c.dy - dy * l)
          ..lineTo(c.dx - dy * w, c.dy + dx * w)
          ..lineTo(c.dx + dx * l, c.dy + dy * l)
          ..lineTo(c.dx + dy * w, c.dy - dx * w)
          ..close(),
        p,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size s) {
    // the dawn sky (cover), a little low at first, rising and lightening
    final iw = a.sky.width.toDouble(), ih = a.sky.height.toDouble();
    final scale = math.max(s.width / iw, s.height / ih);
    final dst = Rect.fromLTWH((s.width - iw * scale) / 2, (s.height - ih * scale) / 2 + 18 * (1 - _iv(x, 0, 1, Curves.easeOutCubic)), iw * scale, ih * scale);
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF0E0816));
    canvas.drawImageRect(a.sky, Rect.fromLTWH(0, 0, iw, ih), dst, Paint()..filterQuality = FilterQuality.medium);
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF0E0816).withValues(alpha: 0.82 - 0.45 * _iv(x, 0.3, 1.0, Curves.easeInOut)));

    final lw = s.width * 0.66, lh = lw * 500 / 1045;
    final r = Rect.fromCenter(center: Offset(s.width / 2, s.height * 0.6), width: lw, height: lh);
    final star = Offset(r.left + 522 / 1045 * lw, r.top + 160 / 500 * lh);

    // the star crosses the sky with a fine trail, settles in the dome and blooms
    final fly = _iv(x, 0.0, 0.36, Curves.easeOutCubic);
    final from = Offset(s.width * 0.82, s.height * 0.16);
    final pos = Offset.lerp(from, star, fly)!;
    if (fly < 1) {
      final tail = Offset.lerp(from, star, (fly - 0.35).clamp(0.0, 1.0))!;
      canvas.drawLine(tail, pos, Paint()..strokeWidth = 1.4..strokeCap = StrokeCap.round..shader = ui.Gradient.linear(tail, pos, [SK.candle.withValues(alpha: 0), SK.candle.withValues(alpha: 0.8)]));
    }
    final bloom = math.sin(math.pi * _iv(x, 0.32, 0.55, Curves.linear));
    _glint(canvas, pos, lw * (0.035 + 0.03 * bloom), fly < 1 ? 0.9 : 0.9 - 0.4 * _iv(x, 0.55, 0.8));

    // a ring of candle light spreads from the star and reveals the letters
    final p = -0.05 + 1.1 * _iv(x, 0.38, 0.9, Curves.easeInOutSine);
    _drawLogo(canvas, r, p);

    // the name settles under the mark
    final word = _iv(x, 0.82, 1.0, Curves.easeOut);
    if (word > 0) {
      final tp = TextPainter(
        text: TextSpan(text: 'SAKINA', style: SK.t(10.5, w: FontWeight.w500, c: Colors.white.withValues(alpha: 0.7 * word), ls: 7 + 3 * (1 - word))),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((s.width - tp.width) / 2, r.bottom + 22));
    }
  }

  @override
  bool shouldRepaint(covariant _GuidingStar o) => o.x != x;
}
