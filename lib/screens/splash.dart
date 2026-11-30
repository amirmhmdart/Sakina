import 'dart:ui' show ImageFilter;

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
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2300));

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
      pageBuilder: (_, _, _) => next,
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
    ));
    // opened from a notification: go where it points once home is up
    if (p != null) Future.delayed(const Duration(milliseconds: 450), () => Notify.onOpen?.call(p));
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  double _iv(double a, double b, [Curve curve = Curves.easeOutCubic]) => curve.transform(((c.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final logoW = size.width * 0.56;
    return Scaffold(
      backgroundColor: const Color(0xFF0E0816),
      body: AnimatedBuilder(
        animation: c,
        builder: (_, _) {
          // the white logo forms out of nothing: a soft edge of light rises through it (a mask), the
          // blur settles into sharp lines, then a breath of light over the dome. Calm, ~2 s.
          final form = _iv(.05, .62, Curves.easeInOutCubic);
          final focus = _iv(.05, .7, Curves.easeOutCubic);
          final halo = _iv(.45, .85, Curves.easeOut);
          final word = _iv(.62, .92);
          return Stack(fit: StackFit.expand, children: [
            // the faintest glow where the logo will be
            Center(
              child: Opacity(
                opacity: 0.55 * halo,
                child: Container(
                  width: logoW * 1.5,
                  height: logoW * 1.5,
                  decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x26C9B6FF), Color(0x00C9B6FF)])),
                ),
              ),
            ),
            Center(
              child: SizedBox(
                width: logoW,
                child: AspectRatio(
                  aspectRatio: 1045 / 500,
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (r) {
                      final edge = 1.25 - 1.6 * form; // the rising line of the mask, bottom → top
                      return LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: const [Colors.white, Colors.white, Colors.transparent],
                        stops: [0, (1 - edge).clamp(0.0, 1.0), (1 - edge + 0.35).clamp(0.0, 1.0)],
                      ).createShader(r);
                    },
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 9 * (1 - focus), sigmaY: 9 * (1 - focus)),
                      child: Transform.scale(
                        scale: 1.06 - 0.06 * focus,
                        child: Image.asset('assets/brand/logo.png', fit: BoxFit.contain, filterQuality: FilterQuality.high, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: size.height / 2 + logoW * 500 / 1045 / 2 + 22,
              child: Opacity(opacity: word * 0.7, child: Text('SAKINA', textAlign: TextAlign.center, style: SK.t(10.5, w: FontWeight.w500, c: Colors.white, ls: 7 + 3 * (1 - word)))),
            ),
          ]);
        },
      ),
    );
  }
}
