import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/adhkar.dart';
import 'data/settings.dart';
import 'screens/adhan_screen.dart';
import 'screens/features.dart';
import 'screens/hisn.dart';
import 'screens/quran_reader.dart';
import 'screens/splash.dart';
import 'services/account.dart';
import 'services/audio.dart';
import 'services/notify.dart';
import 'services/wear.dart';
import 'theme.dart';

final navKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  await Settings.I.load();
  await Account.I.init();
  await Notify.init();
  Notify.onOpen = _route;
  // tapped the floating adhan notification: open on the adhan screen
  Notify.launchPayload = await AdhanNative.launchRoute() ?? Notify.launchPayload;
  AdhanNative.onRoute(_route);
  Settings.onPrayed = Wear.sync;
  await Inbox.drain(); // «صلّيت» / «قريت ✓» pressed on the phone or watch while the app was closed
  Wear.listen(() {});
  WidgetsBinding.instance.addObserver(_Life());
  runApp(const SakinaApp());
  // a breath of sound on opening; never for an adhan launch, never in silent or vibrate mode
  if (Settings.I.openChime && Settings.I.onboarded && !(Notify.launchPayload?.startsWith('adhan:') ?? false)) NativeFiles.chime();
  if (Settings.I.onboarded) {
    try {
      await Notify.rescheduleAll();
    } catch (_) {}
  }
}

class _Life extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Inbox.drain().then((changed) {
        if (changed) Wear.sync();
      });
    }
  }
}

/// Where a tapped notification takes you.
void _route(String payload) {
  final nav = navKey.currentState;
  if (nav == null) return;
  if (payload.startsWith('adhan:')) {
    nav.push(MaterialPageRoute(builder: (_) => AdhanScreen(prayer: payload.substring(6))));
  } else if (payload == 'adhkar:morning') {
    nav.push(MaterialPageRoute(builder: (_) => AdhkarReader(chapter: chapters[0])));
  } else if (payload == 'adhkar:evening') {
    nav.push(MaterialPageRoute(builder: (_) => AdhkarReader(chapter: chapters[1])));
  } else if (payload == 'khatma') {
    nav.push(MaterialPageRoute(builder: (_) => const KhatmaScreen()));
  } else if (payload == 'dua') {
    nav.push(MaterialPageRoute(builder: (_) => const DuaScreen()));
  } else if (payload.startsWith('quran:')) {
    nav.push(MaterialPageRoute(builder: (_) => SurahReader(n: int.tryParse(payload.substring(6)) ?? 18)));
  }
}

class SakinaApp extends StatelessWidget {
  const SakinaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navKey,
      title: 'سكينة',
      debugShowCheckedModeBanner: false,
      theme: SK.theme(),
      locale: const Locale('ar'),
      builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: SplashScreen(launchPayload: Notify.launchPayload),
    );
  }
}
