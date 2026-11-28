import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/adhkar.dart';
import '../data/prayer.dart';
import '../data/quran.dart';
import '../data/settings.dart';
import 'audio.dart';
import 'planner.dart';
import 'wear.dart';

/// Buttons pressed on a notification (phone or watch) while the app isn't running are handled in
/// a background isolate. It can't touch the app's settings safely, so it drops a note in this inbox
/// and the app applies it on its next start or resume. The watch app's Kotlin side writes here too.
class Inbox {
  static const _key = 'sakina.inbox';
  static const _wear = 'sakina.inbox.wear';
  static const _native = 'sakina.inbox.native'; // adhan notification buttons (AdhanService.kt)

  static Future<void> add(String action, String? payload) async {
    final sp = await SharedPreferences.getInstance();
    await sp.reload();
    final list = _read(sp.getString(_key));
    list.add({'a': action, 'p': payload ?? '', 't': DateTime.now().millisecondsSinceEpoch});
    await sp.setString(_key, jsonEncode(list));
  }

  static List<Map<String, dynamic>> _read(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      return [for (final e in jsonDecode(raw) as List) Map<String, dynamic>.from(e as Map)];
    } catch (_) {
      return [];
    }
  }

  /// Applies pending notes (main isolate only). Returns true if anything changed.
  static Future<bool> drain() async {
    final sp = await SharedPreferences.getInstance();
    await sp.reload();
    final items = [..._read(sp.getString(_key)), ..._read(sp.getString(_wear)), ..._read(sp.getString(_native))];
    if (items.isEmpty) return false;
    await sp.remove(_key);
    await sp.remove(_wear);
    await sp.remove(_native);
    var changed = false;
    for (final e in items) changed = apply(e['a'] as String? ?? '', e['p'] as String? ?? '', DateTime.fromMillisecondsSinceEpoch((e['t'] as num?)?.toInt() ?? 0)) || changed;
    return changed;
  }

  /// One action: 'prayed' with payload 'adhan:fajr' (or just 'fajr'), 'read_morning', 'read_evening'.
  static bool apply(String action, String payload, [DateTime? at]) {
    final s = Settings.I;
    if (at != null && Settings.dayKey(at) != Settings.dayKey()) return false; // yesterday's tap: too late to count
    if (action == 'prayed') {
      final p = payload.contains(':') ? payload.split(':').last : payload;
      if (p.isEmpty || (s.prayedToday[p] ?? false)) return false;
      s.markPrayed(p, true);
      return true;
    }
    if (action.startsWith('read_')) {
      final w = action.substring(5);
      if (s.adhkarRead(w)) return false;
      s.markAdhkar(w);
      return true;
    }
    return false;
  }
}

@pragma('vm:entry-point')
Future<void> notificationBackground(NotificationResponse r) async {
  DartPluginRegistrant.ensureInitialized();
  if (r.actionId != null && r.actionId!.isNotEmpty) await Inbox.add(r.actionId!, r.payload);
}

/// Schedules the adhan, pre-adhan reminders, iqama and adhkar reminders.
/// Adhan alarms use Android's alarm-clock mode: the system never delays them for Doze or battery saving,
/// so they fire on the exact minute. Each sound lives on its own channel (a channel's sound is fixed).
class Notify {
  static final plugin = FlutterLocalNotificationsPlugin();
  static String? launchPayload;
  static void Function(String payload)? onOpen;

