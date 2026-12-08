import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../data/prayer.dart';
import '../data/settings.dart';
import 'backdrop.dart';
import 'sky_scenes.dart';

/// «سما سكينة»: one living sky for the whole app, drawn from the city's real prayer times.
/// Fajr glows behind the dome hill, the sun rises from behind it, sits high and warm at Dhuhr,
/// sets red at Maghrib, and after Isha there is a crescent, stars and thin clouds.
///
/// It is painted in layers that only repaint once a minute (sky, far hills, near dome, grain);
/// the gentle life (drifting clouds, twinkling stars, the breathing glow) is one light painter.
/// Moving between tabs only moves the camera: every layer slides by its own depth.
class Sky {
  /// Camera position in tabs (0 = Today … 4 = More), animated by the home shell.
  static final camera = ValueNotifier<double>(0);

  /// The clock the sky reads (tests and previews can pin it).
  static DateTime Function() now = DateTime.now;

  /// The current look, refreshed every minute by any live sky on screen.
  static final look = ValueNotifier<SkyLook>(SkyLook.at(DateTime.now()));

  /// False while the app is in the background (set from the app's lifecycle).
  static final foreground = ValueNotifier<bool>(true);

  /// Which scene is on screen (SkyScene.all); follows the time of day unless the owner picked one.
  static final scene = ValueNotifier<int>(SkyScene.current());

  /// Bumped when a look setting changes (motion, «تعتيم الخلفية»), so the sky and the app redraw.
  static final style = ValueNotifier<int>(0);

  /// The main page on screen (0 Today … 4 More): each has its own painting from the family.
  static int page = 0;

  /// Moving to another main page shows that page's painting.
  static void showPage(int p) {
    page = p;
    scene.value = SkyScene.current(now());
  }

  /// The sky button: the next family (or back to «تلقائي» after the last one).
  static void next() {
    final s = Settings.I;
    s.skyScene = (s.skyScene + 1) % (SkyScene.families.length + 2); // … the 4 families, «سمايا», back to «تلقائي»
    s.save();
    scene.value = SkyScene.current(now());
  }

  /// Where the horizon sits, as a share of the screen height. Every tab sheet starts below it.
  static const horizon = 0.165;

  // Per-tab camera travel, as a share of the screen width (the far layers move less).
  static const skyTravel = 0.02, farTravel = 0.045, nearTravel = 0.075;
}

/// Colours and the orb for one moment of the day.
class SkyLook {
  const SkyLook({required this.top, required this.mid, required this.hor, required this.orb, required this.glow, required this.sun, required this.x, required this.el, required this.minute});
  final Color top, mid, hor, orb;
  final double glow; // 0..1, how much the orb lights the sky
  final bool sun; // false: the crescent
  final double x; // 0..1 across the screen
  final double el; // elevation: 0 at the horizon, 1 at its highest, negative below the hill
  final double minute; // minutes since midnight (drives the cloud drift)

  static Color _c(int v) => Color(0xFF000000 | v);

