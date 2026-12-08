import 'dart:convert';
import 'dart:io';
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
import '../data/prayer_reflections.dart';
import '../data/quran.dart';
import '../data/settings.dart';
import 'side.dart';
import 'audio.dart';
import 'home_widgets.dart';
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
    for (final e in items) {
      final action = e['a'] as String? ?? '';
      final payload = e['p'] as String? ?? '';
      final at = DateTime.fromMillisecondsSinceEpoch((e['t'] as num?)?.toInt() ?? 0);
      if (action == 'quran_position') {
        changed = await ReadMark.applyWearPosition(payload) || changed;
      } else {
        changed = apply(action, payload, at) || changed;
      }
    }
    return changed;
  }

  /// One action: 'prayed' with payload 'adhan:fajr' (or just 'fajr'), 'read_morning', 'read_evening'.
  static bool apply(String action, String payload, [DateTime? at]) {
    final s = Settings.I;
    final date = RegExp(r'^\d{4}-\d{2}-\d{2}:').firstMatch(payload);
    if (date != null) {
      if (payload.substring(0, 10) != Settings.dayKey()) return false;
      payload = payload.substring(11);
    } else if (at != null && Settings.dayKey(at) != Settings.dayKey()) {
      return false;
    }
    if (action == 'prayed') {
      final p = payload.contains(':') ? payload.split(':').last : payload;
      if (!s.alerts.containsKey(p) || (s.prayedToday[p] ?? false)) return false;
      s.markPrayed(p, true);
      return true;
    }
    if (action == 'unprayed') {
      // tapped again on the «صلّيت؟» widget
      if (!(s.prayedToday[payload] ?? false)) return false;
      s.markPrayed(payload, false);
      return true;
    }
    if (action.startsWith('read_')) {
      final w = action.substring(5);
      if ((w != 'morning' && w != 'evening') || s.adhkarRead(w)) return false;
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

/// Resolve the personal wake alarm relative to Fajr or sunrise.
DateTime? fajrWakeTime(DateTime fajr, DateTime sunrise, int minutes, {required bool beforeSunrise, bool beforeAdhan = false}) {
  if (minutes <= 0) return null;
  final delay = Duration(minutes: minutes);
  if (beforeAdhan) return fajr.subtract(delay);
  final at = beforeSunrise ? sunrise.subtract(delay) : fajr.add(delay);
  return at.isAfter(fajr) && at.isBefore(sunrise) ? at : null;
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
        // a «قبل الأذان» sound the user has since changed
        if (c.id.startsWith('pre_prayer_') && c.id != _preId) await _android?.deleteNotificationChannel(channelId: c.id);
      }
    } catch (_) {}
  }

  /// What AdhanService plays: a bundled raw sound or a file the user added.
  static String soundFor(String voice) {
    if (voice.startsWith('tts:')) return voice;
    for (final v in Settings.I.customVoices) {
      if (v.id == voice) return 'file:${v.path}';
    }
    return 'raw:${voices.any((v) => v.id == voice) ? voice : 'adhan_alafasy'}';
  }

  static Map<String, dynamic> adhanItem(DateTime when, String prayer, String title, String body, String voice, {bool challenge = false, String? prev, String? prevName}) {
    final reflection = _prayerReflectionText(Prayer.values.firstWhere((p) => p.name == prayer, orElse: () => Prayer.sunrise), when);
    return {
      't': when.millisecondsSinceEpoch,
      'prayer': prayer,
      'title': title,
      'body': body,
      'sound': soundFor(voice),
      if (reflection.isNotEmpty) 'reflection': reflection,
      if (challenge) 'challenge': true,
      if (prev != null) 'prev': prev,
      if (prevName != null) 'prevName': prevName,
    };
  }

  static String _prayerReflectionText(Prayer prayer, DateTime when) {
    final reflection = prayerReflectionFor(prayer, when);
    if (reflection == null) return '';
    final source = reflection.source;
    return source == null ? reflection.text : '${reflection.text}\n$source';
  }

  static List<Map<String, dynamic>> _adhans = [];

  static Future<({String label, DateTime time})?> nextAudibleAdhan() async {
    final now = DateTime.now();
    final mute = Settings.I.muteUntilTime;
    for (var offset = 0; offset <= 1; offset++) {
      final day = DateTime(now.year, now.month, now.day + offset);
      final times = PrayerEngine.forDate(day).times;
      for (final prayer in Prayer.values) {
        if (prayer == Prayer.sunrise || (Settings.I.alerts[prayer.name]?.mode ?? 0) < 2) continue;
        final time = times[prayer];
        if (time != null && time.isAfter(now) && (mute == null || !time.isBefore(mute))) {
          return (label: prayerLabel(prayer, day), time: time);
        }
      }
    }
    return null;
  }


  static const _candle = Color(0xFFFFC48A); // Sakina's accent on the notification icon
  static AndroidNotificationDetails _tone(Prayer prayer, DateTime when) => AndroidNotificationDetails(
    'tone',
    'تنبيه الصلاة',
    channelDescription: 'تنبيه قصير بدل الأذان',
    importance: Importance.high,
    priority: Priority.high,
    color: _candle,
    styleInformation: BigTextStyleInformation(_prayerReflectionText(prayer, when), summaryText: fmtTime(when)),
  );

  // Sakina's own bells, so «before the prayer» and the iqama never sound like any other app
  // (an Android channel keeps its sound for good, hence the new channel ids)
  static const _pre = AndroidNotificationDetails('pre_prayer', 'قبل الصلاة', channelDescription: 'جرس سكينة قبل الأذان بدقايق', importance: Importance.high, priority: Priority.high, color: _candle,
      sound: RawResourceAndroidNotificationSound('tone_pre'), category: AndroidNotificationCategory.reminder);
  static const _iqama = AndroidNotificationDetails('iqama', 'الإقامة', channelDescription: 'جرس سكينة للإقامة', importance: Importance.high, priority: Priority.high, color: _candle,
      sound: RawResourceAndroidNotificationSound('tone_iqama'), category: AndroidNotificationCategory.reminder,
      actions: [AndroidNotificationAction('prayed', 'صلّيت ✓', cancelNotification: true, showsUserInterface: false)]);

  /// «قبل الأذان» in the user's own sound when they chose one (a channel per file, since a channel
  /// keeps its sound for good), otherwise Sakina's bell.
  static String? get _preId {
    final f = Settings.I.preSound;
    return f == null ? null : 'pre_prayer_${f.hashCode.toUnsigned(32).toRadixString(36)}';
  }

  static Future<AndroidNotificationDetails> _preDetails() async {
    final f = Settings.I.preSound, id = _preId;
    if (f == null || id == null || !File(f).existsSync()) return _pre;
    final uri = await NativeFiles.soundUri(f);
    if (uri == null) return _pre;
    return AndroidNotificationDetails(id, 'قبل الصلاة (صوتك)', channelDescription: 'الصوت اللي اخترته للتنبيه قبل الأذان', importance: Importance.high, priority: Priority.high, color: _candle,
        sound: UriAndroidNotificationSound(uri), category: AndroidNotificationCategory.reminder);
  }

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
  static const _sunriseTitle = 'الشروق دلوقتي';
  static const _sunriseBody = 'انتهى وقت صلاة الفجر';
  static const _sunriseLife = Duration(minutes: 15);
  static const _sunrisePayload = 'prayer:sunrise';

  static const _soft = AndroidNotificationDetails('reminders', 'التذكيرات', channelDescription: 'قبل الأذان، والإقامة، والأذكار', importance: Importance.defaultImportance, color: _candle);

  /// The same notification, gone by itself once its moment has passed (no reminder lingers until
  /// it's swiped: «قبل الجمعة بخمس دقايق» leaves when the adhan comes).
  static AndroidNotificationDetails _life(AndroidNotificationDetails d, Duration life) => AndroidNotificationDetails(
        d.channelId,
        d.channelName,
        channelDescription: d.channelDescription,
        importance: d.importance,
        priority: d.priority,
        color: d.color,
        sound: d.sound,
        playSound: d.playSound,
        category: d.category,
        actions: d.actions,
        styleInformation: d.styleInformation,
        timeoutAfter: life.inMilliseconds,
      );

  /// The reminders Sakina's watch shows itself (with its own screens and pulses), next 4 days.
  /// Filled by [_at] calls tagged `watch:`; sent in [Wear.state].
  static final watchItems = <Map<String, dynamic>>[];
  /// Whether [watchItems] was built in this run (an early sync before it must not wipe the watch's list).
  static bool watchPlanned = false;

  static Future<void> _at(int id, DateTime when, String title, String body, AndroidNotificationDetails d, String payload, {bool alarm = false, String? watch, String? big}) async {
    if (!when.isAfter(DateTime.now())) return;
    if (watch != null && when.isBefore(DateTime.now().add(const Duration(days: 4)))) {
      watchItems.add({'k': watch, 't': when.millisecondsSinceEpoch, 'title': title, 'body': body, if (big != null && big.length < 400) 'big': big, 'pl': payload});
    }
    Future<void> go(AndroidScheduleMode mode) => plugin.zonedSchedule(
          id: id,
          scheduledDate: tz.TZDateTime.from(when, tz.local),
          notificationDetails: NotificationDetails(android: d),
          androidScheduleMode: mode,
          title: title,
          body: body,
          payload: payload,
        );
    // A refused exact alarm (Android 14+ without «Alarms & reminders») used to throw here and stop
    // rescheduleAll() before the adhan plan reached the native player, so a newly chosen muezzin
    // never took effect and the old voice kept playing. Fall back to an inexact alarm instead.
    try {
      await go(alarm ? AndroidScheduleMode.alarmClock : AndroidScheduleMode.exactAllowWhileIdle);
    } catch (_) {
      try {
        await go(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (_) {}
    }
  }

  /// Rebuild the next 4 days of alarms from the current settings. Called on launch and after any settings change.
  static Future<void> _scheduleQueue = Future.value();

  static Future<void> rescheduleAll() {
    final next = _scheduleQueue.then((_) => _rebuildSchedule());
    _scheduleQueue = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  static Future<void> _rebuildSchedule() async {
    final s = Settings.I;
    // only the scheduled ones: an adhan that is ringing right now keeps ringing
    try {
      await plugin.cancelAllPendingNotifications();
      if (!s.ongoingNext) await plugin.cancel(id: 60);
    } catch (_) {}
    final now = DateTime.now();
    _adhans = [];
    watchItems.clear();
    final mute = s.muteUntilTime;
    var id = 100;
    final asks = <Map<String, dynamic>>[];
    // 10 days ahead, so the adhan keeps coming even if the app isn't opened for a while
    for (var d = 0; d < 10; d++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      final t = PrayerEngine.forDate(day).times;
      const five = [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha];
      for (final p in five) {
        final a = s.alerts[p.name]!;
        final when = t[p]!;
        final name = prayerLabel(p, day);
        final silenced = mute != null && when.isBefore(mute);
        // the prayer before (same day): its adhan offers «صلّيت <that one>» if it's still unmarked
        final before = p == Prayer.fajr ? null : five[five.indexOf(p) - 1];
        if (s.prayedAsk && a.mode > 0 && d < 4) {
          // «صلّيت؟» a quarter of an hour after the iqama (or 35 minutes after the adhan without one)
          final ask = when.add(Duration(minutes: (a.iqama ? a.iqamaAfter : 20) + 15));
          final prayedNow = d == 0 && (s.prayedToday[p.name] ?? false);
          if (!prayedNow && ask.isAfter(now)) {
            asks.add({'t': ask.millisecondsSinceEpoch, 'kind': 'ask', 'prayer': p.name, 'name': name});
            if (ask.isBefore(now.add(const Duration(days: 4)))) {
              watchItems.add({'k': 'ask', 't': ask.millisecondsSinceEpoch, 'title': 'صلّيت $name؟', 'body': 'علّم عليها من هنا', 'pl': 'prayer:${p.name}'});
            }
          }
        }
        if (a.mode >= 2 && !silenced) {
          final voice = a.mode == 2 ? (s.shortSpoken ? 'tts:حان الآن موعد أذان $name' : 'adhan_short') : s.adhanVoiceFor(p);
          // the adhan itself plays from the native AdhanService (floating notification, own volume)
          _adhans.add({
            ...adhanItem(when, p.name, 'حان الآن موعد أذان $name', fmtTime(when), voice,
                challenge: p == Prayer.fajr && s.fajrChallenge && a.mode == 3, prev: before?.name, prevName: before == null ? null : prayerLabel(before, day)),
            if (a.volume != null) 'volume': a.volume,
          });
          id++;
        } else if (a.mode == 1 || (a.mode >= 2 && silenced)) {
          await _at(id++, when, 'حان الآن موعد $name', fmtTime(when), _life(_tone(p, when), const Duration(minutes: 20)), 'prayer:${p.name}', alarm: true);
        } else {
          id++;
        }
        if (a.preMinutes > 0) {
          await _at(id++, when.subtract(Duration(minutes: a.preMinutes)), '$name بعد ${a.preMinutes} ${minWord(a.preMinutes)}', 'الأذان ${fmtTime(when)}', _life(await _preDetails(), Duration(minutes: a.preMinutes, seconds: 30)), 'pre:${p.name}', watch: 'pre');
        } else {
          id++;
        }
        if (a.iqama) {
          await _at(id++, when.add(Duration(minutes: a.iqamaAfter)), 'إقامة صلاة $name', 'قوموا إلى الصلاة', _life(_iqama, const Duration(minutes: 15)), 'iqama:${p.name}', alarm: true, watch: 'iqama');
        } else {
          id++;
        }
      }
    }
    // every other reminder comes from the planner: caps, quiet hours, no duplicates
    // «قبل خروج الوقت» and «الشروق»: today's unprayed prayers and the next days
    var eid = 3000;
    for (var d = 0; d < 4; d++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      final t = PrayerEngine.forDate(day).times;
      if (s.phoneSunriseAlert) {
        await _at(eid, t[Prayer.sunrise]!, _sunriseTitle, _sunriseBody, _life(_soft, _sunriseLife), _sunrisePayload);
      }
      eid++;
      if (!s.endReminder) continue;
      final ends = {
        Prayer.fajr: t[Prayer.sunrise]!,
        Prayer.dhuhr: t[Prayer.asr]!,
        Prayer.asr: t[Prayer.maghrib]!,
        Prayer.maghrib: t[Prayer.isha]!,
        Prayer.isha: PrayerEngine.night(day).$1,
      };
      for (final e in ends.entries) {
        final prayed = d == 0 && (s.prayedToday[e.key.name] ?? false);
        final at = e.value.subtract(const Duration(minutes: 15));
        if (prayed || !at.isAfter(now)) continue;
        final title = 'باقي ربع ساعة على خروج وقت ${prayerLabel(e.key, day)}';
        const body = 'لو لسه ما صلّيتش، الحق صلّيها';
        asks.add({
          't': at.millisecondsSinceEpoch,
          'kind': 'end',
          'prayer': e.key.name,
          'day': day.millisecondsSinceEpoch,
          'title': title,
          'body': body,
        });
        if (at.isBefore(now.add(const Duration(days: 4)))) {
          watchItems.add({'k': 'end', 't': at.millisecondsSinceEpoch, 'title': title, 'body': body, 'pl': 'prayer:${e.key.name}'});
        }
      }
    }
    // Personal wake alarm within the Fajr prayer window.
    if (s.fajrWake > 0) {
      for (var d = 0; d < 4; d++) {
        final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
        final t = PrayerEngine.forDate(day).times;
        if (d == 0 && s.prayedToday['fajr'] == true) continue;
        final fajr = t[Prayer.fajr]!;
        final sunrise = t[Prayer.sunrise]!;
        final at = fajrWakeTime(fajr, sunrise, s.fajrWake, beforeSunrise: s.fajrWakeBeforeSunrise, beforeAdhan: s.fajrWakeBeforeAdhan);
        if (at != null && at.isAfter(now)) {
          final voice = s.adhanVoiceFor(Prayer.fajr);
          _adhans.add({
            ...adhanItem(at, 'fajr', s.fajrWakeBeforeAdhan ? 'منبّه السَّحَر' : 'منبّه الفجر', 'قم إلى الصلاة · الشروق ${fmtTime(sunrise)}', voice),
            if (!s.fajrWakeAdhan) 'sound': 'raw:tone_pre',
            'kind': 'wake',
            'loop': !s.fajrWakeAdhan,
          });
        }
      }
    }
    _adhans.sort((a, b) => (a['t'] as int).compareTo(b['t'] as int));
    // the adhan plan (with the chosen voice) goes to the native player before anything else can fail
    await AdhanNative.schedule(_adhans);
    // the night's recap: two hours after isha, whatever is still unmarked that day
    if (s.prayedAsk) {
      for (var d = 0; d < 4; d++) {
        final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
        final t = PrayerEngine.forDate(day).times;
        final at = t[Prayer.isha]!.add(const Duration(hours: 2));
        if (at.isAfter(now)) {
          asks.add({
            't': at.millisecondsSinceEpoch,
            'kind': 'recap',
            'prayers': {for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) if (s.alerts[p.name]!.mode > 0) p.name: prayerLabel(p, day)},
          });
        }
      }
    }
    await AdhanNative.asks(asks);
    if (s.duhaReminder > 0) {
      for (var d = 0; d < 4; d++) {
        final day = DateTime(now.year, now.month, now.day + d);
        final times = PrayerEngine.forDate(day).times;
        final window = Duha.window(times);
        if (window == null) continue;
        final at = window.$1.add(Duration(minutes: s.duhaReminder - Duha.afterSunrise));
        if (at.isAfter(now) && at.isBefore(window.$2)) {
          await _at(2050 + d, at, 'تذكير صلاة الضحى',
              'وقت الضحى متاح لحد ${fmtTime(window.$2)} تقريبًا.', _soft, '');
        }
      }
    }
    var pid = 2000;
    try {
      for (final p in Planner.plan(now: now, wird: await _wird())) {
        await _at(pid++, p.when, p.title, p.body, _life(_ping(p), p.life), p.payload, watch: p.kind.name, big: p.big);
      }
    } catch (_) {}
    watchPlanned = true;
    await AdhanNative.quiet();
    await Side.sync(); // the side cards follow today's times and what was already read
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
    await HomeWidgets.push();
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
          styleInformation: BigTextStyleInformation(_dayLine(target), contentTitle: 'الصلاة القادمة: ${prayerLabel(_prayerAt(target), target)}', summaryText: 'الأذان ${fmtTime(target)}'),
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

  /// The whole day in one line under the countdown: «الفجر 5:01 · الشروق 6:36 · …».
  static String _dayLine(DateTime at) {
    final t = PrayerEngine.forDate(DateTime(at.year, at.month, at.day)).times;
    return [for (final p in [Prayer.fajr, Prayer.sunrise, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) '${prayerLabel(p, at)} ${fmtTime(t[p]!)}'].join('  ·  ');
  }

  static Prayer _prayerAt(DateTime at) {
    final t = PrayerEngine.forDate(DateTime(at.year, at.month, at.day)).times;
    return t.entries.firstWhere((e) => e.value == at, orElse: () => MapEntry(Prayer.dhuhr, at)).key;
  }

  /// Silence the adhan until [until] (the AlMosaly "سكون" options). Null clears it.
  static Future<void> muteUntil(DateTime? until) async {
    Settings.I.muteUntil = until?.toIso8601String() ?? '';
    await Settings.I.save();
    await rescheduleAll();
  }

  /// Schedules a real adhan one minute from now, to test it with the screen locked.
  static Future<void> testInOneMinute({String? voice, Prayer prayer = Prayer.maghrib}) async {
    await _scheduleQueue;
    final at = DateTime.now().add(const Duration(minutes: 1));
    await AdhanNative.schedule([
      ..._adhans,
      adhanItem(at, prayer.name, 'تجربة الأذان', 'كده الأذان بيوصلك والموبايل مقفول', voice ?? Settings.I.adhanVoiceFor(prayer)),
    ]);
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
        return show(30, 'حان الآن موعد المغرب', fmtTime(now), _tone(Prayer.maghrib, now), 'prayer:maghrib');
      case 'pre':
        return show(31, 'المغرب بعد 10 دقايق', 'الأذان ${fmtTime(now.add(const Duration(minutes: 10)))}', await _preDetails(), 'pre:maghrib');
      case 'iqama':
        return show(32, 'إقامة صلاة المغرب', 'قوموا إلى الصلاة', _iqama, 'iqama:maghrib');
      case 'sunrise':
        return show(38, 'تجربة تنبيه الشروق', _sunriseBody, _life(_soft, _sunriseLife), _sunrisePayload);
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
        final p = Ping(PingKind.wird, now, 'وِردك من الختمة', 'فاضل 5 صفحات النهارده', payload: 'khatma');
        return show(36, p.title, p.body, _ping(p), p.payload);
      case 'occasion':
        final p = Ping(PingKind.occasion, now, 'بكرة يوم عرفة', 'صيامه يكفّر سنة فاتت وسنة جاية', big: '«صيام يوم عرفة أحتسب على الله أن يكفّر السنة التي قبله والسنة التي بعده»\nرواه مسلم', payload: 'occasion');
        return show(37, p.title, p.body, _ping(p), p.payload);
      case 'chime':
        await NativeFiles.chime();
        return;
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
        'lead': Settings.I.adhanLead,
        'postAdhanDua': Settings.I.playPostAdhanDua,
        if (Settings.I.selectedPostAdhanVoice case final voice?) 'postAdhanDuaFile': voice.path,
        'vibrate': Settings.I.vibrate,
        'pulse': Settings.I.vibePattern,
        'volStop': Settings.I.stopByVolume,
        'volAdjust': Settings.I.adjustAdhanByVolume,
        'media': Settings.I.adhanMedia,
        'stream': Settings.I.adhanStream,
        'flipStop': Settings.I.stopByFlip,
        'shakeStop': Settings.I.stopByShake,
      };

  static Future<void> schedule(List<Map<String, dynamic>> items) async {
    try {
      await _ch.invokeMethod('schedule', {'json': jsonEncode(_config(items))});
    } catch (_) {}
  }

  /// Feel one of the adhan's pulses (the settings page).
  static Future<void> pulse(int which) async {
    try {
      await _ch.invokeMethod('pulse', {'which': which});
    } catch (_) {}
  }

  /// «صلّيت؟» and the night's recap (PrayedAsk.kt): each one checks at the moment it fires.
  static Future<void> asks(List<Map<String, dynamic>> items) async {
    items.sort((a, b) => (a['t'] as int).compareTo(b['t'] as int));
    try {
      await _ch.invokeMethod('asks', {'json': jsonEncode({'items': items})});
    } catch (_) {}
  }

  /// «صامت وقت الصلاة»: the windows when the phone should be quiet (QuietReceiver in PrayerQuiet.kt).
  static Future<void> quiet() async {
    final s = Settings.I;
    final now = DateTime.now();
    final items = <Map<String, dynamic>>[];
    if (s.prayerQuiet) {
      for (var d = 0; d < 8; d++) {
        final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
        final t = PrayerEngine.forDate(day).times;
        for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) {
          final start = t[p]!.add(Duration(minutes: s.quietAfter));
          final len = p == Prayer.dhuhr && isFriday(day) ? s.quietJumuah : s.quietFor;
          final end = start.add(Duration(minutes: len));
          if (end.isAfter(now)) items.add({'s': start.millisecondsSinceEpoch, 'e': end.millisecondsSinceEpoch, 'p': p.name, 'n': prayerLabel(p, day)});
        }
      }
    }
    try {
      await _ch.invokeMethod('quiet', {'json': jsonEncode({'on': s.prayerQuiet, 'vibrate': s.quietVibrate, 'items': items})});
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

  static Future<bool> hasMotionSensor() async {
    try {
      return await _ch.invokeMethod<bool>('hasMotionSensor') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> playing() async {
    try {
      return await _ch.invokeMethod<bool>('playing') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// The adhan screen closed: stop showing over the lock screen (and, [away], go back behind it).
  static Future<void> release({bool away = false, bool ifLocked = false}) async {
    try {
      await _ch.invokeMethod('release', {'away': away, 'ifLocked': ifLocked});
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

  static Future<bool> hasPostAdhanDua() async {
    try {
      return await _ch.invokeMethod<bool>('hasPostAdhanDua') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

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