  static Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Africa/Cairo'));
    }
    await plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_stat_sakina')),
      onDidReceiveNotificationResponse: (r) {
        final a = r.actionId;
        if (a != null && a.isNotEmpty) {
          if (Inbox.apply(a, r.payload ?? '')) Wear.sync();
          return;
        }
        if (r.payload != null) onOpen?.call(r.payload!);
      },
      onDidReceiveBackgroundNotificationResponse: notificationBackground,
    );
    await _dropOldChannels();
    final launch = await plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) launchPayload = launch!.notificationResponse?.payload;
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static Future<bool> requestNotifications() async => await _android?.requestNotificationsPermission() ?? false;
  static Future<bool> requestExactAlarms() async => await _android?.requestExactAlarmsPermission() ?? false;
  static Future<bool> requestFullScreen() async => await _android?.requestFullScreenIntentPermission() ?? false;
  static Future<bool> requestBattery() async => (await Permission.ignoreBatteryOptimizations.request()).isGranted;
  static Future<bool> batteryOk() async => Permission.ignoreBatteryOptimizations.isGranted;
  static Future<bool> notificationsOk() async => await _android?.areNotificationsEnabled() ?? false;
  static Future<bool> exactOk() async => await _android?.canScheduleExactNotifications() ?? false;

  /// Older builds made one channel per sound; the adhan now plays from AdhanService, so remove them.
  static Future<void> _dropOldChannels() async {
    try {
      final chans = await _android?.getNotificationChannels() ?? [];
      for (final c in chans) {
        if (c.id.startsWith('adhan2_') || c.id.startsWith('adhan3_')) await _android?.deleteNotificationChannel(channelId: c.id);
      }
    } catch (_) {}
  }

  /// What AdhanService plays: a bundled raw sound or a file the user added.
  static String soundFor(String voice) {
    for (final v in Settings.I.customVoices) {
      if (v.id == voice) return 'file:${v.path}';
    }
    return 'raw:${voices.any((v) => v.id == voice) ? voice : 'adhan_alafasy'}';
  }

  static Map<String, dynamic> adhanItem(DateTime when, String prayer, String title, String body, String voice) =>
      {'t': when.millisecondsSinceEpoch, 'prayer': prayer, 'title': title, 'body': body, 'sound': soundFor(voice)};

  static List<Map<String, dynamic>> _adhans = [];

  static const _candle = Color(0xFFFFC48A); // Sakina's accent on the notification icon
  static const _tone = AndroidNotificationDetails('tone', 'تنبيه الصلاة', channelDescription: 'تنبيه قصير بدل الأذان', importance: Importance.high, priority: Priority.high, color: _candle,
      actions: [AndroidNotificationAction('prayed', 'صلّيت', cancelNotification: true, showsUserInterface: false)]);

  /// A reminder that reads in full on a Galaxy Watch: the whole text expands (BigText) and the
  /// buttons work from the wrist without opening the phone.
  static AndroidNotificationDetails _ping(Ping p) => AndroidNotificationDetails(
        'reminders',
        'التذكيرات',
        channelDescription: 'الأذكار، والكهف، والورد، والمناسبات',
        importance: Importance.defaultImportance,
        category: AndroidNotificationCategory.reminder,
        color: _candle,
        styleInformation: p.big == null ? null : BigTextStyleInformation(p.big!, contentTitle: p.title, summaryText: p.body),
        actions: [for (final (id, label) in p.actions) AndroidNotificationAction(id, label, cancelNotification: true, showsUserInterface: false)],
      );
  static const _soft = AndroidNotificationDetails('reminders', 'التذكيرات', channelDescription: 'قبل الأذان، والإقامة، والأذكار', importance: Importance.defaultImportance, color: _candle);

  static Future<void> _at(int id, DateTime when, String title, String body, AndroidNotificationDetails d, String payload, {bool alarm = false}) async {
    if (!when.isAfter(DateTime.now())) return;
    await plugin.zonedSchedule(
      id: id,
      scheduledDate: tz.TZDateTime.from(when, tz.local),
      notificationDetails: NotificationDetails(android: d),
      androidScheduleMode: alarm ? AndroidScheduleMode.alarmClock : AndroidScheduleMode.exactAllowWhileIdle,
      title: title,
      body: body,
      payload: payload,
    );
  }

  /// Rebuild the next 4 days of alarms from the current settings. Called on launch and after any settings change.
  static Future<void> rescheduleAll() async {
    final s = Settings.I;
    // only the scheduled ones: an adhan that is ringing right now keeps ringing
    await plugin.cancelAllPendingNotifications();
    if (!s.ongoingNext) await plugin.cancel(id: 60);
    final now = DateTime.now();
    _adhans = [];
    final mute = s.muteUntilTime;
    var id = 100;
    // 10 days ahead, so the adhan keeps coming even if the app isn't opened for a while
    for (var d = 0; d < 10; d++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      final t = PrayerEngine.forDate(day).times;
      for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) {
        final a = s.alerts[p.name]!;
        final when = t[p]!;
        final name = prayerLabel(p, day);
        final silenced = mute != null && when.isBefore(mute);
        if (a.mode >= 2 && !silenced) {
          final voice = a.mode == 2 ? 'adhan_short' : (p == Prayer.fajr ? s.fajrVoice : s.adhanVoice);
          // the adhan itself plays from the native AdhanService (floating notification, own volume)
          _adhans.add(adhanItem(when, p.name, 'حان الآن موعد أذان $name', fmtTime(when), voice));
          id++;
        } else if (a.mode == 1 || (a.mode >= 2 && silenced)) {
          await _at(id++, when, 'حان الآن موعد $name', fmtTime(when), _tone, 'prayer:${p.name}', alarm: true);
        } else {
          id++;
        }
        if (a.preMinutes > 0) {
          await _at(id++, when.subtract(Duration(minutes: a.preMinutes)), '$name بعد ${a.preMinutes} دقيقة', 'الأذان ${fmtTime(when)}', _soft, 'pre:${p.name}');
        } else {
          id++;
        }
        if (a.iqama) {
          await _at(id++, when.add(Duration(minutes: a.iqamaAfter)), 'إقامة صلاة $name', 'قوموا إلى الصلاة', _tone, 'iqama:${p.name}', alarm: true);
        } else {
          id++;
        }
      }
    }
    // every other reminder comes from the planner: caps, quiet hours, no duplicates
    var pid = 2000;
    for (final p in Planner.plan(now: now, wird: await _wird())) {
      await _at(pid++, p.when, p.title, p.body, _ping(p), p.payload);
    }
    await AdhanNative.schedule(_adhans);
    await _nextPrayerSurfaces();
    await Wear.sync();
  }

  static Future<WirdState?> _wird() async {
    try {
      final plan = await KhatmaPlan.load();
      if (plan == null || plan.celebrated) return null;
      await QuranMeta.load();
      final m = await ReadMark.load();
      final page = m == null ? 1 : QuranMeta.pageOf(m.s, m.a);
      if (plan.finished(page)) return null;
      await plan.sync(page);
      return WirdState(active: true, leftToday: plan.leftToday(page), target: plan.dayTarget);
    } catch (_) {
      return null;
    }
  }

  /// The upcoming prayers, in order, for the next few days.
  static List<(Prayer, DateTime)> upcoming([int count = 15]) {
    final now = DateTime.now();
    final out = <(Prayer, DateTime)>[];
    for (var d = 0; d < 10 && out.length < count; d++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      final t = PrayerEngine.forDate(day).times;
      for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) {
        if (t[p]!.isAfter(now) && out.length < count) out.add((p, t[p]!));
      }
    }
    return out;
  }

  /// Home-screen widget data, and (optionally) a silent persistent countdown notification that
  /// hands over to the next prayer by itself: each one is scheduled at a prayer time and expires at the next.
  static Future<void> _nextPrayerSurfaces() async {
    final list = upcoming(15); // persistent-notification chain (ids 60-75)
    final json = '[${upcoming(45).map((e) => '{"n":"${prayerLabel(e.$1, e.$2)}","t":${e.$2.millisecondsSinceEpoch},"s":"${fmtTime(e.$2)}"}').join(',')}]';
    await NativeFiles.updateWidget(json);
    if (!Settings.I.ongoingNext || list.isEmpty) return;
    AndroidNotificationDetails d(DateTime target, Duration life) => AndroidNotificationDetails(
          'next_prayer',
          'الصلاة القادمة',
          channelDescription: 'عدّاد ثابت للصلاة القادمة',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          autoCancel: false,
          playSound: false,
          enableVibration: false,
          onlyAlertOnce: true,
          showWhen: true,
          when: target.millisecondsSinceEpoch,
          usesChronometer: true,
          chronometerCountDown: true,
          color: _candle,
          timeoutAfter: life.inMilliseconds,
          visibility: NotificationVisibility.public,
        );
    final now = DateTime.now();
    await plugin.show(
      id: 60,
      title: 'الصلاة القادمة: ${prayerLabel(list[0].$1, list[0].$2)}',
      body: 'الأذان ${fmtTime(list[0].$2)}',
      notificationDetails: NotificationDetails(android: d(list[0].$2, list[0].$2.difference(now))),
    );
    for (var i = 0; i + 1 < list.length; i++) {
      final (p, at) = list[i + 1];
      await _at(61 + i, list[i].$2.add(const Duration(seconds: 2)), 'الصلاة القادمة: ${prayerLabel(p, at)}', 'الأذان ${fmtTime(at)}', d(at, at.difference(list[i].$2)), 'next');
    }
  }

  /// Silence the adhan until [until] (the AlMosaly "سكون" options). Null clears it.
  static Future<void> muteUntil(DateTime? until) async {
    Settings.I.muteUntil = until?.toIso8601String() ?? '';
    await Settings.I.save();
    await rescheduleAll();
  }

  /// Schedules a real adhan one minute from now, to test it with the screen locked.
  static Future<void> testInOneMinute() async {
    await AdhanNative.schedule([..._adhans, adhanItem(DateTime.now().add(const Duration(minutes: 1)), 'maghrib', 'تجربة الأذان', 'كده الأذان بيوصلك والموبايل مقفول', Settings.I.adhanVoice)]);
  }

  /// Plays the adhan once right now, exactly as it will come at prayer time.
  /// Fires one notification right now, exactly as it will come (channel, sound, buttons, full text):
  /// the «جرّب الإشعارات» screen in settings.
  static Future<void> preview(String what) async {
    Future<void> show(int id, String title, String body, AndroidNotificationDetails d, String payload) =>
        plugin.show(id: id, title: title, body: body, notificationDetails: NotificationDetails(android: d), payload: payload);
    final now = DateTime.now();
    switch (what) {
      case 'adhan':
        return testAdhan();
      case 'tone':
        return show(30, 'حان الآن موعد المغرب', fmtTime(now), _tone, 'prayer:maghrib');
      case 'pre':
        return show(31, 'المغرب بعد 10 دقيقة', 'الأذان ${fmtTime(now.add(const Duration(minutes: 10)))}', _soft, 'pre:maghrib');
      case 'iqama':
        return show(32, 'إقامة صلاة المغرب', 'قوموا إلى الصلاة', _tone, 'iqama:maghrib');
      case 'morning':
        final p = Ping(PingKind.morning, now, 'أذكار الصباح', 'ابدأ يومك بذكر الله', big: adhkarDigest(chapters[0]), payload: 'adhkar:morning', actions: const [('read_morning', 'قريت ✓')]);
        return show(33, p.title, p.body, _ping(p), p.payload);
      case 'evening':
        final p = Ping(PingKind.evening, now, 'أذكار المساء', 'قبل المغرب، دقايق مع ذكر الله', big: adhkarDigest(chapters[1]), payload: 'adhkar:evening', actions: const [('read_evening', 'قريت ✓')]);
        return show(34, p.title, p.body, _ping(p), p.payload);
      case 'kahf':
        final p = Ping(PingKind.kahf, now, 'سورة الكهف', 'الجمعة · اقرأ سورة الكهف قبل الصلاة', big: '«من قرأ سورة الكهف في يوم الجمعة أضاء له من النور ما بين الجمعتين»\nرواه الحاكم والبيهقي، وصحّحه الألباني', payload: 'quran:18');
        return show(35, p.title, p.body, _ping(p), p.payload);
      case 'wird':
        final p = Ping(PingKind.wird, now, 'وِردك من الختمة', 'فاضل ٥ صفحات النهارده', payload: 'khatma');
        return show(36, p.title, p.body, _ping(p), p.payload);
      case 'occasion':
        final p = Ping(PingKind.occasion, now, 'بكرة يوم عرفة', 'صيامه يكفّر سنة فاتت وسنة جاية', big: '«صيام يوم عرفة أحتسب على الله أن يكفّر السنة التي قبله والسنة التي بعده»\nرواه مسلم', payload: 'occasion');
        return show(37, p.title, p.body, _ping(p), p.payload);
      case 'chime':
        return NativeFiles.chime();
    }
  }

  static Future<void> testAdhan() => AdhanNative.fireNow(adhanItem(DateTime.now(), 'maghrib', 'تجربة الأذان', 'كده الأذان هيوصلك في وقته', Settings.I.adhanVoice));
}

