import 'package:workmanager/workmanager.dart';

/// Phone-level scheduling of the background sync, behind a small interface so tests need no phone.
abstract class BackgroundTasks {
  /// Makes sure the sync runs about every few hours when the phone has internet. Safe to call again.
  Future<void> schedule();

  Future<void> cancel();
}

const backgroundSyncName = 'learivo-background-sync';
const backgroundSyncEvery = Duration(hours: 6);

class WorkmanagerTasks implements BackgroundTasks {
  WorkmanagerTasks(this.dispatcher);

  /// The top-level function the phone starts in the background.
  final Function dispatcher;
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    await Workmanager().initialize(dispatcher);
    _ready = true;
  }

  @override
  Future<void> schedule() async {
    try {
      await _init();
      await Workmanager().registerPeriodicTask(
        backgroundSyncName,
        backgroundSyncName,
        frequency: backgroundSyncEvery,
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (_) {}
  }

  @override
  Future<void> cancel() async {
    try {
      await _init();
      await Workmanager().cancelByUniqueName(backgroundSyncName);
    } catch (_) {}
  }
}
