import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Phone alerts, behind a small interface so screens and tests need no phone.
abstract class AlertService {
  /// Asks for permission to show alerts. False when the student said no.
  Future<bool> requestPermission();

  /// Shows an alert at [at] (also when the app is closed), replacing any alert with the same [id].
  ///
  /// A [payload] marks a Coach message: it is shown in the Coach channel and tapping it reports the
  /// payload on [taps] (or through [launchPayload] when the tap opened the app).
  Future<void> schedule({required int id, required String title, required String body, required DateTime at, String? payload});

  Future<void> cancel(int id);

  /// Payloads of notifications the student tapped while the app was running.
  Stream<String> get taps;

  /// The payload of the notification whose tap started the app, if any.
  Future<String?> launchPayload();
}

class LocalAlerts implements AlertService {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _taps = StreamController<String>.broadcast();
  bool _ready = false;

  @override
  Stream<String> get taps => _taps.stream;

  @override
  Future<String?> launchPayload() async {
    try {
      await _init();
      final d = await _plugin.getNotificationAppLaunchDetails();
      return d != null && d.didNotificationLaunchApp ? d.notificationResponse?.payload : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      onDidReceiveNotificationResponse: (r) {
        final p = r.payload;
        if (p != null && p.isNotEmpty) _taps.add(p);
      },
    );
    _ready = true;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> requestPermission() async {
    await _init();
    return await _android?.requestNotificationsPermission() ?? false;
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'focus',
      'Focus timer',
      channelDescription: 'Tells you when a focus session or break ends',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static const _coachDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'coach',
      'Study coach',
      channelDescription: 'Short, honest study nudges from your Coach',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
  );

  @override
  Future<void> schedule({required int id, required String title, required String body, required DateTime at, String? payload}) async {
    await _init();
    // An exact moment needs no time zone arithmetic, so UTC is enough here.
    final when = tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, at.millisecondsSinceEpoch);
    Future<void> go(AndroidScheduleMode mode) => _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: when,
          notificationDetails: payload == null ? _details : _coachDetails,
          payload: payload,
          androidScheduleMode: mode,
        );
    try {
      await go(AndroidScheduleMode.exactAllowWhileIdle);
    } on PlatformException {
      // Exact alarms are not allowed on this phone: a slightly late alert is better than none.
      await go(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  @override
  Future<void> cancel(int id) async {
    await _init();
    await _plugin.cancel(id: id);
  }
}

final notifierProvider = Provider<AlertService>((ref) => LocalAlerts());
