import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../services/location.dart';
import '../services/notify.dart';
import '../theme.dart';
import 'place_picker.dart';
import '../widgets/ico.dart';
import '../widgets/living_bg.dart';
import '../services/account.dart';
import 'auth.dart';
import 'home.dart';

/// Welcome + account (Google, or guest) → location → permissions → home.
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key});
  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  int step = 0;
  String? locError;
  bool busy = false;
  final granted = [false, false, false, false];
  bool advanced = false;

  Future<void> _refreshPermissions() async {
    try {
      final state = await Future.wait([Notify.notificationsOk(), Notify.exactOk(), Notify.batteryOk()]);
      if (mounted) setState(() {
        granted[0] = state[0];
        granted[1] = state[1];
        granted[3] = state[2];
      });
    } catch (_) {}
  }

  void _permissionsStep() {
    setState(() => step = 3);
    _refreshPermissions();
  }

  static const imgs = ['assets/bg/welcome.jpg', 'assets/bg/auth.jpg', 'assets/bg/fajr.jpg', 'assets/bg/isha.jpg'];

  Future<void> _detect() async {
    setState(() => busy = true);
    final e = await Loc.detect();
    if (!mounted) return;
    setState(() {
      busy = false;
      locError = e;
    });
    if (e == null) _permissionsStep();
  }

  Future<void> _finish() async {
    Settings.I.onboarded = true;
    await Settings.I.save();
    try {
      await Notify.rescheduleAll();
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 600),
      pageBuilder: (_, _, _) => const HomeShell(),
      transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: LivingBackground(image: imgs[step], orbAt: h * (step == 1 ? 0.3 : 0.26), painting: true)),
        // the lower half settles into the night so text and buttons read cleanly
        const Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00120A1C), Color(0x00120A1C), Color(0xD9120A1C), Color(0xF2120A1C)], stops: [0, .32, .6, 1]))),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(children: [
              const Spacer(flex: 9),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(a), child: c)),
                child: KeyedSubtree(key: ValueKey(step), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: _content())),
              ),
              const Spacer(flex: 2),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _content() {
    switch (step) {
      case 0:
      case 1:
        // the very first screen: welcome + an account (Google) or straight in as a guest
        return WelcomeAccount(onDone: () => setState(() => step = 2));
      case 2:
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('خطوة 1 من 2', textAlign: TextAlign.center, style: SK.t(12, c: SK.text3)),
          const SizedBox(height: 6),
          Text('خلّينا نعرف مدينتك', textAlign: TextAlign.center, style: SK.t(28, w: FontWeight.w200)),
          const SizedBox(height: 8),
          Text('عشان المواقيت تبقى مظبوطة بالدقيقة على مكانك.\nالموقع بيتحسب على جهازك، ويتزامن مع ساعتك لو متصلة.', textAlign: TextAlign.center, style: SK.t(14, c: SK.text2, h: 1.7)),
          if (locError != null) ...[const SizedBox(height: 8), Text(locError!, textAlign: TextAlign.center, style: SK.t(13, c: SK.candle))],
          const SizedBox(height: 24),
          PearlButton(busy ? 'بنحدد موقعك…' : 'استخدم موقعي', onTap: busy ? null : _detect),
          const SizedBox(height: 10),
          GlassButton('اختار المدينة يدويًا', onTap: () async {
            final c = await pickCity(context);
            if (c != null) {
              await Loc.setCity(c);
              if (mounted) _permissionsStep();
            }
          }),
        ]);
      default:
        final rows = [
          ('bell', 'الإشعارات', 'عشان الأذان والتذكير يوصلوك', Notify.requestNotifications),
          ('alarm', 'منبّه في الثانية', 'الأذان في وقته بالظبط', Notify.requestExactAlarms),
          ('sound', 'شاشة الأذان', 'تظهر فوق شاشة القفل', Notify.requestFullScreen),
          ('battery', 'من غير توفير بطارية', 'عشان الموبايل مايقفلش سكينة في الخلفية', Notify.requestBattery),
        ];
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('خطوة 2 من 2', textAlign: TextAlign.center, style: SK.t(12, c: SK.text3)),
          const SizedBox(height: 6),
          Text('عشان الأذان ميفوتكش', textAlign: TextAlign.center, style: SK.t(28, w: FontWeight.w200)),
          const SizedBox(height: 8),
          Text('موبايلات كتير بتنيّم التطبيقات عشان البطارية.\nفعّل الإشعارات والمنبّهات الدقيقة للأذان الموقّت.', textAlign: TextAlign.center, style: SK.t(13, c: SK.text2, h: 1.7)),
          const SizedBox(height: 12),
          Glass(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(children: [
              for (var i = 0; i < (advanced ? rows.length : 2); i++)
                Container(
                  constraints: const BoxConstraints(minHeight: 60),
                  decoration: BoxDecoration(border: i < rows.length - 1 ? const Border(bottom: BorderSide(color: SK.sep)) : null),
                  child: Row(children: [
                    LilacGlass(radius: 12, padding: const EdgeInsets.all(8), child: Ico(rows[i].$1, size: 18, color: SK.lilacSoft)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(rows[i].$2, style: SK.t(14, w: FontWeight.w500)),
                      Text(rows[i].$3, style: SK.t(11.5, c: SK.text3)),
                    ])),
                    SizedBox(
                      height: 34,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: granted[i] ? SK.lilac.withValues(alpha: 0.22) : kGlassOn, foregroundColor: granted[i] ? SK.lilacSoft : SK.pearl, side: BorderSide(color: granted[i] ? Colors.transparent : kGlassOnEdge), shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 14)),
                        onPressed: granted[i]
                            ? null
                            : () async {
                                final allowed = await rows[i].$4();
                                if (mounted) setState(() => granted[i] = allowed);
                                await _refreshPermissions();
                              },
                        child: Text(granted[i] ? 'تم' : 'اسمح', style: SK.t(13, w: FontWeight.w600, c: granted[i] ? SK.lilacSoft : SK.pearl)),
                      ),
                    ),
                  ]),
                ),
            ]),
          ),
          TextButton(onPressed: () => setState(() => advanced = !advanced), child: Text(advanced ? 'إخفاء الإعدادات الإضافية' : 'إعدادات أذان إضافية')),
          PearlButton('افتح سكينة', onTap: _finish),
        ]);
    }
  }
}

