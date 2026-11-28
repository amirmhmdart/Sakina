import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sakina/data/prayer.dart';
import 'package:sakina/data/settings.dart';

/// Reference: AlMosaly on the owner's phone, Badrashin (Egypt), Saturday 28 Nov 2026.
void main() {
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
