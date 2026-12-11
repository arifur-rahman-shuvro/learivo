import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import '../data/db/app_database.dart';
import '../platform/background_tasks.dart';
import 'questions_remote.dart';
import 'sync_engine.dart';

/// Syncing while the app is closed. It does exactly what the open app does (same SyncEngine, same rules),
/// just on a timer the phone runs. It never shows anything and never asks for anything: if nobody is
/// signed in it does nothing.

enum BackgroundResult { done, skipped, retry }

class OpenedSync {
  const OpenedSync(this.engine, this.close);
  final SyncEngine engine;
  final Future<void> Function() close;
}

/// One background run. [currentUser] is the signed-in user's id or null; [open] opens that user's database and
/// the engine. A network problem or any error asks the phone to try again later; the database is always closed.
Future<BackgroundResult> runBackgroundSync({
  required Future<String?> Function() currentUser,
  required Future<OpenedSync> Function(String userId) open,
}) async {
  OpenedSync? opened;
  try {
    final uid = await currentUser();
    if (uid == null) return BackgroundResult.skipped;
    opened = await open(uid);
    final report = await opened.engine.sync();
    return report.transient ? BackgroundResult.retry : BackgroundResult.done;
  } catch (_) {
    return BackgroundResult.retry;
  } finally {
    try {
      await opened?.close();
    } catch (_) {}
  }
}

SyncEngine buildSyncEngine(AppDatabase db, SupabaseClient client, String uid) => SyncEngine(
      db,
      SupabaseQuestionsRemote(client, uid),
      attempts: SupabaseAttemptsRemote(client, uid),
      review: SupabaseReviewRemote(client, uid),
      workspace: SupabaseWorkspaceRemote(client, uid),
      structure: SupabaseStructureRemote(client, uid),
      cards: SupabaseCardsRemote(client, uid),
      exams: SupabaseExamsRemote(client, uid),
      focus: SupabaseFocusRemote(client, uid),
    );

/// Started by the phone's background worker (SyncWorker.kt) in its own Dart engine, with no app screen.
/// It signs in from the saved session and tells the worker whether to try again later.
@pragma('vm:entry-point')
Future<void> backgroundSyncMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  var ok = false;
  try {
    await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
    final client = Supabase.instance.client;
    final r = await runBackgroundSync(
      currentUser: () async => client.auth.currentUser?.id,
      open: (uid) async {
        final db = AppDatabase.forUser(uid);
        return OpenedSync(buildSyncEngine(db, client, uid), db.close);
      },
    );
    ok = r != BackgroundResult.retry;
  } catch (_) {}
  try {
    await const MethodChannel('app.learivo/bgsync').invokeMethod<void>('done', ok);
  } catch (_) {}
}

/// The student's on/off choice (on by default), kept on this phone, and the schedule that follows it.
class BackgroundSyncService {
  BackgroundSyncService(this.db, this.tasks);
  final AppDatabase db;
  final BackgroundTasks tasks;
  static const _key = 'pref.background_sync';

  Future<bool> enabled() async {
    final row = await (db.select(db.kvEntries)..where((t) => t.key.equals(_key))).getSingleOrNull();
    if (row == null) return true;
    try {
      return jsonDecode(row.value) != false;
    } catch (_) {
      return true;
    }
  }

  Future<void> setEnabled(bool on) async {
    await db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: _key, value: jsonEncode(on)));
    await (on ? tasks.schedule() : tasks.cancel());
  }

  /// Called when the app opens: keeps the schedule in line with the choice.
  Future<void> ensure() async => (await enabled()) ? tasks.schedule() : tasks.cancel();
}