/// The native adhan player (AdhanService.kt).
class AdhanNative {
  static const _ch = MethodChannel('sakina/adhan');

  static Map<String, dynamic> _config(List<Map<String, dynamic>> items) => {
        'items': items,
        'volume': Settings.I.adhanVolume,
        'loud': Settings.I.adhanLoud,
        'vibrate': Settings.I.vibrate,
      };

  static Future<void> schedule(List<Map<String, dynamic>> items) async {
    try {
      await _ch.invokeMethod('schedule', {'json': jsonEncode(_config(items))});
    } catch (_) {}
  }

  static Future<void> fireNow(Map<String, dynamic> item) async {
    try {
      await _ch.invokeMethod('fireNow', {'json': jsonEncode(item)});
    } catch (_) {}
  }

  /// 20 seconds of [voice] at [volume], through the same player and stream as the real adhan.
  static Future<void> preview(String voice, double volume) async {
    try {
      await _ch.invokeMethod('preview', {'json': jsonEncode({...Notify.adhanItem(DateTime.now(), 'maghrib', 'معاينة الأذان', voiceTitle(voice), voice), 'volume': volume})});
    } catch (_) {}
  }

  static Future<void> stop() async {
    try {
      await _ch.invokeMethod('stop');
    } catch (_) {}
  }

  /// The route a tapped adhan notification opened the app with ("adhan:fajr"), once.
  static Future<String?> launchRoute() async {
    try {
      return await _ch.invokeMethod<String>('launchRoute');
    } catch (_) {
      return null;
    }
  }

  static void onRoute(void Function(String) go) => _ch.setMethodCallHandler((c) async {
        if (c.method == 'route' && c.arguments is String) go(c.arguments as String);
        return null;
      });

  static Future<bool> dndGranted() async {
    try {
      return await _ch.invokeMethod<bool>('dndGranted') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> dndAccess() async {
    try {
      await _ch.invokeMethod('dndAccess');
    } catch (_) {}
  }
}
