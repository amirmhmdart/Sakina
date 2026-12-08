import 'package:flutter/services.dart';

class AppVersion {
  static String? _installed;
  static String? get installed => _installed;

  static Future<void> load() async {
    try {
      _installed = await const MethodChannel('sakina/files').invokeMethod<String>('versionName');
    } on MissingPluginException {
      // The installed Android package is unavailable on other platforms and in widget tests.
    } on PlatformException {
      // A package lookup failure should not prevent Sakina from opening.
    }
  }
}
