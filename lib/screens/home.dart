import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../theme.dart';
import '../widgets/ico.dart';
import '../widgets/backdrop.dart';
import '../widgets/live_sky.dart';
import '../widgets/sky_scenes.dart';
import '../widgets/living_bg.dart';
import 'hisn.dart';
import 'more.dart';
import 'qibla.dart';
import 'quran_screens.dart';
import 'today.dart';
import 'tour.dart';
import 'whats_new.dart';

/// Five tabs under a floating liquid-glass bar with a sliding lens.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initial = 0});
  final int initial;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with TickerProviderStateMixin {
  late int tab = widget.initial;
  // one sky for every tab: switching only moves the camera (700 ms, eased in and out)
  late final AnimationController _cam = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..addListener(_moveCam);
  late double _camFrom = widget.initial.toDouble(), _camTo = widget.initial.toDouble();
  final _scroll = ValueNotifier(0.0);
  // Tabs you've opened stay built (hidden, frozen), so coming back is instant and keeps your place.
  // The Qibla is the exception: its compass is let go the moment you leave it.
  late final _seen = <int>{widget.initial};
  int? _prev; // the tab fading out
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), value: 1)
    ..addStatusListener((st) {
      if (st == AnimationStatus.completed && mounted) setState(() => _prev = null);
    });
  static const _qibla = 3;

  static bool _greeted = false;

  void _retint() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    Sky.camera.value = widget.initial.toDouble();
    Sky.page = widget.initial;
    Sky.scene.value = SkyScene.current();
    Sky.scene.addListener(_retint); // the tab bar takes the new sky's colour
    // once per launch: what's new after an update, or a newer version on GitHub
    if (!_greeted) _showWelcomeWhenHome();
  }

  Future<void> _showWelcomeWhenHome() async {
    // A launch from a prayer notification can push an action page over Home.
    // Let that page finish before showing the release cards.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    while (mounted && !_greeted && ModalRoute.of(context)?.isCurrent == false) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (!mounted || _greeted) return;
    _greeted = true;
    final openedShortcut = await greetUpdates(context, go);
    if (mounted && !openedShortcut && !Settings.I.tourSeen) await TourScreen.showOnce(context);
  }

  void _moveCam() => Sky.camera.value = _camFrom + (_camTo - _camFrom) * Curves.easeInOutCubic.transform(_cam.value);

  @override
  void dispose() {
    Sky.scene.removeListener(_retint);
    _cam.dispose();
    _fade.dispose();
    _scroll.dispose();
    super.dispose();
  }

  static const tabs = [('today', 'اليوم'), ('quran', 'القرآن'), ('shield', 'الأذكار'), ('qibla', 'القبلة'), ('grid', 'المزيد')];

  void go(int i) {
    HapticFeedback.selectionClick();
    if (i == tab) return;
    _camFrom = Sky.camera.value;
    _camTo = i.toDouble();
    _cam.forward(from: 0);
    // a page opened before tells the sky its own place as it comes back (see [TabPage])
    if (!_seen.contains(i)) _scroll.value = 0;
    setState(() {
      _prev = tab;
      tab = i;
      _seen.add(i);
    });
    _fade.forward(from: 0);
    Sky.showPage(i); // this page's painting from the family
    // the first visit to the Qur'an: offer the whole mushaf once, so it opens anywhere without internet
    if (i == 1 && !Settings.I.mushafOffered) {
      Settings.I.mushafOffered = true;
      Settings.I.save();
      Future.delayed(const Duration(milliseconds: 650), () {
        if (mounted && tab == 1) offerMushaf(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [TodayTab(onGo: go), const QuranTab(), const HisnTab(), const QiblaTab(), const MoreTab()];
    final bottom = MediaQuery.paddingOf(context).bottom;
    // «رجوع» on another tab comes home to Today first; from Today it leaves the app
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && tab != 0) go(0);
      },
      child: Scaffold(
        extendBody: true,
        body: Stack(
          children: [
            Positioned.fill(
              child: ValueListenableBuilder<int>(
                valueListenable: SkyHost.nearness,
                builder: (_, n, _) => LiveSky(scroll: _scroll, nearness: n / 100, animate: true),
              ),
            ),
            Positioned.fill(
              child: SkyHost(
                scroll: _scroll,
                child: Stack(
                  children: [
                    for (var i = 0; i < pages.length; i++)
                      if (i == tab || i == _prev || (_seen.contains(i) && i != _qibla))
                        Positioned.fill(
                          key: ValueKey(i),
                          // the same wrappers whether shown or hidden, so a page is never rebuilt from scratch
                          child: Offstage(
                            offstage: i != tab && i != _prev,
                            child: TickerMode(
                              enabled: i == tab,
                              child: IgnorePointer(
                                ignoring: i != tab,
                                child: FadeTransition(
                                  opacity: i == tab ? CurvedAnimation(parent: _fade, curve: Curves.easeOutCubic) : (i == _prev ? ReverseAnimation(_fade) : kAlwaysCompleteAnimation),
                                  child: pages[i],
                                ),
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
            // scroll-edge fade under the floating bar
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 140 + bottom,
              child: const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00120A1C), Color(0xEB120A1C)], stops: [0, 0.7]),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14 + bottom,
              // no live blur here: the sky under the bar moves, so a backdrop blur re-rendered every frame
              // (the main cause of the «heavy, not smooth» feeling). A denser tint reads the same.
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                // the tab bar is frosted glass like every card (the sky softened behind it)
                child: GlassSurface(
                  kind: GlassKind.blur,
                  radius: 999,
                  tint: SkyScene.all[Sky.scene.value].tint,
                  child: Container(
                    height: 66,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: LayoutBuilder(
                      builder: (context, cons) {
                        final w = cons.maxWidth / tabs.length;
                        return Stack(
                          children: [
                            AnimatedPositionedDirectional(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeOutCubic,
                              start: w * tab + 2,
                              top: 5,
                              width: w - 4,
                              height: 56,
                              child: const LilacGlass(radius: 999, child: SizedBox()),
                            ),
                            Row(
                              children: [
                                for (var i = 0; i < tabs.length; i++)
                                  Expanded(
                                    child: Semantics(
                                      selected: i == tab,
                                      button: true,
                                      label: tabs[i].$2,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(999),
                                        onTap: () => go(i),
                                        child: SizedBox(
                                          height: 66,
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Ico(tabs[i].$1, size: 21, color: i == tab ? SK.pearl : SK.text3),
                                              const SizedBox(height: 2),
                                              Text(
                                                tabs[i].$2,
                                                style: SK.t(11, w: FontWeight.w500, c: i == tab ? SK.pearl : SK.text3),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small glass chip used in screen headers.
class HeaderChip extends StatelessWidget {
  const HeaderChip({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Glass(radius: 999, tint: const Color(0x5C120A1C), border: const Color(0x29FFFFFF), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), child: child),
  );
}

/// Lets the tabs share the home shell's one sky: the active tab reports how far it has scrolled,
/// and how near the next adhan is (the glow brightens with it).
class SkyHost extends InheritedWidget {
  const SkyHost({super.key, required this.scroll, required super.child});
  final ValueNotifier<double> scroll;
  static final nearness = ValueNotifier<int>(25); // 0..100
  static SkyHost? of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<SkyHost>();
  @override
  bool updateShouldNotify(SkyHost old) => old.scroll != scroll;
}

/// A tab that loads something when it opens: [onRevisit] runs each time you come back to it
/// (tabs stay built while hidden, so initState runs only the first time).
mixin TabRevisit<T extends StatefulWidget> on State<T> {
  bool _tabOn = true;
  void onRevisit();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = TickerMode.of(context);
    if (on && !_tabOn) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? onRevisit() : null);
    _tabOn = on;
  }
}

/// A soft veil under the status bar that comes in as the page scrolls, so text never runs under
/// the clock and the battery. Before any scroll it isn't there and the sky stays clear.
class TopScrim extends StatelessWidget {
  const TopScrim({super.key, required this.controller});
  final ScrollController controller;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: top + 72, // covers the floating header chips too
      child: IgnorePointer(
        child: ListenableBuilder(
          listenable: controller,
          builder: (_, child) {
            final o = controller.hasClients ? (controller.offset / 120).clamp(0.0, 1.0) : 0.0;
            return o == 0 ? const SizedBox() : Opacity(opacity: o, child: child);
          },
          child: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xF2120A1C), Color(0xB3120A1C), Color(0x00120A1C)], stops: [0, 0.6, 1]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Every tab's sheet starts here, so the horizon, the hill and the sheet's edge never move
/// when you switch tabs (pixel for pixel).
const kSheetTop = 180.0;

/// A tab page: the shared sky + sticky header chips + sheet that scrolls up over the sky.
class TabPage extends StatefulWidget {
  const TabPage({super.key, required this.image, required this.sheet, this.header, this.sheetTop = kSheetTop, this.nearness = 0.25, this.pulse = 0});
  final String image;
  final Widget sheet;
  final Widget? header;
  final double sheetTop;
  final double nearness;
  final int pulse;
  @override
  State<TabPage> createState() => _TabPageState();
}

class _TabPageState extends State<TabPage> {
  final sc = ScrollController();
  SkyHost? _host;

  @override
  void initState() {
    super.initState();
    sc.addListener(_report);
  }

  bool _shown = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _host = SkyHost.of(context);
    final shown = TickerMode.of(context);
    final back = shown && !_shown;
    _shown = shown;
    _tellNearness();
    // back on screen: the sky takes this page's scroll again
    if (back) WidgetsBinding.instance.addPostFrameCallback((_) => _report());
  }

  @override
  void didUpdateWidget(covariant TabPage old) {
    super.didUpdateWidget(old);
    _tellNearness();
  }

  void _tellNearness() {
    final host = _host;
    if (host == null || !_shown) return;
    final n = (widget.nearness * 100).round();
    if (SkyHost.nearness.value != n) WidgetsBinding.instance.addPostFrameCallback((_) => SkyHost.nearness.value = n);
  }

  void _report() {
    if (_host != null && _shown && sc.hasClients) _host!.scroll.value = sc.offset;
  }

  @override
  void dispose() {
    sc.removeListener(_report);
    sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final shared = _host != null;
    return Stack(
      children: [
        if (!shared)
          Positioned.fill(
            child: LivingBackground(image: widget.image, scroll: sc, nearness: widget.nearness, pulse: widget.pulse),
          ),
        CustomScrollView(
          controller: sc,
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          cacheExtent: 800,
          slivers: [
            // content starts on the painting's land line (the sky above it stays clear)
            SliverToBoxAdapter(child: SizedBox(height: widget.sheetTop != kSheetTop ? top + widget.sheetTop : math.max(top + 64, Backdrop.horizonY(MediaQuery.sizeOf(context))))),
            SliverToBoxAdapter(child: Sheet(skyEdge: true, child: widget.sheet)),
            SliverFillRemaining(hasScrollBody: false, child: Container(color: const Color(0x99160C24))),
          ],
        ),
        TopScrim(controller: sc),
        if (widget.header != null) Positioned(top: top + 10, left: 16, right: 16, child: widget.header!),
      ],
    );
  }
}