  /// The palette always stays inside the brand: aubergine on top, the warmth lives at the horizon.
  static SkyLook at(DateTime t) {
    final day = PrayerEngine.forDate(t).times;
    double mm(Prayer p) {
      final d = day[p]!;
      return d.hour * 60 + d.minute + d.second / 60;
    }

    final fajr = mm(Prayer.fajr), sunrise = mm(Prayer.sunrise), dhuhr = mm(Prayer.dhuhr), asr = mm(Prayer.asr), maghrib = mm(Prayer.maghrib), isha = mm(Prayer.isha);
    final m = t.hour * 60 + t.minute + t.second / 60;
    // [minute, top, mid, horizon, orb, glow]
    final k = <(double, int, int, int, int, double)>[
      (0, 0x170e36, 0x2a1858, 0x4a2c7e, 0xece6ff, 0.12),
      (fajr - 30, 0x180e38, 0x2c1a5c, 0x512f84, 0xece6ff, 0.12),
      (fajr, 0x120a26, 0x2e1848, 0x86407a, 0xffa0b8, 0.60),
      (sunrise, 0x170e30, 0x3d2160, 0xc95f7c, 0xffb08a, 0.85),
      (sunrise + 70, 0x1b1236, 0x45296a, 0xb0668a, 0xffc896, 0.78),
      (dhuhr, 0x1c1236, 0x472d6c, 0xa06a8e, 0xffd9a8, 0.78),
      (asr, 0x1d1236, 0x4a2a6c, 0xb96f84, 0xffcf98, 0.80),
      (maghrib - 20, 0x1b0f32, 0x45205e, 0xd24f69, 0xff6e5e, 0.95),
      (maghrib + 8, 0x150b29, 0x2f1847, 0x7d2d5b, 0xff5c66, 0.55),
      (isha, 0x160d33, 0x2a1755, 0x4b2b7a, 0xece6ff, 0.20),
      (1440, 0x170e36, 0x2a1858, 0x4a2c7e, 0xece6ff, 0.12),
    ];
    // keep the keyframes in order even with odd times (high latitudes, manual offsets)
    for (var i = 1; i < k.length; i++) {
      if (k[i].$1 <= k[i - 1].$1) k[i] = (k[i - 1].$1 + 0.5, k[i].$2, k[i].$3, k[i].$4, k[i].$5, k[i].$6);
    }
    var i = 0;
    while (i < k.length - 2 && k[i + 1].$1 <= m) {
      i++;
    }
    final a = k[i], b = k[i + 1];
    final u = ((m - a.$1) / (b.$1 - a.$1)).clamp(0.0, 1.0);
    final e = u * u * (3 - 2 * u);
    Color mix(int x, int y) => Color.lerp(_c(x), _c(y), e)!;

    // the orb: the sun from just before Fajr to just after Maghrib, then the crescent
    bool sun;
    double x, el;
    if (m >= fajr - 30 && m <= maghrib + 25) {
      sun = true;
      final v = (m - sunrise) / (maghrib - sunrise);
      x = 0.64 + (0.36 - 0.64) * v.clamp(-0.1, 1.1);
      // between sunrise and maghrib the sun never drops behind the hill (it used to hide most of the day)
      el = v < 0 ? -0.2 + (m - fajr + 30) / (sunrise - fajr + 30) * 0.2 : (v > 1 ? -(v - 1) * 1.4 : 0.45 + 0.55 * math.sin(math.pi * v));
    } else {
      sun = false;
      final nm = (m < fajr ? m + 1440 : m) - isha;
      final v = nm / ((fajr + 1440) - isha);
      x = 0.68 + (0.32 - 0.68) * v.clamp(0.0, 1.0);
      el = 0.35 + 0.45 * math.sin(math.pi * v.clamp(0.0, 1.0));
    }
    return SkyLook(top: mix(a.$2, b.$2), mid: mix(a.$3, b.$3), hor: mix(a.$4, b.$4), orb: mix(a.$5, b.$5), glow: math.max(0.22, a.$6 + (b.$6 - a.$6) * e), sun: sun, x: x, el: el, minute: m);
  }

  /// The colour the sheet's top hairline takes (the orb's light, softened).
  Color get rim => Color.lerp(orb, Colors.white, 0.2)!.withValues(alpha: (0.55 * glow + 0.12).clamp(0.0, 1.0));
}

const _night = Color(0xFF120A1C);

/// The full-bleed living sky. [scroll] lifts it as the content scrolls; [nearness] (0..1) brightens
/// the glow as the adhan approaches; bumping [pulse] flashes it (taps in tasbih and adhkar).
class LiveSky extends StatefulWidget {
  const LiveSky({super.key, this.scroll, this.nearness = 0.25, this.pulse = 0, this.animate = false});
  final ValueListenable<double>? scroll;

  /// Only the main screen moves (to spare the battery); everywhere else the sky is a still picture.
  final bool animate;
  final double nearness;
  final int pulse;
  @override
  State<LiveSky> createState() => _LiveSkyState();
}

class _LiveSkyState extends State<LiveSky> with TickerProviderStateMixin {
  StreamSubscription<AccelerometerEvent>? _sub;
  final _tilt = ValueNotifier(Offset.zero);
  final _time = ValueNotifier(0.0); // seconds, drives the gentle motion
  // The motion is slow (twinkle, drift), so 30 updates a second look the same as 120 and leave the
  // GPU free for scrolling and taps on top of the sky.
  // Motion follows the screen (60/90/120 Hz): a throttled sky read as «30 fps» on phones. «خفيفة» still
  // eases it to 30 for weak phones. (The painted skies don't move at all, so this rarely runs.)
  late final Ticker _ticker = createTicker((d) {
    final t = d.inMicroseconds / 1e6;
    if (Settings.I.motion == 0 || t - _time.value >= 1 / 30 || t < _time.value) _time.value = t;
  });

