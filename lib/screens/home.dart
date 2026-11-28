import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/ico.dart';
import '../widgets/living_bg.dart';
import 'hisn.dart';
import 'more.dart';
import 'qibla.dart';
import 'quran_screens.dart';
import 'today.dart';

/// Five tabs under a floating liquid-glass bar with a sliding lens.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initial = 0});
  final int initial;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int tab = widget.initial;
  static const tabs = [('today', 'اليوم'), ('quran', 'القرآن'), ('shield', 'الأذكار'), ('qibla', 'القبلة'), ('grid', 'المزيد')];

  void go(int i) {
    HapticFeedback.selectionClick();
    setState(() => tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [TodayTab(onGo: go), const QuranTab(), const HisnTab(), const QiblaTab(), const MoreTab()];
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      extendBody: true,
      body: Stack(children: [
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            switchInCurve: Curves.easeOutCubic,
            transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
            child: KeyedSubtree(key: ValueKey(tab), child: pages[tab]),
          ),
        ),
        // scroll-edge fade under the floating bar
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 140 + bottom,
          child: const IgnorePointer(
            child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00120A1C), Color(0xEB120A1C)], stops: [0, 0.7]))),
          ),
        ),
        Positioned(
          left: 14,
          right: 14,
          bottom: 14 + bottom,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(
                height: 66,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(color: const Color(0x99160C24), borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white.withValues(alpha: 0.16))),
                child: LayoutBuilder(builder: (context, cons) {
                  final w = cons.maxWidth / tabs.length;
                  return Stack(children: [
                    AnimatedPositionedDirectional(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      start: w * tab + 2,
                      top: 5,
                      width: w - 4,
                      height: 56,
                      child: const LilacGlass(radius: 999, child: SizedBox()),
                    ),
                    Row(children: [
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
                                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  Ico(tabs[i].$1, size: 21, color: i == tab ? SK.pearl : SK.text3),
                                  const SizedBox(height: 2),
                                  Text(tabs[i].$2, style: SK.t(11, w: FontWeight.w500, c: i == tab ? SK.pearl : SK.text3)),
                                ]),
                              ),
                            ),
                          ),
                        ),
                    ]),
                  ]);
                }),
              ),
            ),
          ),
        ),
      ]),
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

/// A tab page: living background + sticky header chips + sheet that scrolls up over the art.
class TabPage extends StatefulWidget {
  const TabPage({super.key, required this.image, required this.sheet, this.header, this.sheetTop = 200, this.nearness = 0.25, this.pulse = 0});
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
  @override
  void dispose() {
    sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(children: [
      Positioned.fill(child: LivingBackground(image: widget.image, scroll: sc, nearness: widget.nearness, pulse: widget.pulse, orbAt: top + widget.sheetTop * 0.62)),
      CustomScrollView(controller: sc, physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()), cacheExtent: 800, slivers: [
        SliverToBoxAdapter(child: SizedBox(height: top + widget.sheetTop)),
        SliverToBoxAdapter(child: Sheet(child: widget.sheet)),
        SliverFillRemaining(hasScrollBody: false, child: Container(color: const Color(0x99160C24))),
      ]),
      if (widget.header != null) Positioned(top: top + 10, left: 16, right: 16, child: widget.header!),
    ]);
  }
}
