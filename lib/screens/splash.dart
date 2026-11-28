import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../theme.dart';
import '../services/notify.dart';
import 'home.dart';
import 'onboarding.dart';

/// Animated intro (~2.4 s): the dawn sky slowly opens, the arch traces itself, the orb rises
/// inside it and blooms, then the name settles. Everything is transforms and one painter: 120 fps.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.launchPayload});
  final String? launchPayload;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  late final AnimationController drift = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    c.forward().whenComplete(_go);
  }

  void _go() {
    if (!mounted) return;
    final p = widget.launchPayload;
    final s = Settings.I;
    // guests from older versions see the welcome + account page once
    Widget next = !s.onboarded ? const OnboardingFlow() : (s.guest && !s.accountPitched && p == null ? const AccountPitchScreen() : const HomeShell());
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 420),
      pageBuilder: (_, __, ___) => next,
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
    ));
    // opened from a notification: go where it points once home is up
    if (p != null) Future.delayed(const Duration(milliseconds: 450), () => Notify.onOpen?.call(p));
  }

  @override
  void dispose() {
    c.dispose();
    drift.dispose();
    super.dispose();
  }

  double _iv(double a, double b, [Curve curve = Curves.easeOutCubic]) => curve.transform(((c.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Scaffold(
      backgroundColor: SK.bg,
      body: AnimatedBuilder(
        animation: Listenable.merge([c, drift]),
        builder: (_, __) {
          final sky = _iv(0, .5, Curves.easeOut);
          final draw = _iv(.1, .5, Curves.easeOutCubic);
          final glow = _iv(.3, .8, Curves.easeOut);
          final word = _iv(.6, .92);
          final d = drift.value;
          return Stack(fit: StackFit.expand, children: [
            // the dawn painting, slowly opening and drifting
            Opacity(
              opacity: 0.85 * sky,
              child: Transform.scale(
                scale: 1.12 - 0.08 * sky + 0.015 * math.sin(d * math.pi),
                child: Image.asset('assets/bg/splash.jpg', fit: BoxFit.cover, errorBuilder: (_, __, ___) => Image.asset('assets/bg/welcome.jpg', fit: BoxFit.cover)),
              ),
            ),
            // warm light breathing up from the horizon
            Positioned(
              left: 0,
              right: 0,
              bottom: -size.width * 0.5,
              height: size.width * 1.4,
              child: Opacity(
                opacity: (0.35 + 0.25 * glow) * (0.85 + 0.15 * d),
                child: const DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(colors: [Color(0x66FFC48A), Color(0x00FFC48A)]))),
              ),
            ),
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x99120A1C), Color(0x00120A1C), Color(0xCC120A1C)], stops: [0, .45, 1]))),
            // the owner's logo: blooms in, a light sweeps across it, the sparkle over the dome twinkles
            Center(
              child: SizedBox(
                width: size.width * 0.62,
                child: AspectRatio(
                  aspectRatio: 1045 / 500,
                  child: LayoutBuilder(builder: (_, box) {
                    final sweep = _iv(.45, .95, Curves.easeInOut);
                    final tw = _iv(.7, 1, Curves.easeOut);
                    return Stack(clipBehavior: Clip.none, children: [
                      // warm halo behind the dome
                      Positioned(
                        left: box.maxWidth * 0.5 - box.maxWidth * 0.32,
                        top: box.maxHeight * 0.3 - box.maxWidth * 0.32,
                        width: box.maxWidth * 0.64,
                        height: box.maxWidth * 0.64,
                        child: Opacity(
                          opacity: glow * (0.8 + 0.2 * d),
                          child: const DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x66FFC48A), Color(0x22E2647A), Color(0x00E2647A)]))),
                        ),
                      ),
                      Positioned.fill(
                        child: Opacity(
                          opacity: draw,
                          child: Transform.scale(
                            scale: 0.9 + 0.1 * Curves.easeOutBack.transform(draw),
                            child: ShaderMask(
                              blendMode: BlendMode.srcIn,
                              shaderCallback: (r) => LinearGradient(
                                begin: Alignment(-1.6 + 3.2 * sweep, -0.4),
                                end: Alignment(-0.6 + 3.2 * sweep, 0.4),
                                colors: const [SK.lilacSoft, Color(0xFFFFE6C4), SK.lilacSoft],
                                stops: const [0.2, 0.5, 0.8],
                              ).createShader(r),
                              child: Image.asset('assets/brand/logo.png', fit: BoxFit.contain, filterQuality: FilterQuality.high),
                            ),
                          ),
                        ),
                      ),
                      // sparkle twinkle over the dome
                      Positioned(
                        left: box.maxWidth * 0.498 - 18,
                        top: box.maxHeight * 0.30 - 18,
                        width: 36,
                        height: 36,
                        child: IgnorePointer(
                          child: Opacity(
                            opacity: (tw * (0.55 + 0.45 * math.sin(d * math.pi * 2).abs())).clamp(0, 1),
                            child: Transform.scale(
                              scale: 0.6 + 0.6 * tw,
                              child: const DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0xCCFFF3E0), Color(0x00FFC48A)]))),
                            ),
                          ),
                        ),
                      ),
                    ]);
                  }),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 36,
              child: Opacity(opacity: word * 0.8, child: Text('مواقيت الصلاة · حصن المسلم · القرآن', textAlign: TextAlign.center, style: SK.t(12, c: SK.text3, ls: 0.4))),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: size.height / 2 + size.width * 0.62 * 500 / 1045 / 2 + 18,
              child: Opacity(opacity: word, child: Text('SAKINA', textAlign: TextAlign.center, style: SK.t(11, w: FontWeight.w500, c: SK.lilac, ls: 6 + 4 * (1 - word)))),
            ),
          ]);
        },
      ),
    );
  }
}