  // A phone that can't keep up gets the lighter sky by itself (once, remembered).
  final _frames = <int>[];
  bool _measuring = false;
  // removing a callback that was never added (debug builds, or already removed) asserts and stops dispose
  void _stopMeasuring() {
    if (_measuring) SchedulerBinding.instance.removeTimingsCallback(_measure);
    _measuring = false;
  }

  void _measure(List<FrameTiming> ts) {
    for (final f in ts) {
      _frames.add(f.totalSpan.inMicroseconds);
    }
    if (_frames.length < 90) return;
    _stopMeasuring();
    Sky.camera.removeListener(_run);
    Sky.foreground.removeListener(_run);
    _frames.sort();
    final p75 = _frames[(_frames.length * 0.75).floor()];
    if (p75 > 22000 && !Settings.I.slowPhone) {
      Settings.I.slowPhone = true;
      Settings.I.save();
    }
  }
  late final AnimationController _flash = AnimationController(vsync: this, duration: const Duration(milliseconds: 600), value: 1);
  Timer? _minute;
  Offset _target = Offset.zero;

  @override
  void initState() {
    super.initState();
    _refresh();
    Sky.camera.addListener(_run);
    Sky.foreground.addListener(_run);
    if (Settings.I.skyMotion < 0 && !Settings.I.slowPhone && !kDebugMode) {
      SchedulerBinding.instance.addTimingsCallback(_measure);
      _measuring = true;
    }
    _tiltOn();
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

  void _refresh() {
    Sky.look.value = SkyLook.at(Sky.now());
    Sky.scene.value = SkyScene.current(Sky.now());
    final n = DateTime.now();
    _minute?.cancel();
    _minute = Timer(Duration(seconds: 60 - n.second, milliseconds: -n.millisecond + 50), () {
      if (mounted) _refresh();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // the gentle motion stops when the system asks for reduced motion
    _still = (MediaQuery.maybeDisableAnimationsOf(context) ?? false) || Settings.I.motion == 2;
    _run();
  }

  bool _still = false;

  /// The sky moves only on the main screen (Today, camera at the first tab) and while the app is in
  /// front; leaving it freezes the last frame, so the other tabs and screens cost nothing.
  void _run() {
    _tiltFollow();
    // the paintings are still pictures: the sky only ticks for a code-drawn scene (none at the moment)
    final go = widget.animate && !_still && Sky.foreground.value && SkyScene.backdrop(Sky.scene.value) == null;
    if (go && !_ticker.isActive) _ticker.start();
    if (!go && _ticker.isActive) _ticker.stop();
  }

  @override
  void didUpdateWidget(covariant LiveSky old) {
    super.didUpdateWidget(old);
    _run();
    if (old.pulse != widget.pulse && widget.pulse != 0) _flash.forward(from: 0);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _minute?.cancel();
    _stopMeasuring();
    _ticker.dispose();
    _flash.dispose();
    _tilt.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width, h = size.height;
    final margin = EdgeInsets.symmetric(horizontal: w * 0.14, vertical: 40);
    final scroll = widget.scroll ?? const AlwaysStoppedAnimation(0.0);

    // one layer: painted once per look, slid by camera × depth, tilt and scroll
    Widget layer(CustomPainter p, double travel, double tiltPx) {
      return AnimatedBuilder(
        animation: Listenable.merge([Sky.camera, _tilt, scroll]),
        child: RepaintBoundary(child: CustomPaint(painter: p, size: Size(w + margin.horizontal, h + margin.vertical))),
        builder: (_, child) {
          final t = _tilt.value, sc = scroll.value.clamp(0.0, 500.0);
          return Transform.translate(offset: Offset(Sky.camera.value * travel * w + t.dx * tiltPx, t.dy * tiltPx - sc * 0.28), child: child);
        },
      );
    }

    return ListenableBuilder(
      listenable: Sky.style,
      builder: (_, _) => ValueListenableBuilder<int>(
      valueListenable: Sky.scene,
      builder: (_, scene, _) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 900),
        switchInCurve: Curves.easeOut,
        child: KeyedSubtree(key: ValueKey(scene), child: SkyScene.backdrop(scene) == null && scene == 1 ? _original(context, w, h, margin, scroll, layer) : _scene(context, scene, w, h, scroll)),
      ),
    ),
    );
  }

  /// One of the ten scenes: a still back layer and a light moving one, then the shared grain.
  Widget _scene(BuildContext context, int i, double w, double h, ValueListenable<double> scroll) {
    final sc = SkyScene.all[i];
    final bd = SkyScene.backdrop(i);
    // the portrait painting covers the whole screen (top-aligned); the glass samples its soft copy
    Backdrop.screen = Size(w, h);
    Backdrop.load(i);
    final pr = Backdrop.rect(Size(w, h), i);
    final crestY = pr.top + (sc.crest ?? 0.42) * pr.height;
    final g = SceneGeo(w, h, 0, crestY / h, imgTop: pr.top, imgH: pr.height, imgLeft: pr.left, imgW: pr.width);
    final cache = (pr.width * MediaQuery.devicePixelRatioOf(context)).round().clamp(360, 1080);
    // just the painting, as Codex made it: nothing drawn over it (and nothing moving, so no battery cost)
    final layers = bd == null
        ? [
            Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: SceneBackPainter(sc, g)))),
            Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: SceneLifePainter(sc, g, _time)))),
          ]
        : [
            Positioned.fromRect(rect: pr, child: RepaintBoundary(child: Image.asset(bd, fit: BoxFit.fill, cacheWidth: cache, filterQuality: FilterQuality.medium, gaplessPlayback: true))),
          ];
    return Stack(clipBehavior: Clip.hardEdge, children: [
      Positioned.fill(child: ColoredBox(color: bd == null ? _night : const Color(0xFF120A1C))),
      // the sky stays put while content scrolls over it (the glass reads what's behind it)
      ...layers,
      // «تعتيم الخلفية»: a dark veil with a little grain, over the painting and under all the glass
      if (Settings.I.dim > 0)
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF0A0612).withValues(alpha: Settings.I.dim),
                image: DecorationImage(image: const AssetImage('assets/sky/grain.png'), repeat: ImageRepeat.repeat, scale: 2, opacity: (Settings.I.dim * 0.22).clamp(0, 0.12)),
              ),
            ),
          ),
        ),
      ..._overlays(scroll),
    ]);
  }

  List<Widget> _overlays(ValueListenable<double> scroll) => [
        Positioned.fill(
          child: ValueListenableBuilder<double>(
            valueListenable: scroll,
            builder: (_, sc, _) => IgnorePointer(child: ColoredBox(color: Color.fromRGBO(18, 10, 28, (sc / 500 * 0.35).clamp(0, 0.35)))),
          ),
        ),
        const Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment(0, -0.68), colors: [Color(0x80120A1C), Color(0x00120A1C)]))),
          ),
        ),
      ];

  /// «سما سكينة»: the original layered sky that follows the sun and the moon through the day.
  Widget _original(BuildContext context, double w, double h, EdgeInsets margin, ValueListenable<double> scroll, Widget Function(CustomPainter, double, double) layer) {
    return ValueListenableBuilder<SkyLook>(
      valueListenable: Sky.look,
      builder: (_, look, _) {
        final glow = (look.glow * (0.85 + 0.3 * widget.nearness)).clamp(0.0, 1.0);
        final geo = _Geo(w, h, margin.left, margin.top, MediaQuery.paddingOf(context).top);
        return Stack(clipBehavior: Clip.hardEdge, children: [
          const Positioned.fill(child: ColoredBox(color: _night)),
          Positioned(left: -margin.left, top: -margin.top, child: layer(_SkyPainter(look, glow, geo), Sky.skyTravel, 5)),
          Positioned(
            left: -margin.left,
            top: -margin.top,
            child: AnimatedBuilder(
              animation: Listenable.merge([Sky.camera, _tilt, scroll]),
              child: RepaintBoundary(child: CustomPaint(painter: _LifePainter(look, glow, geo, _time, _flash), size: Size(w + margin.horizontal, h + margin.vertical))),
              builder: (_, child) {
                final t = _tilt.value, sc = scroll.value.clamp(0.0, 500.0);
                return Transform.translate(offset: Offset(Sky.camera.value * Sky.skyTravel * w + t.dx * 5, t.dy * 5 - sc * 0.28), child: child);
              },
            ),
          ),
          Positioned(left: -margin.left, top: -margin.top, child: layer(_FarPainter(look, geo), Sky.farTravel, 8)),
          Positioned(left: -margin.left, top: -margin.top, child: layer(_NearPainter(look, glow, geo), Sky.nearTravel, 11)),
          ..._overlays(scroll),
        ]);
      },
    );
  }
}