/// The place picker (search the Arab world, or browse your country).
Future<City?> pickCity(BuildContext context) => pickPlace(context);




/// Welcome and account in one calm screen: the logo, why an account helps, Google, or guest.
class WelcomeAccount extends StatelessWidget {
  const WelcomeAccount({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    Widget why(String icon, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            LilacGlass(radius: 11, padding: const EdgeInsets.all(7), child: Ico(icon, size: 15, color: SK.lilacSoft)),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: SK.t(14, c: SK.text2, h: 1.4))),
          ]),
        );
    return ListenableBuilder(
      listenable: Account.I,
      builder: (_, _) => Column(mainAxisSize: MainAxisSize.min, children: [
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [SK.pearl, SK.lilac]).createShader(r),
          child: Image.asset('assets/brand/logo.png', width: 210, fit: BoxFit.contain),
        ),
        const SizedBox(height: 8),
        Text('SAKINA', style: SK.t(11, w: FontWeight.w500, c: SK.lilac, ls: 6)),
        const SizedBox(height: 12),
        Text('الصلاة والقرآن والأذكار، بهدوء.', textAlign: TextAlign.center, style: SK.t(18, w: FontWeight.w300, c: SK.pearl)),
        const SizedBox(height: 18),
        Glass(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(children: [
            why('check', 'سجلّك وختمتك معاك في أي موبايل'),
            why('bookmark', 'وقفتك في القرآن ومحفوظاتك'),
            why('lock', 'لا إعلانات ولا بيع بيانات. أبدًا'),
          ]),
        ),
        const SizedBox(height: 18),
        PearlButton(
          'كمّل من غير حساب',
          onTap: () async {
            Settings.I.guest = true;
            Settings.I.accountPitched = true;
            await Settings.I.save();
            onDone();
          },
        ),
        if (Account.I.ready)
          TextButton(
            onPressed: Account.I.busy ? null : () async {
              if (await signInFlow(context)) onDone();
            },
            child: const Text('استرجع نسختك الاحتياطية بحساب Google'),
          ),
        Text('تقدر تعمل حساب في أي وقت من البروفايل', style: SK.t(11.5, c: SK.text3)),
      ]),
    );
  }
}

/// Shown once to people who already use Sakina as guests (they skipped this when it didn't exist).
class AccountPitchScreen extends StatelessWidget {
  const AccountPitchScreen({super.key});
  @override
  Widget build(BuildContext context) {
    void done() {
      Settings.I.accountPitched = true;
      Settings.I.save();
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, _, _) => const HomeShell(),
        transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
      ));
    }

    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: LivingBackground(image: 'assets/bg/welcome.jpg', orbAt: h * 0.26, painting: true)),
        const Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00120A1C), Color(0x00120A1C), Color(0xD9120A1C), Color(0xF2120A1C)], stops: [0, .32, .6, 1]))),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(children: [
              const Spacer(flex: 6),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: WelcomeAccount(onDone: done)),
              const Spacer(flex: 2),
            ]),
          ),
        ),
      ]),
    );
  }
}
