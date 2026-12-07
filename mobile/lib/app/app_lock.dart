import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/db/app_database.dart';
import '../data/providers.dart';
import '../platform/device_auth.dart';

/// Leaving the app for less than this is not locked again, so the phone's own prompt (which briefly
/// sends the app to the background) and quick app switches do not ask twice.
const lockGrace = Duration(seconds: 30);

bool shouldRelock(DateTime? leftAt, DateTime now, {Duration grace = lockGrace}) => leftAt != null && now.difference(leftAt) >= grace;

class AppLockState {
  const AppLockState({this.loaded = false, this.enabled = false, this.locked = true});

  /// False until the saved choice has been read; the app stays covered until then.
  final bool loaded, enabled, locked;
  bool get covered => !loaded || (enabled && locked);

  AppLockState copyWith({bool? loaded, bool? enabled, bool? locked}) =>
      AppLockState(loaded: loaded ?? this.loaded, enabled: enabled ?? this.enabled, locked: locked ?? this.locked);
}

enum LockToggle { done, notSupported, refused }

class AppLockController extends Notifier<AppLockState> {
  static const _key = 'pref.applock';
  DateTime? _leftAt;

  AppDatabase get _db => ref.read(databaseProvider);

  @override
  AppLockState build() {
    _read();
    return const AppLockState();
  }

  Future<void> _read() async {
    var on = false;
    try {
      final row = await (_db.select(_db.kvEntries)..where((t) => t.key.equals(_key))).getSingleOrNull();
      if (row != null) on = (jsonDecode(row.value) as Map)['enabled'] == true;
    } catch (_) {}
    state = AppLockState(loaded: true, enabled: on, locked: on);
  }

  Future<void> _save(bool on) =>
      _db.into(_db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: _key, value: jsonEncode({'enabled': on})));

  /// Turning it on needs a phone screen lock and one successful unlock, so the student cannot lock
  /// themselves out. Turning it off asks again.
  Future<LockToggle> setEnabled(bool on) async {
    final auth = ref.read(deviceAuthProvider);
    if (on && !await auth.isSupported()) return LockToggle.notSupported;
    if (!await auth.authenticate(on ? 'Confirm to turn on the app lock' : 'Confirm to turn off the app lock')) return LockToggle.refused;
    await _save(on);
    state = state.copyWith(enabled: on, locked: false);
    return LockToggle.done;
  }

  Future<bool> unlock() async {
    if (!state.enabled) return true;
    final ok = await ref.read(deviceAuthProvider).authenticate('Unlock Learivo');
    if (ok) state = state.copyWith(locked: false);
    return ok;
  }

  void onLeft([DateTime? now]) => _leftAt = now ?? DateTime.now();

  void onBack([DateTime? now]) {
    if (state.enabled && shouldRelock(_leftAt, now ?? DateTime.now())) state = state.copyWith(locked: true);
    _leftAt = null;
  }
}

/// Hides the app preview in the recent-apps list while the lock is on. Does nothing where there is no
/// native side (tests, other platforms).
Future<void> setScreenSecure(bool on) async {
  try {
    await const MethodChannel('app.learivo/privacy').invokeMethod('setSecure', on);
  } catch (_) {}
}

final appLockProvider = NotifierProvider<AppLockController, AppLockState>(AppLockController.new);

/// Covers the app with a lock screen when the lock is on and the student has been away.
class LockGate extends ConsumerStatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate> with WidgetsBindingObserver {
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final c = ref.read(appLockProvider.notifier);
    if (s == AppLifecycleState.paused) c.onLeft();
    if (s == AppLifecycleState.resumed) {
      c.onBack();
      _asked = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockProvider);
    ref.listen<AppLockState>(appLockProvider, (prev, next) {
      if (prev?.enabled != next.enabled) setScreenSecure(next.enabled);
    });
    final show = lock.loaded && lock.enabled && lock.locked;
    if (show && !_asked) {
      _asked = true;
      // Ask for the fingerprint straight away; the button is there if it was cancelled.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(appLockProvider.notifier).unlock();
      });
    }
    if (!show) _asked = false;
    return Stack(children: [
      widget.child,
      if (lock.covered)
        Positioned.fill(
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: SafeArea(
              child: Center(
                child: lock.loaded
                    ? Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.lock_outline, size: 56),
                        const SizedBox(height: 16),
                        Text('Learivo is locked', style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          key: const Key('unlock'),
                          onPressed: () => ref.read(appLockProvider.notifier).unlock(),
                          icon: const Icon(Icons.fingerprint),
                          label: const Text('Unlock'),
                        ),
                      ])
                    : const CircularProgressIndicator(),
              ),
            ),
          ),
        ),
    ]);
  }
}