/// Screen geometry shared by the layers (in the layer's own coordinates, which include the margin).
class _Geo {
  _Geo(this.w, this.h, this.mx, this.my, [this.top = 0]);
  final double w, h, mx, my;
  final double top; // the status bar: the sky starts under it, like the sheets do
  double get horizon => my + top + h * Sky.horizon;
  // the crescent climbs a little higher than the sun so the hill never covers it
  Offset orb(SkyLook l) => Offset(mx + l.x * w, horizon - l.el * h * (l.sun ? 0.072 : 0.088));
  double get sunR => w * 0.115;
  double get moonR => w * 0.062;
  @override
  bool operator ==(Object o) => o is _Geo && o.w == w && o.h == h && o.mx == mx && o.my == my && o.top == top;
  @override
  int get hashCode => Object.hash(w, h, mx, my, top);
}

Color _a(Color c, double a) => c.withValues(alpha: a.clamp(0.0, 1.0));

/// Sky gradient, horizon haze, still stars, the orb's bloom and the sun or the crescent.
class _SkyPainter extends CustomPainter {
  _SkyPainter(this.l, this.glow, this.g);
  final SkyLook l;
  final double glow;
  final _Geo g;

  @override
  void paint(Canvas c, Size size) {
    final full = Offset.zero & size;
    final hz = g.horizon;
    c.drawRect(full, Paint()..shader = ui.Gradient.linear(Offset(0, g.my), Offset(0, hz * 1.1), [l.top, l.mid, l.hor], [0, 0.6, 1]));
    // still stars (the brightest ones twinkle on the life layer)
    final night = (1 - glow * 3.4).clamp(0.0, 1.0);
    final o = g.orb(l);
    if (night > 0.02) {
      for (final s in _stars(g)) {
        if (s.tier > 1) continue;
        c.drawCircle(s.p, s.r, Paint()..color = s.color.withValues(alpha: _starAlpha(s, night, l, o, 0, g)));
      }
    }
    // the orb's light over the whole sky, then a warm haze along the horizon
    c.drawRect(full, Paint()..shader = ui.Gradient.radial(o, g.w, [_a(l.orb, 0.5 * glow), _a(l.orb, 0.16 * glow), _a(l.orb, 0)], [0, 0.3, 1]));
    final hazeTop = hz - g.h * 0.12;
    c.drawRect(Rect.fromLTRB(0, hazeTop, size.width, hz + g.h * 0.02), Paint()..shader = ui.Gradient.linear(Offset(0, hazeTop), Offset(0, hz + g.h * 0.02), [_a(l.hor, 0), _a(Color.lerp(l.hor, l.orb, 0.35)!, 0.45 * glow + 0.1)]));
    if (l.sun) {
      final r = g.sunR;
      c.drawCircle(o, r * 2.6, Paint()..shader = ui.Gradient.radial(o, r * 2.6, [_a(l.orb, 0.42), _a(l.orb, 0.12), _a(l.orb, 0)], [0, 0.45, 1]));
      c.drawCircle(o, r, Paint()..shader = ui.Gradient.radial(o, r, [Color.lerp(l.orb, const Color(0xFFFFFAF0), 0.35)!, _a(l.orb, 0.98), _a(l.orb, 0.88), _a(l.orb, 0)], [0, 0.62, 0.88, 1]));
    } else {
      _crescent(c, o, g.moonR);
    }
  }

