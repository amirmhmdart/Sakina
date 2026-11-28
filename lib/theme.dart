import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Sakina v5 design tokens: aubergine night, lilac for interaction, candle for time.
class SK {
  static const bg = Color(0xFF120A1C);
  static const plum = Color(0xFF2A1740);
  static const pearl = Color(0xFFF5F1FA);
  static const ink = Color(0xFF1A0F2A);
  static const lilac = Color(0xFFC9B6FF);
  static const lilacSoft = Color(0xFFE2D6FF);
  static const lilacDeep = Color(0xFF9B82F0);
  static const candle = Color(0xFFFFC48A);
  static const text2 = Color(0xB8F5F1FA); // 72%
  static const text3 = Color(0x9EF5F1FA); // 62%
  static const sep = Color(0x14FFFFFF);

  static const ui = 'Plex';
  /// KFGQPC Uthman Taha Naskh: the mushaf hand, made for adhkar, duas and hadith.
  static const dhikr = 'UthmanTN';
  /// KFGQPC Uthmanic Script Hafs v18: the Madinah mushaf font. Draws ayah numbers as ornate ends.
  static const quran = 'Hafs';
  static const naskh = 'Naskh';

  /// Qur'an text style. Words are never stretched (no justify), the line height is mushaf-like.
  static TextStyle q(double size, {Color c = pearl, double h = 2.05}) =>
      TextStyle(fontFamily: quran, fontFamilyFallback: const [dhikr, naskh], fontSize: size, height: h, color: c);

  static ThemeData theme() {
    final base = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      fontFamily: ui,
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(primary: lilac, secondary: candle, surface: plum, onSurface: pearl),
      splashFactory: InkSparkle.splashFactory,
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : const Color(0xB8F5F1FA)),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? lilacDeep : const Color(0x1FFFFFFF)),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: pearl, displayColor: pearl, fontFamily: ui),
    );
  }

  static TextStyle t(double size, {FontWeight w = FontWeight.w400, Color c = pearl, double? h, double ls = 0}) =>
      TextStyle(fontFamily: ui, fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls);
}

/// iOS-style liquid glass surface.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 24, this.padding = EdgeInsets.zero, this.tint = const Color(0x11FFFFFF), this.border = const Color(0x1CFFFFFF), this.blur = 0});
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color tint;
  final Color border;
  final double blur;

  @override
  Widget build(BuildContext context) {
    // The glass look comes from tint + highlight gradient + hairline border. A live backdrop blur is
    // only used when asked for (blur > 0): stacked blurs re-render every frame and were the main jank.
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border, width: 1),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.075), Colors.white.withValues(alpha: 0.025)]),
      ),
      child: child,
    );
    if (blur <= 0) return box;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: box),
    );
  }
}

class LilacGlass extends StatelessWidget {
  const LilacGlass({super.key, required this.child, this.radius = 22, this.padding = EdgeInsets.zero});
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: SK.lilac.withValues(alpha: 0.4)),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [SK.lilac.withValues(alpha: 0.26), SK.lilac.withValues(alpha: 0.10)]),
        ),
        child: child,
      );
}

/// Bottom sheet surface (heavier material) with a grabber.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(16, 10, 16, 120)});
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    // A deep frosted sheet without a live blur: smooth scrolling on any phone.
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
        border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.2))),
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xE61C1030), Color(0xF5140B22)], stops: [0, 0.25]),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(width: 36, height: 5, margin: const EdgeInsets.only(bottom: 14), decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(3)))),
        child,
      ]),
    );
  }
}

class PearlButton extends StatelessWidget {
  const PearlButton(this.label, {super.key, required this.onTap, this.height = 54});
  final String label;
  final VoidCallback? onTap;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: SK.pearl, foregroundColor: SK.ink, shape: const StadiumBorder(), textStyle: SK.t(16, w: FontWeight.w600, c: SK.ink)),
          onPressed: onTap,
          child: Text(label),
        ),
      );
}

class GlassButton extends StatelessWidget {
  const GlassButton(this.label, {super.key, required this.onTap, this.height = 52});
  final String label;
  final VoidCallback? onTap;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: SK.pearl, side: BorderSide(color: Colors.white.withValues(alpha: 0.16)), backgroundColor: Colors.white.withValues(alpha: 0.06), shape: const StadiumBorder(), textStyle: SK.t(15)),
          onPressed: onTap,
          child: Text(label),
        ),
      );
}
