import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'widgets/live_sky.dart';
import 'widgets/backdrop.dart';
import 'widgets/sky_scenes.dart';

/// Sakina v5 design tokens: aubergine night, lilac for interaction, candle for time.
class SK {
  static const bg = Color(0xFF120A1C);
  static const plum = Color(0xFF2A1740);
  static const pearl = Color(0xFFF5F1FA);
  static const ink = Color(0xFF1A0F2A);
  // «الألوان الذكية»: the interaction colour follows the sky on screen (lilac under the night, rose at
  // dawn, sand by day, coral at sunset), always light enough to read on the glass.
  static Color get lilac => SkyScene.all[Sky.scene.value].ui;
  static Color get lilacSoft => Color.lerp(lilac, Colors.white, 0.45)!;
  static Color get lilacDeep => HSLColor.fromColor(lilac).withLightness(0.6).toColor();
  static const candle = Color(0xFFFFC48A);
  static const text2 = Color(0xB8F5F1FA); // 72%
  static const text3 = Color(0x9EF5F1FA); // 62%
  static const sep = Color(0x14FFFFFF);

  static const ui = 'Plex';
  /// KFGQPC Uthman Taha Naskh: the mushaf hand, made for adhkar, duas and hadith.
  static const dhikr = 'UthmanTN';
  /// Titles in a mushaf hand (surah names, «ختمت القرآن»): KFGQPC Uthman Taha Naskh. The Qur'an
  /// text itself is always the printed Madinah page fonts (data/mushaf.dart).
  static const quran = dhikr;
  static const naskh = 'Naskh';

  /// Qur'an text style. Words are never stretched (no justify), the line height is mushaf-like.
  static TextStyle q(double size, {Color c = pearl, double h = 2.05}) =>
      TextStyle(fontFamily: quran, fontFamilyFallback: const [dhikr, naskh], fontSize: size, height: h, color: c);

  static ThemeData theme({bool still = false}) {
    final base = ThemeData(
      // pages: a short soft fade forward (light on any phone) instead of the heavy zoom; none at all
      // with «الحركة: مقفولة»
      pageTransitionsTheme: PageTransitionsTheme(builders: {
        TargetPlatform.android: still ? const _NoMotion() : const FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: still ? const _NoMotion() : const FadeForwardsPageTransitionsBuilder(),
      }),
      brightness: Brightness.dark,
      useMaterial3: true,
      fontFamily: ui,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.dark(primary: lilac, secondary: candle, surface: plum, onSurface: pearl),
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

class _NoMotion extends PageTransitionsBuilder {
  const _NoMotion();
  @override
  Duration get transitionDuration => Duration.zero;
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> a, Animation<double> b, Widget child) => child;
}

/// Bumped when an app-wide look setting changes (motion, dim layer), so the app rebuilds.
final uiTick = Sky.style;

/// iOS-style glass, one system for the whole app (see GlassSurface): [kind] clear, frosted or blur.
/// Frosted glass shows the painted sky softened behind it, at no live-blur cost, tinted by the sky.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 24, this.padding = EdgeInsets.zero, this.tint, this.border, this.blur = 0, this.kind = GlassKind.frosted});
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint; // a fixed fill instead of the sky's glass
  final Color? border; // kept for old call sites; the rim is part of the glass now
  final double blur; // unused: no live blur anywhere
  final GlassKind kind;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: Sky.scene,
        builder: (context, i, _) => GlassSurface(
          kind: kind,
          radius: radius,
          tint: SkyScene.all[i].tint,
          fixed: tint,
          // the glass repaints as the sky slides behind it (scroll, tab camera); what's on it doesn't
          // change, so it keeps its own layer and is never painted again for that
          child: RepaintBoundary(child: Padding(padding: padding, child: child)),
        ),
      );
}

