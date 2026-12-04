import 'js_math.dart';

/// Port of src/modules/practice/domain/grading.ts. Tested against shared fixtures.

enum QuestionType { sba, singleChoice, multiSelect, trueFalse, fillBlank }

QuestionType questionTypeFromName(String n) => switch (n) {
      'sba' => QuestionType.sba,
      'single_choice' => QuestionType.singleChoice,
      'multi_select' => QuestionType.multiSelect,
      'true_false' => QuestionType.trueFalse,
      'fill_blank' => QuestionType.fillBlank,
      _ => throw ArgumentError('Unknown question type: $n'),
    };

/// Either option flags (choice and true/false types) or accepted answers per blank.
class AnswerSpec {
  const AnswerSpec.options(List<bool> this.optionCorrect) : blanks = null;
  const AnswerSpec.blanks(List<List<String>> this.blanks) : optionCorrect = null;
  final List<bool>? optionCorrect;
  final List<List<String>>? blanks;

  factory AnswerSpec.fromJson(Map<String, dynamic> j) {
    if (j.containsKey('options')) {
      return AnswerSpec.options([for (final o in j['options'] as List) (o as Map)['correct'] == true]);
    }
    return AnswerSpec.blanks([
      for (final b in j['blanks'] as List) [for (final a in (b as Map)['accepted'] as List) a as String]
    ]);
  }
}

/// What a student answered. Only one of the three fields is used, depending on the question type.
class Response {
  const Response.choices(List<int> this.choices)
      : marks = null,
        blanks = null;
  const Response.marks(List<bool?> this.marks)
      : choices = null,
        blanks = null;
  const Response.blanks(List<String> this.blanks)
      : choices = null,
        marks = null;
  final List<int>? choices;
  final List<bool?>? marks;
  final List<String>? blanks;

  Map<String, dynamic> toJson() {
    if (choices != null) return {'choices': choices};
    if (marks != null) return {'marks': marks};
    return {'blanks': blanks};
  }

  static Response? fromJson(Map<String, dynamic>? j) {
    if (j == null) return null;
    if (j.containsKey('choices')) return Response.choices([for (final c in j['choices'] as List) (c as num).toInt()]);
    if (j.containsKey('marks')) return Response.marks([for (final m in j['marks'] as List) m as bool?]);
    return Response.blanks([for (final b in j['blanks'] as List) b as String]);
  }
}

enum Verdict { correct, partial, wrong, unanswered }

class Outcome {
  const Outcome(this.verdict, this.credit, this.penalty);
  final Verdict verdict;
  final double credit;
  final double penalty;
}

/// Lower-case, collapse spaces, drop trailing punctuation: "Aorta. " matches "aorta".
String normalizeAnswer(String s) => s
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'[.!?,;:]+$'), '')
    .trim();

bool _matches(String given, List<String> accepted) {
  final g = normalizeAnswer(given);
  return g != '' && accepted.any((a) => normalizeAnswer(a) == g);
}

bool isAnswered(Response? r) {
  if (r == null) return false;
  if (r.choices != null) return r.choices!.isNotEmpty;
  if (r.marks != null) return r.marks!.any((m) => m != null);
  return r.blanks!.any((b) => b.trim() != '');
}

double _round4(double n) => jsRound(n * 10000) / 10000;
double _round2(double n) => jsRound(n * 100) / 100;
const _none = Outcome(Verdict.unanswered, 0, 0);

Outcome _outcome(double credit, double penalty) {
  final c = _round4(credit.clamp(0.0, 1.0));
  return Outcome(
    c >= 1
        ? Verdict.correct
        : c > 0
            ? Verdict.partial
            : Verdict.wrong,
    c,
    _round4(penalty > 1 ? 1 : penalty),
  );
}

/// Marks one response. Rules are documented in the web file; fixtures keep both in step.
Outcome grade(QuestionType qtype, AnswerSpec answer, Response? response) {
  if (!isAnswered(response)) return _none;
  final r = response!;
  final flags = answer.optionCorrect;

  if (flags != null && r.choices != null && qtype != QuestionType.trueFalse) {
    final right = {for (var i = 0; i < flags.length; i++) if (flags[i]) i};
    final given = r.choices!.toSet().toList();
    if (qtype == QuestionType.multiSelect) {
      final k = right.length;
      final good = given.where(right.contains).length;
      final bad = given.length - good;
      return _outcome((good - bad) / k, bad / k);
    }
    final ok = given.length == 1 && right.contains(given.first);
    return _outcome(ok ? 1 : 0, ok ? 0 : 1);
  }

  if (flags != null && r.marks != null && qtype == QuestionType.trueFalse) {
    final n = flags.length;
    var good = 0;
    var bad = 0;
    for (var i = 0; i < flags.length; i++) {
      final m = i < r.marks!.length ? r.marks![i] : null;
      if (m == null) continue;
      if (m == flags[i]) {
        good++;
      } else {
        bad++;
      }
    }
    return _outcome(good / n, bad / n);
  }

  final blanks = answer.blanks;
  if (blanks != null && r.blanks != null) {
    var ok = true;
    for (var i = 0; i < blanks.length; i++) {
      final given = i < r.blanks!.length ? r.blanks![i] : '';
      if (!_matches(given, blanks[i])) ok = false;
    }
    return _outcome(ok ? 1 : 0, ok ? 0 : 1);
  }
  return _outcome(0, 1);
}

class Tally {
  const Tally({
    required this.correct,
    required this.partial,
    required this.wrong,
    required this.unanswered,
    required this.score,
    required this.maxScore,
    required this.accuracy,
  });
  final int correct, partial, wrong, unanswered;
  final double score, maxScore, accuracy;
}

/// Marks earned by one question, before the total is kept above zero.
double marksFor(Outcome o, double marksCorrect, double marksWrong) =>
    _round2(o.credit * marksCorrect - o.penalty * marksWrong);

Tally tally(List<Outcome> outcomes, double marksCorrect, double marksWrong) {
  int count(Verdict v) => outcomes.where((o) => o.verdict == v).length;
  final raw = outcomes.fold<double>(0, (sum, o) => sum + o.credit * marksCorrect - o.penalty * marksWrong);
  final answered = outcomes.where((o) => o.verdict != Verdict.unanswered).toList();
  final rounded = _round2(raw);
  return Tally(
    correct: count(Verdict.correct),
    partial: count(Verdict.partial),
    wrong: count(Verdict.wrong),
    unanswered: count(Verdict.unanswered),
    score: rounded > 0 ? rounded : 0,
    maxScore: _round2(outcomes.length * marksCorrect),
    accuracy: answered.isEmpty ? 0 : answered.fold<double>(0, (s, o) => s + o.credit) / answered.length,
  );
}

/// Marks for display: at most two decimals; whole numbers have no decimal point.
String formatMarks(num? n) {
  final v = jsRound((n ?? 0).toDouble() * 100) / 100;
  if (v == 0) return '0';
  if (v == v.truncateToDouble()) return v.toInt().toString();
  return v.toString();
}

/// Percentage of everything the session was worth, so skipped questions count against it.
double percentOfTotal(num? score, int count, num marksEach) {
  final max = count * marksEach.toDouble();
  if (max <= 0) return 0;
  final p = ((score ?? 0).toDouble() / max) * 100;
  return jsRound(p.clamp(0.0, 100.0) * 10) / 10;
}
