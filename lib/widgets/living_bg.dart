import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'live_sky.dart';

/// Full-bleed painting that lives: it tilts with the phone, drifts up as content scrolls,
/// and its glow brightens as the next adhan approaches ([nearness] 0..1).
///
/// Built for 120 Hz: no full-screen blur, the painting is rasterised once (RepaintBoundary)
/// and only moved with transforms; tilt and scroll update through notifiers, never setState.
///
/// Every screen now shows the one living sky ([LiveSky]); only the welcome flow keeps its
/// paintings ([painting] true), as the brand's opening.
class LivingBackground extends StatefulWidget {
  const LivingBackground({super.key, required this.image, this.scroll, this.nearness = 0.25, this.pulse = 0, this.orbAt = 175, this.painting = false});
  final String image; // asset path (paintings only)
  final ScrollController? scroll;
  final double nearness;
  final int pulse; // bump to flash the glow (taps in tasbih/adhkar)
  final double orbAt; // where the painting's orb should sit, in px from the top (paintings only)
  final bool painting;

  @override
  State<LivingBackground> createState() => _LivingBackgroundState();
}

class _LivingBackgroundState extends State<LivingBackground> {
  ScrollOffset? _offset;

  ScrollOffset? _sync() {
    if (widget.scroll == null) {
      _offset?.dispose();
      _offset = null;
    } else if (_offset?.controller != widget.scroll) {
      _offset?.dispose();
      _offset = ScrollOffset(widget.scroll!);
    }
    return _offset;
  }

  @override
  void dispose() {
    _offset?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.painting) return _Painting(image: widget.image, scroll: widget.scroll, nearness: widget.nearness, pulse: widget.pulse, orbAt: widget.orbAt);
    return LiveSky(scroll: _sync(), nearness: widget.nearness, pulse: widget.pulse);
  }
}

class _Painting extends StatefulWidget {
  const _Painting({required this.image, this.scroll, this.nearness = 0.25, this.pulse = 0, this.orbAt = 175});
  final String image;
  final ScrollController? scroll;
  final double nearness;
  final int pulse;
  final double orbAt;

  @override
  State<_Painting> createState() => _PaintingState();
}

class _PaintingState extends State<_Painting> with SingleTickerProviderStateMixin {
  StreamSubscription<AccelerometerEvent>? _sub;
  final _tilt = ValueNotifier(Offset.zero);
  final _scroll = ValueNotifier(0.0);
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat(reverse: true);
  Offset _target = Offset.zero;

  @override
  void initState() {
    super.initState();
    _tiltOn();
    Sky.foreground.addListener(_tiltFollow);
    widget.scroll?.addListener(_onScroll);
  }

  /// The tilt sensor runs only while the app is in front: away, it's switched off (it used to keep
  /// waking the phone ~60 times a second in the background).
  void _tiltOn() {
    if (_sub != null || !Sky.foreground.value) return;
    try {
      _sub = accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen((e) {
        _target = Offset((e.x / 6).clamp(-1, 1), ((e.y - 6) / 6).clamp(-1, 1));
        final n = Offset.lerp(_tilt.value, _target, 0.18)!;
        if ((n - _tilt.value).distance > 0.004) _tilt.value = n;
      }, onError: (_) {}, cancelOnError: true);
    } catch (_) {}
  }

  void _tiltFollow() {
    if (Sky.foreground.value) {
      _tiltOn();
    } else {
      _sub?.cancel();
      _sub = null;
    }
  }

  void _onScroll() {
    final o = widget.scroll!.hasClients ? widget.scroll!.offset : 0.0;
    _scroll.value = o.clamp(0, 500);
  }

  @override
  void didUpdateWidget(covariant _Painting old) {
    super.didUpdateWidget(old);
    if (old.scroll != widget.scroll) {
      old.scroll?.removeListener(_onScroll);
      widget.scroll?.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    Sky.foreground.removeListener(_tiltFollow);
    _sub?.cancel();
    widget.scroll?.removeListener(_onScroll);
    _breath.dispose();
    _tilt.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Every painting keeps its natural proportions (no stretching) and is slid up so its sun/moon
    // lands exactly at [orbAt] on any screen size; below the painting, its dark hill fades into
    // the night colour, which is what the sheet sits on anyway.
    final paintW = size.width * 1.08;
    final paintH = paintW * 2.166;
    final frac = const {'auth': 0.28, 'profile': 0.2}[widget.image.split('/').last.split('.').first] ?? 0.66;
    final shift = math.min(0.0, widget.orbAt - paintH * frac);
    final orbY = paintH * frac + shift; // where the painting's sun actually lands
    final art = RepaintBoundary(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Colors.white, Colors.transparent], stops: [0, 0.82, 1]).createShader(r),
        child: Image.asset(
          widget.image,
          key: ValueKey(widget.image),
          width: paintW,
          height: paintH,
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          filterQuality: FilterQuality.high,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xFF2A1740)),
        ),
      ),
    );
    return Stack(children: [
      const Positioned.fill(child: ColoredBox(color: Color(0xFF120A1C))),
      Positioned(
        left: -size.width * 0.04,
        top: 0,
        width: paintW,
        height: paintH,
        child: AnimatedBuilder(
          animation: Listenable.merge([_tilt, _scroll]),
          child: art,
          builder: (_, child) {
            final t = _tilt.value, sc = _scroll.value;
            return Transform.translate(offset: Offset(t.dx * 9, shift + t.dy * 9 - sc * 0.28), child: child);
          },
        ),
      ),
      // glow that breathes, and brightens as the adhan approaches
      Positioned.fill(
        child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: Listenable.merge([_breath, _tilt, _scroll]),
          builder: (_, _) {
            final base = 0.45 + 0.45 * widget.nearness;
            final op = (base + 0.15 * _breath.value).clamp(0.0, 1.0);
            final sc = _scroll.value, t = _tilt.value;
            final k = 1 + 0.35 * widget.nearness;
            return Stack(children: [
              Positioned(
                left: size.width / 2 - 150 * k + t.dx * 20,
                top: orbY - 150 * k + t.dy * 20 - sc * 0.4,
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(widget.pulse),
                    tween: Tween(begin: widget.pulse == 0 ? 1 : 1.6, end: 1),
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOutCubic,
                    // alpha baked into the gradient (no Opacity layer, so no offscreen pass every frame)
                    builder: (_, f, _) => SizedBox(
                      width: 300 * k,
                      height: 300 * k,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(colors: [const Color(0xFFFFC48A).withValues(alpha: (0.30 * op * f).clamp(0.0, 1.0)), const Color(0x00FFC48A)], stops: const [0, 0.62]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ]);
          },
        ),
        ),
      ),
      // deepen as you scroll, in place of the old (expensive) live blur
      Positioned.fill(
        child: ValueListenableBuilder<double>(
          valueListenable: _scroll,
          builder: (_, sc, _) => IgnorePointer(child: ColoredBox(color: Color.fromRGBO(18, 10, 28, (sc / 500 * 0.55).clamp(0, 0.55)))),
        ),
      ),
      const Positioned.fill(
        child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment(0, -0.6), colors: [Color(0x8C120A1C), Color(0x00120A1C)])),
        ),
        ),
      ),
    ]);
  }
}