  /// A true crescent: the lit limb (half a circle) closed by the terminator (half an ellipse),
  /// tilted toward the sun below the horizon, with a faint earthshine and a calm halo.
  static void _crescent(Canvas c, Offset o, double r) {
    c.drawCircle(o, r * 5, Paint()..shader = ui.Gradient.radial(o, r * 5, [const Color(0x33E8E0FF), const Color(0x33E8E0FF), const Color(0x00E8E0FF)], [0, 0.12, 1]));
    c.drawCircle(o, r, Paint()..color = const Color(0x12CFC6F2)); // earthshine
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(0.55); // lit side toward the lower right
    final path = Path()
      ..moveTo(0, -r)
      ..arcTo(Rect.fromCircle(center: Offset.zero, radius: r), -math.pi / 2, math.pi, false)
      ..arcTo(Rect.fromLTRB(-r * 0.42, -r, r * 0.42, r), math.pi / 2, -math.pi, false)
      ..close();
    c.drawPath(path, Paint()
      ..shader = ui.Gradient.radial(Offset(r * 0.6, 0), r * 1.2, [const Color(0xFFFFFAF0), const Color(0xFFE6DEFA)])
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.025));
    c.restore();
  }

  @override
  bool shouldRepaint(_SkyPainter o) => o.l != l || o.glow != glow || o.g != g;
}

