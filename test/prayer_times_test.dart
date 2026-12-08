import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sakina/data/prayer.dart';
import 'package:sakina/data/settings.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/services/notify.dart';

/// Reference: AlMosaly on the owner's phone, Badrashin (Egypt), Saturday 28 Nov 2026.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('wrist completion is applied only on its recorded day and only once', () async {
    SharedPreferences.setMockInitialValues({
      'sakina.settings.v1': '{"prayed": {},"adhkarDone": {}}',
    });
    final s = Settings.I;
    await s.load();
    final today = Settings.dayKey();
    final yesterday = Settings.dayKey(DateTime.now().subtract(const Duration(days: 1)));
    expect(Inbox.apply('prayed', '$yesterday:fajr'), isFalse);
    expect(Inbox.apply('prayed', '$today:fajr'), isTrue);
    expect(Inbox.apply('prayed', '$today:fajr'), isFalse);
    expect(Inbox.apply('read_morning', '$today:morning'), isTrue);
    expect(Inbox.apply('read_morning', '$today:morning'), isFalse);
    await s.save();
  });

  test('a delayed Quran bookmark cannot replace newer reading progress', () async {
    SharedPreferences.setMockInitialValues({});
    final at = DateTime(2026, 12, 5, 12);
    await ReadMark.save(18, 2, at: at);
    final epoch = at.millisecondsSinceEpoch;
    expect(await ReadMark.applyWearPosition('18:1:${epoch - 1}'), isFalse);
    expect(await ReadMark.applyWearPosition('18:500:${epoch + 1}'), isFalse);
    expect(await ReadMark.applyWearPosition('18:3:${epoch + 1}'), isTrue);
    expect(ReadMark.notifier.value?.a, 3);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('mushaf.last'), QuranMeta.pageOf(18, 3));
  });

  test('sunrise uses the phone by default and can be delegated to the watch', () async {
    SharedPreferences.setMockInitialValues({
      'sakina.settings.v1': '{"sunriseAlert":true}',
    });
    final settings = Settings.I;
    await settings.load();
    expect(settings.phoneSunriseAlert, isTrue);
    expect(settings.watchSunriseAlert, isFalse);

    settings.sunriseOnWatch = true;
    await settings.save();
    settings.sunriseOnWatch = false;
    await settings.load();
    expect(settings.phoneSunriseAlert, isFalse);
    expect(settings.watchSunriseAlert, isTrue);

    settings.sunriseAlert = false;
    expect(settings.phoneSunriseAlert, isFalse);
    expect(settings.watchSunriseAlert, isFalse);
    settings.sunriseOnWatch = false;
  });

  test('Egyptian method matches AlMosaly to the minute', () async {
    SharedPreferences.setMockInitialValues({});
    await Settings.I.load();
    Settings.I
      ..lat = 29.852
      ..lng = 31.277
      ..method = 'egyptian'
      ..offsets = {}
      ..dstShift = 0;
    final t = PrayerEngine.forDate(DateTime(2026, 11, 28)).times;
    String hm(DateTime d) => '${d.hour}:${d.minute.toString().padLeft(2, '0')}';
    expect(hm(t[Prayer.fajr]!), '4:57');
    expect(hm(t[Prayer.sunrise]!), '6:30');
    expect(hm(t[Prayer.dhuhr]!), '11:43');
    expect(hm(t[Prayer.asr]!), '14:36');
    expect(hm(t[Prayer.maghrib]!), '16:55');
    expect(hm(t[Prayer.isha]!), '18:17');
  });
}
