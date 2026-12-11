import 'package:flutter/services.dart';

/// Phone-level scheduling of the background sync, behind a small interface so tests need no phone.
abstract class BackgroundTasks {
  /// Makes sure the sync runs about every few hours when the phone has internet. Safe to call again.
  Future<void> schedule();

  Future<void> cancel();
}

/// Android asks for no less than 15 minutes between runs; the sync uses six hours.
const backgroundSyncEvery = Duration(hours: 6);

/// Talks to the app's own Android code (WorkManager, `SyncWorker.kt`).
class AndroidBackgroundTasks implements BackgroundTasks {
  static const channel = MethodChannel('app.learivo/bgsync');

  @override
  Future<void> schedule() async {
    try {
      await channel.invokeMethod<void>('schedule', {'hours': backgroundSyncEvery.inHours});
    } catch (_) {}
  }

  @override
  Future<void> cancel() async {
    try {
      await channel.invokeMethod<void>('cancel');
    } catch (_) {}
  }
}
