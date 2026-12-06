import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/logging.dart';
import '../data/providers.dart';
import '../features/auth/auth_repository.dart';
import 'questions_remote.dart';
import 'sync_engine.dart';

final questionsRemoteProvider = Provider<QuestionsRemote>((ref) {
  final uid = ref.watch(userIdProvider).value;
  if (uid == null) throw StateError('No signed-in user');
  return SupabaseQuestionsRemote(Supabase.instance.client, uid);
});

final attemptsRemoteProvider = Provider<AttemptsRemote>((ref) {
  final uid = ref.watch(userIdProvider).value;
  if (uid == null) throw StateError('No signed-in user');
  return SupabaseAttemptsRemote(Supabase.instance.client, uid);
});

final reviewRemoteProvider = Provider<ReviewRemote>((ref) {
  final uid = ref.watch(userIdProvider).value;
  if (uid == null) throw StateError('No signed-in user');
  return SupabaseReviewRemote(Supabase.instance.client, uid);
});

final workspaceRemoteProvider = Provider<WorkspaceRemote>((ref) {
  final uid = ref.watch(userIdProvider).value;
  if (uid == null) throw StateError('No signed-in user');
  return SupabaseWorkspaceRemote(Supabase.instance.client, uid);
});

final cardsRemoteProvider = Provider<CardsRemote>((ref) {
  final uid = ref.watch(userIdProvider).value;
  if (uid == null) throw StateError('No signed-in user');
  return SupabaseCardsRemote(Supabase.instance.client, uid);
});

final examsRemoteProvider = Provider<ExamsRemote>((ref) {
  final uid = ref.watch(userIdProvider).value;
  if (uid == null) throw StateError('No signed-in user');
  return SupabaseExamsRemote(Supabase.instance.client, uid);
});

final focusRemoteProvider = Provider<FocusRemote>((ref) {
  final uid = ref.watch(userIdProvider).value;
  if (uid == null) throw StateError('No signed-in user');
  return SupabaseFocusRemote(Supabase.instance.client, uid);
});

final structureRemoteProvider = Provider<StructureRemote>((ref) {
  final uid = ref.watch(userIdProvider).value;
  if (uid == null) throw StateError('No signed-in user');
  return SupabaseStructureRemote(Supabase.instance.client, uid);
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final questions = ref.watch(questionsRemoteProvider);
  // A remote that does both jobs (used in tests) is taken as it is.
  final attempts = questions is AttemptsRemote ? questions as AttemptsRemote : ref.watch(attemptsRemoteProvider);
  final review = questions is ReviewRemote ? questions as ReviewRemote : ref.watch(reviewRemoteProvider);
  final workspace = questions is WorkspaceRemote ? questions as WorkspaceRemote : ref.watch(workspaceRemoteProvider);
  return SyncEngine(ref.watch(databaseProvider), questions, attempts: attempts, review: review, workspace: workspace, structure: questions is StructureRemote ? questions as StructureRemote : ref.watch(structureRemoteProvider), cards: questions is CardsRemote ? questions as CardsRemote : ref.watch(cardsRemoteProvider), exams: questions is ExamsRemote ? questions as ExamsRemote : ref.watch(examsRemoteProvider), focus: questions is FocusRemote ? questions as FocusRemote : ref.watch(focusRemoteProvider));
});

class SyncStatus {
  const SyncStatus({this.pending = 0, this.conflicts = 0, this.failed = 0, this.syncing = false, this.offline = false, this.generation = 0});
  final int pending, conflicts, failed, generation;
  final bool syncing, offline;

  SyncStatus copyWith({int? pending, int? conflicts, int? failed, bool? syncing, bool? offline, int? generation}) => SyncStatus(
        pending: pending ?? this.pending,
        conflicts: conflicts ?? this.conflicts,
        failed: failed ?? this.failed,
        syncing: syncing ?? this.syncing,
        offline: offline ?? this.offline,
        generation: generation ?? this.generation,
      );

  /// Short text for the status chip; null when everything is saved.
  String? get label {
    if (syncing) return 'Syncing…';
    if (conflicts > 0) return '$conflicts need${conflicts == 1 ? 's' : ''} your decision';
    if (failed > 0) return '$failed could not be sent';
    if (pending > 0) return offline ? 'Offline: $pending waiting' : '$pending waiting to sync';
    return null;
  }
}

/// Runs the sync engine now, and again later with back-off (2 s, 4 s ... 5 minutes) while the network fails.
class SyncController extends Notifier<SyncStatus> {
  Timer? _timer;
  bool _running = false;
  bool _again = false;
  int _failures = 0;

  @override
  SyncStatus build() {
    ref.onDispose(() => _timer?.cancel());
    Future.microtask(kick);
    return const SyncStatus();
  }

  /// Call after any local write or when the app opens or comes back.
  void kick() {
    _timer?.cancel();
    if (_running) {
      _again = true;
      return;
    }
    _run();
  }

  Future<void> _run() async {
    _running = true;
    state = state.copyWith(syncing: true);
    try {
      do {
        _again = false;
        final engine = ref.read(syncEngineProvider);
        final report = await engine.sync();
        _failures = report.transient ? _failures + 1 : 0;
        state = state.copyWith(offline: report.transient, failed: report.failed);
        if (report.transient) _schedule();
      } while (_again);
    } catch (e, s) {
      errorReporter.report(e, s);
      _failures++;
      state = state.copyWith(offline: false);
      _schedule();
    } finally {
      _running = false;
      final db = ref.read(databaseProvider);
      final pending = await db.pendingChangeCount();
      final conflicts = (await ref.read(syncEngineProvider).conflicts()).length;
      state = state.copyWith(syncing: false, pending: pending, conflicts: conflicts, generation: state.generation + 1);
    }
  }

  void _schedule() {
    final seconds = min(300, pow(2, min(_failures, 9)).toInt());
    _timer?.cancel();
    _timer = Timer(Duration(seconds: seconds), kick);
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncStatus>(SyncController.new);
