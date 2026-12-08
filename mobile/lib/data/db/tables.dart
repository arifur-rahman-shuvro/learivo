import 'package:drift/drift.dart';

// Local mirror of the Supabase tables (see docs/android/DATABASE_MAPPING.md).
// One database file per signed-in user, so rows carry no user_id here.
// Core columns only; further columns are added with a schema migration when a feature needs them.
// JSON values are stored as text.

class Questions extends Table {
  TextColumn get id => text()();
  TextColumn get qtype => text()();
  TextColumn get stem => text()();
  TextColumn get explanation => text().nullable()();
  TextColumn get answerSpec => text()();
  IntColumn get difficulty => integer().withDefault(const Constant(3))();
  TextColumn get taxonomyNodeId => text().nullable()();
  TextColumn get source => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  TextColumn get contentHash => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class QuestionVersions extends Table {
  TextColumn get questionId => text()();
  IntColumn get version => integer()();
  TextColumn get snapshot => text()();
  @override
  Set<Column> get primaryKey => {questionId, version};
}

class TaxonomyNodes extends Table {
  TextColumn get id => text()();
  TextColumn get kind => text()();
  TextColumn get name => text()();
  TextColumn get parentId => text().nullable()();
  IntColumn get position => integer().withDefault(const Constant(0))();
  TextColumn get color => text().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class Tags extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  @override
  Set<Column> get primaryKey => {id};
}

class QuestionTags extends Table {
  TextColumn get questionId => text()();
  TextColumn get tagId => text()();
  @override
  Set<Column> get primaryKey => {questionId, tagId};
}

class Collections extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get position => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

class CollectionQuestions extends Table {
  TextColumn get collectionId => text()();
  TextColumn get questionId => text()();
  IntColumn get position => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {collectionId, questionId};
}

class Exams extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  IntColumn get timeLimitSec => integer().nullable()();
  RealColumn get marksCorrect => real().withDefault(const Constant(1))();
  RealColumn get marksWrong => real().withDefault(const Constant(0))();
  BoolColumn get randomize => boolean().withDefault(const Constant(false))();
  TextColumn get rules => text().withDefault(const Constant('[]'))();
  TextColumn get instructions => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class Attempts extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get kind => text()();
  TextColumn get status => text()();
  TextColumn get examId => text().nullable()();
  BoolColumn get instantFeedback => boolean().withDefault(const Constant(false))();
  IntColumn get questionCount => integer()();
  IntColumn get timeLimitSec => integer().nullable()();
  RealColumn get marksCorrect => real().withDefault(const Constant(1))();
  RealColumn get marksWrong => real().withDefault(const Constant(0))();
  RealColumn get score => real().nullable()();
  IntColumn get correctCount => integer().nullable()();
  IntColumn get partialCount => integer().withDefault(const Constant(0))();
  IntColumn get wrongCount => integer().withDefault(const Constant(0))();
  IntColumn get unansweredCount => integer().withDefault(const Constant(0))();
  IntColumn get secondsSpent => integer().withDefault(const Constant(0))();
  DateTimeColumn get startedAt => dateTime().nullable()();
  DateTimeColumn get submittedAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class AttemptItems extends Table {
  TextColumn get id => text()();
  TextColumn get attemptId => text()();
  IntColumn get position => integer()();
  TextColumn get questionId => text().nullable()();
  TextColumn get snapshot => text()();
  TextColumn get response => text().nullable()();
  BoolColumn get flagged => boolean().withDefault(const Constant(false))();
  BoolColumn get isCorrect => boolean().nullable()();
  RealColumn get marks => real().nullable()();
  RealColumn get credit => real().nullable()();
  TextColumn get mistakeReason => text().nullable()();
  IntColumn get seconds => integer().nullable()();
  TextColumn get confidence => text().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class Bookmarks extends Table {
  TextColumn get questionId => text()();
  DateTimeColumn get createdAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {questionId};
}

class Notes extends Table {
  TextColumn get id => text()();
  TextColumn get questionId => text().nullable()();
  TextColumn get title => text().nullable()();
  TextColumn get body => text()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class ReviewCards extends Table {
  TextColumn get questionId => text()();
  TextColumn get state => text().withDefault(const Constant('new'))();
  DateTimeColumn get due => dateTime().nullable()();
  RealColumn get stability => real().nullable()();
  RealColumn get difficulty => real().nullable()();
  IntColumn get reps => integer().withDefault(const Constant(0))();
  IntColumn get lapses => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastReview => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {questionId};
}

class Flashcards extends Table {
  TextColumn get id => text()();
  TextColumn get front => text()();
  TextColumn get back => text()();
  TextColumn get state => text().withDefault(const Constant('new'))();
  DateTimeColumn get due => dateTime().nullable()();
  RealColumn get stability => real().nullable()();
  RealColumn get difficulty => real().nullable()();
  IntColumn get reps => integer().withDefault(const Constant(0))();
  IntColumn get lapses => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastReview => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class GlossaryTerms extends Table {
  TextColumn get id => text()();
  TextColumn get term => text()();
  TextColumn get definition => text()();
  @override
  Set<Column> get primaryKey => {id};
}

class FocusSessions extends Table {
  TextColumn get id => text()();
  TextColumn get kind => text()();
  TextColumn get status => text()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime()();
  IntColumn get focusSeconds => integer()();
  IntColumn get plannedSeconds => integer().nullable()();
  TextColumn get localDay => text()();
  @override
  Set<Column> get primaryKey => {id};
}

/// Small key-value store (settings, sync cursors, cached JSON such as home layout).
class KvEntries extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {key};
}

/// Pending changes waiting to be sent. Never dropped until the server accepts them.
class Outbox extends Table {
  IntColumn get seq => integer().autoIncrement()();
  TextColumn get entity => text()();
  TextColumn get entityId => text()();
  TextColumn get op => text()();
  TextColumn get payload => text()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
}

/// PDF books kept on this phone only (the files are too big for the cloud database, same as the web).
class Books extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get fileName => text()();
  IntColumn get sizeBytes => integer()();
  DateTimeColumn get addedAt => dateTime()();
  DateTimeColumn get openedAt => dateTime().nullable()();

  /// 1-based page where the student stopped.
  IntColumn get lastPage => integer().withDefault(const Constant(1))();

  /// Seconds spent reading this book with the app open (kept on this phone).
  IntColumn get readSeconds => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

/// A page the student marked in a book.
class BookBookmarks extends Table {
  TextColumn get id => text()();
  TextColumn get bookId => text()();
  IntColumn get page => integer()();
  TextColumn get label => text()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

/// Marked text in a book. `rects` is JSON: a list of {x,y,w,h} as fractions of the page.
class BookHighlights extends Table {
  TextColumn get id => text()();
  TextColumn get bookId => text()();
  IntColumn get page => integer()();
  TextColumn get rects => text()();
  TextColumn get quote => text()();
  TextColumn get color => text().withDefault(const Constant('yellow'))();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