class _Star {
  _Star(this.p, this.r, this.tier, this.color, this.base, this.phase, this.speed);
  final Offset p;
  final double r, base, phase, speed;
  final int tier;
  final Color color;
}

final _starCache = <_Geo, List<_Star>>{};
List<_Star> _stars(_Geo g) => _starCache.putIfAbsent(g, () {
      if (_starCache.length > 6) _starCache.clear();
      final rnd = math.Random(11), k = g.w / 400, out = <_Star>[];
      final hz = g.top + g.h * Sky.horizon;
      for (var i = 0; i < 230; i++) {
        final x = g.mx + rnd.nextDouble() * g.w * 1.3 - g.w * 0.15;
        final y = g.my + math.pow(rnd.nextDouble(), 1.5) * hz * 0.92;
        final z = rnd.nextDouble(), hue = rnd.nextDouble(), ph = rnd.nextDouble() * 6.28;
        final tier = z > 0.975 ? 3 : (z > 0.86 ? 2 : 1);
        final col = hue < 0.25 ? const Color(0xFFFFEEDC) : (hue > 0.8 ? const Color(0xFFD6CEFF) : const Color(0xFFF4F0FF));
        final base = tier == 3 ? 1.0 : (tier == 2 ? 0.85 : 0.45 + rnd.nextDouble() * 0.35);
        out.add(_Star(Offset(x, y), (tier == 3 ? 1.6 : (tier == 2 ? 1.05 : 0.62)) * k, tier, col, base, ph, 1.2 + z * 2));
      }
      return out;
    });

double _starAlpha(_Star s, double night, SkyLook l, Offset orb, double t, _Geo g) {
  final hz = g.top + g.h * Sky.horizon;
  var a = s.base * night * (1 - math.pow((s.p.dy - g.my) / hz, 2) * 0.75);
  if (!l.sun) a *= ((s.p - orb).distance / g.w / 0.22).clamp(0.15, 1.0); // the moon's glare hides the faint ones
  if (s.tier > 1) a *= 1 - 0.35 * (0.5 + 0.5 * math.sin(t * s.speed + s.phase));
  return a.clamp(0.0, 1.0);
}

/// The gentle life: twinkling bright stars, thin clouds drifting past, the orb's glow breathing.
class _LifePainter extends CustomPainter {
  _LifePainter(this.l, this.glow, this.g, this.time, this.flash) : super(repaint: Listenable.merge([time, flash]));
  final SkyLook l;
  final double glow;
  final _Geo g;
  final ValueNotifier<double> time;
  final Animation<double> flash;

  static final _sprites = <String, ui.Image>{};

