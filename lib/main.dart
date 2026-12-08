import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/adhkar.dart';
import 'data/mushaf.dart';
import 'data/quran.dart';
import 'data/settings.dart';
import 'screens/adhan_screen.dart';
import 'screens/features.dart';
import 'screens/hisn.dart';
import 'screens/quran_screens.dart';
import 'screens/splash.dart';
import 'services/float.dart';
import 'services/app_version.dart';
import 'services/audio.dart';
import 'services/account.dart';
import 'services/home_widgets.dart';
import 'services/location.dart';
import 'services/notify.dart';
import 'services/wear.dart';
import 'theme.dart';
import 'widgets/live_sky.dart';
import 'widgets/sky_scenes.dart';

/// The hidden frame meter's switch.
final frameMeter = ValueNotifier<bool>(false);

final navKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  await Future.wait([Settings.I.load(), AppVersion.load(), Recitation.I.loadListeningPosition()]);
  Mushaf.warm(); // the printed mushaf's layout, for ayat shown anywhere in its hand
  await Notify.init();
  Notify.onOpen = _route;
  // tapped the floating adhan notification: open on the adhan screen
  Notify.launchPayload = await AdhanNative.launchRoute() ?? Notify.launchPayload;
  AdhanNative.onRoute(_route);
  Settings.onPrayed = () {
    Wear.sync();
    HomeWidgets.push();
    if (Settings.I.endReminder || Settings.I.prayedAsk || Settings.I.fajrWake > 0) {
      Notify.rescheduleAll();
    }
  };
  await ReadMark.load();
  ReadMark.onSaved = () {
    Wear.readingChanged();
    HomeWidgets.push();
  };
  await Inbox.drain(); // «صلّيت» / «قريت ✓» pressed on the phone or watch while the app was closed
  Wear.listen(() {});
  Float.sync(); // «السبحة العائمة»: its counts join the total, and it comes back if it was on
  WidgetsBinding.instance.addObserver(_Life());
  runApp(const SakinaApp());
  // Firebase and Google sign-in wake up after the first frame: the app shows at once, the
  // account screen updates itself when they're ready
  Account.I.init();
  // the opening basmala starts with the splash animation (screens/splash.dart), so the two end together
  if (Settings.I.onboarded) {
    try {
      await Notify.rescheduleAll();
    } catch (_) {}
  }
}

class _Life extends WidgetsBindingObserver {
  /// You moved (another area, another city): the prayer times follow by themselves, with a small note.
  static DateTime? _lastLook;

  Future<void> _followMe() async {
    // at most every half hour: a fresh location fix on every return to the app cost battery for nothing
    final now = DateTime.now();
    if (_lastLook != null && now.difference(_lastLook!) < const Duration(minutes: 30)) return;
    _lastLook = now;
    final name = await Loc.refresh();
    if (name == null) return;
    Notify.rescheduleAll();
    HomeWidgets.push();
    Sky.scene.value = SkyScene.current();
    final ctx = navKey.currentContext;
    if (ctx != null && ctx.mounted) {
      ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(SnackBar(duration: const Duration(seconds: 3), backgroundColor: SK.plum, content: Text('إنت دلوقتي في $name، والمواقيت اتظبطت عليها', style: SK.t(13))));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    Sky.foreground.value = state == AppLifecycleState.resumed; // the sky rests while the app is away
    if (state == AppLifecycleState.resumed) {
      _followMe();
      Float.sync();
      Inbox.drain().then((changed) {
        if (changed) Wear.sync();
        HomeWidgets.push();
      });
    } else if (state == AppLifecycleState.paused) {
      HomeWidgets.push(); // the reading stop, the khatma and the day's prayers, as you leave the app
    }
  }
}

/// Where a tapped notification takes you.
void _route(String payload) {
  final nav = navKey.currentState;
  if (nav == null) return;
  if (payload.startsWith('adhan:') || payload.startsWith('wake:')) {
    final parts = payload.split(':');
    final millis = parts.length > 2 ? int.tryParse(parts[2]) : null;
    nav.push(MaterialPageRoute(builder: (_) => AdhanScreen(
      prayer: parts[1],
      wake: parts.first == 'wake',
      scheduledAt: millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis),
    )));
  } else if (payload == 'adhkar:morning') {
    nav.push(MaterialPageRoute(builder: (_) => AdhkarReader(chapter: chapters[0])));
  } else if (payload == 'adhkar:evening') {
    nav.push(MaterialPageRoute(builder: (_) => AdhkarReader(chapter: chapters[1])));
  } else if (payload == 'khatma') {
    nav.push(MaterialPageRoute(builder: (_) => const KhatmaScreen()));
  } else if (payload == 'dua') {
    nav.push(MaterialPageRoute(builder: (_) => const DuaScreen()));
  } else if (payload == 'adhkar:after' || payload == 'adhkar:sleep') {
    final title = payload.endsWith('after') ? 'الأذكار بعد السلام' : 'أذكار النوم';
    nav.push(MaterialPageRoute(builder: (_) => AdhkarReader(chapter: chapters.firstWhere((c) => c.title == title))));
  } else if (payload.startsWith('read:')) {
    // the «وِردك» widget: straight back to the exact ayah
    final p = payload.split(':');
    QuranMeta.load().then((_) => nav.push(surahRoute(int.tryParse(p[1]) ?? 1, ayah: p.length > 2 ? int.tryParse(p[2]) : null))).then((_) => ReadMark.load());
  } else if (payload.startsWith('quran:')) {
    QuranMeta.load().then((_) => nav.push(surahRoute(int.tryParse(payload.substring(6)) ?? 18)));
  }
}

class SakinaApp extends StatelessWidget {
  const SakinaApp({super.key});

  @override
  Widget build(BuildContext context) {
    // a hidden frame meter (long-press the version in «عن سكينة»), to check smoothness on any phone
    // the theme follows the sky too (switches, selections), so it rebuilds when the sky changes
    return ListenableBuilder(
      listenable: Listenable.merge([frameMeter, Sky.scene, uiTick]),
      builder: (_, _) => MaterialApp(
      showPerformanceOverlay: frameMeter.value,
      navigatorKey: navKey,
      title: 'سكينة',
      debugShowCheckedModeBanner: false,
      theme: SK.theme(still: Settings.I.still),
      locale: const Locale('ar'),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: Settings.I.still ? MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!) : child!,
      ),
      home: SplashScreen(launchPayload: Notify.launchPayload),
    ),
    );
  }
}
