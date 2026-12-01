import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../data/places.dart';
import '../data/settings.dart';

/// Gets the device location once and stores it; the app then works fully offline.
class Loc {
  /// Returns null on success, or an Arabic error message.
  static Future<String?> detect() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        // Location is off: open the switch for them and carry on by ourselves once it's on,
        // instead of leaving them to find it (people read «شغّل الـ Location» and got stuck).
        final on = Geolocator.getServiceStatusStream().firstWhere((st) => st == ServiceStatus.enabled).timeout(const Duration(seconds: 90));
        await Geolocator.openLocationSettings();
        try {
          await on;
        } catch (_) {
          if (!await Geolocator.isLocationServiceEnabled()) return 'شغّل الـ Location من إعدادات الموبايل، أو اختار مدينتك يدويًا';
        }
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return 'محتاجين إذن الموقع، أو اختار مدينتك يدويًا';
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 25)));
      final s = Settings.I;
      s.lat = pos.latitude;
      s.lng = pos.longitude;
      s.manualLocation = false;
      s.method = await methodAt(pos.latitude, pos.longitude);
      s.city = await placeName(pos.latitude, pos.longitude);
      await s.save();
      return null;
    } catch (e) {
      return 'معرفناش نحدد موقعك، اختار مدينتك يدويًا';
    }
  }

  /// The area's name where you are («المعادي», «15 مايو»), from the phone's geocoder; the nearest
  /// known city when it can't tell (offline).
  static Future<String> placeName(double lat, double lng) async {
    try {
      final n = await const MethodChannel('sakina/geo').invokeMethod<String>('place', {'lat': lat, 'lng': lng}).timeout(const Duration(seconds: 8));
      if (n != null && n.trim().isNotEmpty) return n.trim();
    } catch (_) {}
    return _offlineName(lat, lng);
  }

  /// When the app opens: if you moved (more than ~3 km) and the location wasn't picked by hand,
  /// take the new place quietly (no prompts: only if the permission is already there). Returns the
  /// new name when it changed, for a small note.
  static Future<String?> refresh() async {
    final s = Settings.I;
    if (s.manualLocation) return null;
    try {
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) return null;
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      final pos = await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 12)));
      final moved = Geolocator.distanceBetween(s.lat, s.lng, pos.latitude, pos.longitude);
      final unnamed = s.city == 'موقعك الحالي';
      if (moved < 3000 && !unnamed) return null;
      final name = await placeName(pos.latitude, pos.longitude);
      final changed = name != s.city;
      if (moved >= 3000) {
        s.lat = pos.latitude;
        s.lng = pos.longitude;
        s.method = await methodAt(pos.latitude, pos.longitude);
      }
      s.city = name;
      await s.save();
      return changed && moved >= 3000 ? name : null;
    } catch (_) {
      return null;
    }
  }

  /// Android 12+ lets people share only an approximate location. That is fine for prayer times
  /// (a couple of km), but worth saying, with the way to switch on the precise one.
  static Future<bool> approximateOnly() async {
    try {
      return await Geolocator.getLocationAccuracy() == LocationAccuracyStatus.reduced;
    } catch (_) {
      return false;
    }
  }

  /// The calculation method of the country you're in (from the places), else a rough guess.
  static Future<String> methodAt(double lat, double lng) async {
    try {
      await Places.load();
      final c = Places.countryAt(lat, lng);
      if (c != null) return c.method;
    } catch (_) {}
    return methodFor(lat, lng);
  }

  static Future<String> _offlineName(double lat, double lng) async {
    try {
      await Places.load();
      final p = Places.nearest(lat, lng);
      if (p != null) return p.name;
    } catch (_) {}
    return _nearestCityName(lat, lng);
  }

  static String _nearestCityName(double lat, double lng) {
    City? best;
    double bd = 1e9;
    for (final c in cities) {
      final d = (c.lat - lat) * (c.lat - lat) + (c.lng - lng) * (c.lng - lng);
      if (d < bd) {
        bd = d;
        best = c;
      }
    }
    return bd < 0.6 ? best!.name : 'موقعك الحالي';
  }

  static Future<void> setCity(City c) async {
    final s = Settings.I;
    s.city = c.name;
    s.lat = c.lat;
    s.lng = c.lng;
    s.manualLocation = true;
    s.method = c.method;
    await s.save();
  }
}