  /// Soft cloud shapes, made once per screen width: blurred ellipses in white, tinted when drawn.
  static ui.Image _sprite(int i, double w) {
    final key = '$i:${w.round()}';
    return _sprites.putIfAbsent(key, () {
      final rnd = math.Random(101 + i * 7);
      final sw = w * (0.55 + rnd.nextDouble() * 0.45), sh = w * 0.16;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      final n = 7 + rnd.nextInt(5);
      for (var j = 0; j < n; j++) {
        final u = (j + 0.5) / n;
        final cx = sw * (0.12 + u * 0.76) + (rnd.nextDouble() - 0.5) * sw * 0.08;
        final ry = sh * (0.08 + rnd.nextDouble() * 0.12) * math.sin(math.pi * u) + sh * 0.04;
        final rx = sw * (0.1 + rnd.nextDouble() * 0.1);
        final cy = sh * 0.55 + (rnd.nextDouble() - 0.5) * sh * 0.15;
        c.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2), Paint()
          ..color = Colors.white.withValues(alpha: 0.35 + rnd.nextDouble() * 0.4)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.012));
      }
      return rec.endRecording().toImageSync(sw.ceil(), sh.ceil());
    });
  }

  // x, height band (0 top .. 1 horizon), alpha
  static const _clouds = [(0.18, 0.22, 0.9), (0.62, 0.30, 0.75), (0.05, 0.47, 0.65), (0.78, 0.55, 0.55), (0.35, 0.68, 0.7), (0.9, 0.78, 0.45)];

  @override
  void paint(Canvas c, Size size) {
    final t = time.value;
    final o = g.orb(l);
    final f = flash.value;
    // breathing bloom (8 s), flashes on taps
    final breath = 1 + 0.08 * math.sin(t * 0.785) + (1 - Curves.easeOutCubic.transform(f)) * 0.6 * (f < 1 ? 1 : 0);
    final k = glow * breath;
    c.drawCircle(o, g.w * 0.75, Paint()..shader = ui.Gradient.radial(o, g.w * 0.75, [_a(l.orb, 0.16 * k), _a(l.orb, 0)]));
    // twinkling stars
    final night = (1 - glow * 3.4).clamp(0.0, 1.0);
    if (night > 0.02) {
      for (final s in _stars(g)) {
        if (s.tier == 1) continue;
        final a = _starAlpha(s, night, l, o, t, g);
        if (s.tier == 3) c.drawCircle(s.p, s.r * 6, Paint()..shader = ui.Gradient.radial(s.p, s.r * 6, [s.color.withValues(alpha: a * 0.35), s.color.withValues(alpha: 0)]));
        c.drawCircle(s.p, s.r, Paint()..color = s.color.withValues(alpha: a));
      }
    }
    // a shooting star now and then, only at night
    if (night > 0.3) {
      const period = 11.0, life = 0.9;
      final cycle = (t / period).floor();
      final age = t - cycle * period;
      if (age < life) {
        final r = math.Random(cycle * 7919 + 3);
        final p = Curves.easeOutCubic.transform(age / life);
        final start = Offset(g.mx + g.w * (0.35 + r.nextDouble() * 0.6), g.my + g.top + g.h * Sky.horizon * (0.1 + r.nextDouble() * 0.35));
        final dir = Offset(-math.cos(0.42), math.sin(0.42));
        final head = start + dir * (g.w * 0.45 * p);
        final tail = head - dir * (g.w * 0.16 * (1 - p * 0.4));
        final fade = (age < life * 0.75 ? 1.0 : (life - age) / (life * 0.25)) * night;
        c.drawLine(tail, head, Paint()
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(tail, head, [const Color(0x00FFFFFF), Color.fromRGBO(255, 248, 235, 0.9 * fade)]));
        c.drawCircle(head, 3.2, Paint()..shader = ui.Gradient.radial(head, 3.2, [Color.fromRGBO(255, 250, 240, 0.9 * fade), const Color(0x00FFFFFF)]));
      }
    }
    // thin clouds: silver by the moon, lit with the sun's colour by day, brighter near the orb
    final lit = Color.lerp(l.orb, l.hor, 0.35)!, shade = Color.lerp(l.mid, _night, 0.25)!;
    final vis = 0.55 + 0.45 * glow;
    final hz = g.top + g.h * Sky.horizon;
    for (var i = 0; i < _clouds.length; i++) {
      final (x0, yb, al) = _clouds[i];
      final sp = _sprite(i, g.w);
      final drift = ((l.minute / 1440) * 0.25 + t * 0.004) * g.w * (0.6 + i * 0.12);
      final x = g.mx + ((x0 * g.w * 1.6 + drift) % (g.w * 1.6)) - g.w * 0.3;
      final y = g.my + hz * (0.12 + yb * 0.78) - sp.height / 2;
      final center = Offset(x + sp.width / 2, y + sp.height / 2);
      final near = (1 - (center - o).distance / (g.w * 0.9)).clamp(0.0, 1.0);
      final alpha = (al * vis * (0.45 + 0.55 * near)).clamp(0.0, 1.0);
      final body = Color.lerp(shade, lit, 0.35 + 0.65 * near)!;
      c.drawImage(sp, Offset(x, y), Paint()..colorFilter = ColorFilter.mode(body.withValues(alpha: alpha), BlendMode.srcIn));
      // a brighter lip on the side facing the light
      final dir = (o - center);
      final d = dir.distance == 0 ? Offset.zero : dir / dir.distance;
      c.drawImage(sp, Offset(x, y) + d * 2.2, Paint()..colorFilter = ColorFilter.mode(lit.withValues(alpha: alpha * 0.35 * near), BlendMode.srcIn));
    }
  }

  @override
  bool shouldRepaint(_LifePainter o) => o.l != l || o.glow != glow || o.g != g;
}

