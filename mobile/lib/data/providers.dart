import '../domain/ai/ai_client.dart';
import 'ai_settings.dart';
import '../platform/background_tasks.dart';
import '../sync/background_sync.dart';
import 'practice_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/auth_repository.dart';
import 'db/app_database.dart';
import 'attempts_repository.dart';
import 'questions_repository.dart';
import 'review_repository.dart';
import 'import_export_repository.dart';
import 'stats_repository.dart';
import 'structure_repository.dart';
import 'cards_repository.dart';
import 'book_files.dart';
import 'books_repository.dart';
import 'brain_repository.dart';
import 'ink_repository.dart';
import 'duplicates_repository.dart';
import 'exams_repository.dart';
import 'focus_repository.dart';
import 'reminder_service.dart';
import '../platform/notifier.dart';
import 'backup_repository.dart';
import 'coach_service.dart';
import 'workspace_repository.dart';

/// The signed-in user's own database file. Closed when the user signs out or changes.
final databaseProvider = Provider<AppDatabase>((ref) {
  final uid = ref.watch(userIdProvider).value;
  if (uid == null) throw StateError('No signed-in user');
  final db = AppDatabase.forUser(uid);
  ref.onDispose(db.close);
  return db;
});

final questionsRepositoryProvider =
    Provider<QuestionsRepository>((ref) => QuestionsRepository(ref.watch(databaseProvider)));

final attemptsRepositoryProvider =
    Provider<AttemptsRepository>((ref) => AttemptsRepository(ref.watch(databaseProvider)));

final reviewRepositoryProvider =
    Provider<ReviewRepository>((ref) => ReviewRepository(ref.watch(databaseProvider)));

final workspaceRepositoryProvider =
    Provider<WorkspaceRepository>((ref) => WorkspaceRepository(ref.watch(databaseProvider)));

final structureRepositoryProvider =
    Provider<StructureRepository>((ref) => StructureRepository(ref.watch(databaseProvider)));

final importExportRepositoryProvider = Provider<ImportExportRepository>((ref) => ImportExportRepository(
      ref.watch(databaseProvider),
      ref.watch(questionsRepositoryProvider),
      ref.watch(structureRepositoryProvider),
    ));

final inkRepositoryProvider = Provider<InkRepository>((ref) => InkRepository(ref.watch(databaseProvider)));

final brainRepositoryProvider = Provider<BrainRepository>((ref) => BrainRepository(ref.watch(databaseProvider)));

final duplicatesRepositoryProvider = Provider<DuplicatesRepository>((ref) => DuplicatesRepository(
      ref.watch(databaseProvider),
      ref.watch(questionsRepositoryProvider),
      ref.watch(structureRepositoryProvider),
    ));

final statsRepositoryProvider = Provider<StatsRepository>((ref) => StatsRepository(ref.watch(databaseProvider)));

final cardsRepositoryProvider =
    Provider<CardsRepository>((ref) => CardsRepository(ref.watch(databaseProvider)));

final examsRepositoryProvider = Provider<ExamsRepository>(
    (ref) => ExamsRepository(ref.watch(databaseProvider), ref.watch(attemptsRepositoryProvider)));

final practicePickerProvider = Provider<PracticePicker>((ref) => PracticePicker(ref.watch(databaseProvider)));

final booksRepositoryProvider =
    Provider<BooksRepository>((ref) => BooksRepository(ref.watch(databaseProvider), ref.watch(bookFilesProvider)));

final focusRepositoryProvider = Provider<FocusRepository>((ref) => FocusRepository(ref.watch(databaseProvider)));

final reminderServiceProvider = Provider<ReminderService>((ref) => ReminderService(ref.watch(databaseProvider), ref.watch(notifierProvider)));

final coachServiceProvider = Provider<CoachService>((ref) => CoachService(
      db: ref.watch(databaseProvider),
      alerts: ref.watch(notifierProvider),
      workspace: ref.watch(workspaceRepositoryProvider),
      review: ref.watch(reviewRepositoryProvider),
      stats: ref.watch(statsRepositoryProvider),
    ));

final backupRepositoryProvider = Provider<BackupRepository>((ref) => BackupRepository(
      db: ref.watch(databaseProvider),
      importExport: ref.watch(importExportRepositoryProvider),
      workspace: ref.watch(workspaceRepositoryProvider),
      review: ref.watch(reviewRepositoryProvider),
      cards: ref.watch(cardsRepositoryProvider),
      exams: ref.watch(examsRepositoryProvider),
      attempts: ref.watch(attemptsRepositoryProvider),
      structure: ref.watch(structureRepositoryProvider),
    ));

final aiKeyStoreProvider = Provider<AiKeyStore>((ref) => SecureAiKeyStore());

/// How requests reach the AI provider. Tests replace it with a scripted one.
final aiSendProvider = Provider<AiSend>((ref) => sendAiOverHttp);

/// Background sync: the schedule on the phone, and the student's on/off choice.
final backgroundTasksProvider = Provider<BackgroundTasks>((ref) => AndroidBackgroundTasks());

final backgroundSyncProvider = Provider<BackgroundSyncService>((ref) => BackgroundSyncService(ref.watch(databaseProvider), ref.watch(backgroundTasksProvider)));