/// The highlighted chip (the next adhan, a source): neutral glass (a transparent black with a lit edge)
/// so it suits every sky; its text carries the sky's colour.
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
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black.withValues(alpha: 0.30), Colors.black.withValues(alpha: 0.42)]),
        ),
        child: child,
      );
}

/// Bottom sheet surface (heavier material) with a grabber.
/// [skyEdge]: the tab sheets over the living sky. Their top fades into the sky, and the top
/// hairline takes the colour of the sun or the moon.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(16, 10, 16, 120), this.skyEdge = false});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool skyEdge;
  @override
  Widget build(BuildContext context) {
    // safe zone: the system's navigation bar (gestures or 3 buttons) never covers what's at the bottom
    final safe = padding.resolve(Directionality.maybeOf(context) ?? TextDirection.rtl).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom));
    final content = Padding(
      padding: safe,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!skyEdge) Center(child: Container(width: 36, height: 5, margin: const EdgeInsets.only(bottom: 14), decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(3)))),
        child,
      ]),
    );
    const radius = BorderRadius.vertical(top: Radius.circular(36));
    if (!skyEdge) {
      // sheets that slide up (menus, details): the deep «blur» glass over the painted sky
      return ClipRRect(
        borderRadius: radius,
        child: ValueListenableBuilder<int>(
          valueListenable: Sky.scene,
          builder: (_, i, __) => GlassSurface(kind: GlassKind.blur, radius: 0, tint: SkyScene.all[i].tint, child: RepaintBoundary(child: content)),
        ),
      );
    }
    // the tab pages: no panel any more; the content floats over the painted sky on its own glass
    // cards, with a soft veil lower down so long lists stay readable
    return Stack(children: [
      const Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00120A1C), Color(0x33120A1C), Color(0x8C120A1C)], stops: [0, 0.18, 0.6]),
            ),
          ),
        ),
      ),
      content,
    ]);
  }
}

/// The main action: a glass pill, a little brighter than the rest (no solid buttons anywhere).
class PearlButton extends StatelessWidget {
  const PearlButton(this.label, {super.key, required this.onTap, this.height = 54});
  final String label;
  final VoidCallback? onTap;
  final double height;
  @override
  Widget build(BuildContext context) => GlassPill(label: label, onTap: onTap, height: height, primary: true);
}

/// A secondary action: the same glass pill, quieter.
class GlassButton extends StatelessWidget {
  const GlassButton(this.label, {super.key, required this.onTap, this.height = 52});
  final String label;
  final VoidCallback? onTap;
  final double height;
  @override
  Widget build(BuildContext context) => GlassPill(label: label, onTap: onTap, height: height);
}

/// A glass button: the app's frosted, bevelled glass in a pill, with a light wash when it's the main one.
class GlassPill extends StatelessWidget {
  const GlassPill({super.key, required this.label, required this.onTap, this.height = 52, this.primary = false, this.icon});
  final String label;
  final VoidCallback? onTap;
  final double height;
  final bool primary;
  final Widget? icon;
  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: onTap == null ? 0.45 : 1,
        child: SizedBox(
          height: height,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: Glass(
                radius: 999,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    // the main action takes the sky's own light (adapted to read on the glass)
                    gradient: primary ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [skyAccent().withValues(alpha: 0.30), skyAccent().withValues(alpha: 0.10)]) : null,
                    border: primary ? Border.all(color: skyAccent().withValues(alpha: 0.55)) : null,
                  ),
                  child: Center(
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (icon != null) ...[icon!, const SizedBox(width: 8)],
                      Text(label, style: SK.t(primary ? 16 : 15, w: primary ? FontWeight.w600 : FontWeight.w400)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// The action colour for the sky on screen (see SkyScene.accent).
Color skyAccent() => SkyScene.all[Sky.scene.value].accent;

/// A small selected state on glass (chips, tabs): a brighter pane with a lit edge, never a solid fill.
const kGlassOn = Color(0x38FFFFFF);
const kGlassOnEdge = Color(0x73FFFFFF);