/// Two calm distant domes, lighter than the near hill (air between them).
class _FarPainter extends CustomPainter {
  _FarPainter(this.l, this.g);
  final SkyLook l;
  final _Geo g;
  @override
  void paint(Canvas c, Size size) {
    final far = Color.lerp(Color.lerp(l.mid, l.hor, 0.45)!, _night, 0.35)!;
    final p = Paint()
      ..color = far
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, g.w * 0.004);
    final hz = g.horizon;
    for (final (cx, top) in const [(-0.35, 0.025), (1.25, 0.02), (2.6, 0.03), (-1.7, 0.03)]) {
      c.drawOval(Rect.fromCenter(center: Offset(g.mx + cx * g.w, hz + g.h * 0.2), width: g.w * 2, height: (g.h * 0.2 + top * g.h) * 2), p);
    }
    c.drawRect(Rect.fromLTRB(0, hz + g.h * 0.2, size.width, size.height), Paint()..color = far);
  }

  @override
  bool shouldRepaint(_FarPainter o) => o.l != l || o.g != g;
}

/// The signature dome hill, with a soft edge and a rim of light on the side facing the orb.
class _NearPainter extends CustomPainter {
  _NearPainter(this.l, this.glow, this.g);
  final SkyLook l;
  final double glow;
  final _Geo g;
  @override
  void paint(Canvas c, Size size) {
    final hz = g.horizon;
    final cx = g.mx + g.w * 0.5, cy = hz + g.h * 0.25, rx = g.w, ry = g.h * 0.29;
    final crest = Color.lerp(Color.lerp(l.mid, _night, 0.5)!, l.orb, 0.06 * glow)!;
    final body = Paint()
      ..shader = ui.Gradient.linear(Offset(0, cy - ry), Offset(0, g.my + g.h), [crest, Color.lerp(l.mid, _night, 0.75)!, _night], [0, 0.3, 1])
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, g.w * 0.0025);
    for (final dx in const [0.0, -2.05, 2.05]) {
      final r = Rect.fromCenter(center: Offset(cx + dx * g.w, cy + (dx == 0 ? 0 : g.h * 0.02)), width: rx * 2, height: ry * 2);
      c.drawOval(r, body);
      c.drawRect(Rect.fromLTRB(r.left, r.center.dy, r.right, size.height), Paint()..shader = body.shader);
    }
    // rim light facing the orb
    final o = g.orb(l);
    c.drawArc(Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2), math.pi * 1.08, math.pi * 0.84, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = g.w * 0.007
      ..blendMode = BlendMode.screen
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, g.w * 0.003)
      ..shader = ui.Gradient.radial(o, g.w * 0.75, [_a(l.orb, 0.55 * glow), _a(l.orb, 0)]));
  }

  @override
  bool shouldRepaint(_NearPainter o) => o.l != l || o.glow != glow || o.g != g;
}

/// For screens that only have a ScrollController: exposes its offset as a listenable number.
class ScrollOffset extends ValueNotifier<double> {
  ScrollOffset(this.controller) : super(0) {
    controller.addListener(_on);
  }
  final ScrollController controller;
  void _on() => value = controller.hasClients ? controller.offset : 0;
  @override
  void dispose() {
    controller.removeListener(_on);
    super.dispose();
  }
}
