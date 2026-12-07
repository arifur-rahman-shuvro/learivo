import 'package:flutter/services.dart';

/// Keeps the screen from sleeping while a focus timer runs. Does nothing where there is no native
/// side (tests, other platforms).
Future<void> setKeepScreenOn(bool on) async {
  try {
    await const MethodChannel('app.learivo/privacy').invokeMethod('setKeepOn', on);
  } catch (_) {}
}
