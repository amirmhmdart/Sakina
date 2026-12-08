import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart' hide Settings;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/quran.dart';
import '../data/settings.dart';
import 'notify.dart';

/// Optional Google account: backs up your record (prayers, streak, khatma, reading stop, saved ayat,
/// settings) to Firestore at users/{uid}, and brings it back on a new phone. Nothing else is collected.
class Account extends ChangeNotifier {
  static final I = Account._();
  Account._();

  /// Web OAuth client from google-services.json (needed for the Google ID token on Android).
  static const _webClientId = '48659574723-g3gscdjnu4biuk7r3b1lc2m4dpfc88tn.apps.googleusercontent.com';

  bool ready = false;
  bool busy = false;
  DateTime? lastSync;
  String? error;
  Timer? _debounce;

  User? get user => ready ? FirebaseAuth.instance.currentUser : null;
  bool get signedIn => user != null;

  /// Called once at startup. The app works fully if Firebase isn't reachable.
  Future<void> init() async {
    try {
      await Firebase.initializeApp();
      await GoogleSignIn.instance.initialize(serverClientId: _webClientId);
      ready = true;
      final sp = await SharedPreferences.getInstance();
      final t = sp.getInt('account.lastSync');
      if (t != null) lastSync = DateTime.fromMillisecondsSinceEpoch(t);
      // Back up a little after anything changes, while signed in.
      Settings.I.addListener(_soon);
      ReadMark.notifier.addListener(_soon);
      KhatmaPlan.notifier.addListener(_soon);
    } catch (e) {
      ready = false;
    }
    notifyListeners();
  }

  void _soon() {
    if (!signedIn || busy) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 8), () => backup());
  }

  DocumentReference<Map<String, dynamic>> get _doc => FirebaseFirestore.instance.collection('users').doc(user!.uid);

  /// Signs in with Google. Returns whether a cloud backup already exists (to offer restoring it).
  Future<bool?> signInWithGoogle() async {
    if (!ready) return null;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final acc = await GoogleSignIn.instance.authenticate();
      final cred = GoogleAuthProvider.credential(idToken: acc.authentication.idToken);
      await FirebaseAuth.instance.signInWithCredential(cred);
      final s = Settings.I;
      s.guest = false;
      if (s.name.isEmpty) s.name = (user?.displayName ?? '').split(' ').first;
      await s.save();
      final snap = await _doc.get();
      return snap.exists && snap.data()?['prefs'] != null;
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) error = 'الدخول ماكملش، جرّب تاني';
      return null;
    } catch (_) {
      error = 'الدخول ماكملش، اتأكد من النت';
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Everything worth carrying to another phone, straight from local storage.
  static const _keys = ['sakina.settings.v1', 'read.mark', 'read.pin', 'khatma.plan', 'quran.size2', 'mushaf.size2', 'mushaf.last', 'quran.last'];

  // Your location never leaves the phone, not even in the backup: the place stays on each phone.
  static const _settingsKey = 'sakina.settings.v1';
  static const _place = ['city', 'lat', 'lng', 'manual'];

  static String? _withoutPlace(String? raw) {
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      for (final k in _place) {
        j.remove(k);
      }
      return jsonEncode(j);
    } catch (_) {
      return null;
    }
  }

  /// The cloud settings with this phone's own place kept.
  static Object? _withPlaceOf(Object? cloud, String? local) {
    if (cloud is! String) return cloud;
    try {
      final j = jsonDecode(cloud) as Map<String, dynamic>;
      for (final k in _place) {
        j.remove(k); // old backups carried it
      }
      if (local != null) {
        final l = jsonDecode(local) as Map<String, dynamic>;
        for (final k in _place) {
          if (l.containsKey(k)) j[k] = l[k];
        }
      }
      return jsonEncode(j);
    } catch (_) {
      return cloud;
    }
  }

  Future<void> backup() async {
    if (!signedIn) return;
    busy = true;
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      final prefs = <String, dynamic>{};
      for (final k in sp.getKeys()) {
        if (!_keys.contains(k) && !k.startsWith('sakina.f.')) continue;
        prefs[k] = k == _settingsKey ? _withoutPlace(sp.getString(k)) : sp.get(k);
      }
      await _doc.set({'prefs': jsonEncode(prefs), 'updatedAt': FieldValue.serverTimestamp(), 'app': '0.9'});
      lastSync = DateTime.now();
      await sp.setInt('account.lastSync', lastSync!.millisecondsSinceEpoch);
      error = null;
    } catch (_) {
      error = 'الحفظ على الحساب ماكملش';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Replaces this phone's record with the cloud copy.
  Future<bool> restore() async {
    if (!signedIn) return false;
    busy = true;
    notifyListeners();
    try {
      final snap = await _doc.get();
      final raw = snap.data()?['prefs'] as String?;
      if (raw == null) return false;
      final prefs = jsonDecode(raw) as Map<String, dynamic>;
      final sp = await SharedPreferences.getInstance();
      for (final e in prefs.entries) {
        final v = e.key == _settingsKey ? _withPlaceOf(e.value, sp.getString(_settingsKey)) : e.value;
        if (v is String) await sp.setString(e.key, v);
        if (v is int) await sp.setInt(e.key, v);
        if (v is double) await sp.setDouble(e.key, v);
        if (v is bool) await sp.setBool(e.key, v);
      }
      await Settings.I.load();
      Settings.I.guest = false;
      await Settings.I.save();
      await ReadMark.load();
      await StopPin.load();
      await KhatmaPlan.load();
      try {
        await Notify.rescheduleAll();
      } catch (_) {}
      lastSync = DateTime.now();
      return true;
    } catch (_) {
      error = 'ماقدرناش نرجّع السجل';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    _debounce?.cancel();
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await FirebaseAuth.instance.signOut();
    Settings.I.guest = true;
    await Settings.I.save();
    notifyListeners();
  }

  /// Deletes the cloud copy and the account (Google Play requires this to be in the app).
  /// Your record on this phone stays.
  Future<bool> deleteAccount() async {
    if (!signedIn) return false;
    busy = true;
    notifyListeners();
    try {
      await _doc.delete();
      try {
        await user!.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code != 'requires-recent-login') rethrow;
        final acc = await GoogleSignIn.instance.authenticate();
        await user!.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: acc.authentication.idToken));
        await user!.delete();
      }
      await signOut();
      return true;
    } catch (_) {
      error = 'ماقدرناش نمسح الحساب، جرّب تاني';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
