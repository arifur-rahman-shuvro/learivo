import 'package:flutter/services.dart';

/// Keeps the screen from sleeping while a focus timer runs. Does nothing where there is no native
/// side (tests, other platforms).
Future<void> setKeepScreenOn(bool on) async {
  try {
    await const MethodChannel('app.learivo/privacy').invokeMethod('setKeepOn', on);
  } catch (_) {}
}

/// A vibration when a focus phase ends while the app is open. Does nothing where the phone has no
/// vibration or the student turned it off.
Future<void> buzz() async {
  try {
    await HapticFeedback.vibrate();
  } catch (_) {}
}
