/// Port of validateQuestion in src/modules/question-bank/domain/model.ts (core fields).
/// Tested against shared fixtures so the app and the web accept and reject the same questions.

const questionTypeLabels = <String, String>{
  'sba': 'Single best answer',
  'single_choice': 'Single choice',
  'multi_select': 'Multiple select',
  'true_false': 'True or false',
  'fill_blank': 'Fill in the blank',
};

const optionTypes = {'sba', 'single_choice', 'multi_select', 'true_false'};
const optionMin = 2;
const optionMax = 5;
final _blankPattern = RegExp(r'\{\{\d+\}\}');

class Issue {
  const Issue(this.field, this.message);
  final String field;
  final String message;
  @override
  String toString() => '$field: $message';
}

class ValidQuestion {
  const ValidQuestion({
    required this.qtype,
    required this.stem,
    required this.explanation,
    required this.difficulty,
    required this.source,
    required this.answer,
  });
  final String qtype;
  final String stem;
  final String explanation;
  final int? difficulty;
  final String source;
  final Map<String, dynamic> answer;
}

class ValidationResult {
  const ValidationResult.ok(ValidQuestion this.value) : issues = const [];
  const ValidationResult.fail(this.issues) : value = null;
  final ValidQuestion? value;
  final List<Issue> issues;
  bool get isOk => value != null;
}

bool _nonEmpty(Object? s) => s is String && s.trim().isNotEmpty;

List<Issue> _answerIssues(String qtype, String stem, Object? answer) {
  final a = answer is Map ? answer : const {};
  final issues = <Issue>[];
  void bad(String m) => issues.add(Issue('answer', m));

  if (optionTypes.contains(qtype)) {
    final options = a['options'] is List ? (a['options'] as List) : const [];
    final noun = qtype == 'true_false' ? 'statements' : 'options';
    bool text(Object? o) => o is Map && _nonEmpty(o['text']);
    int correct() => options.where((o) => o is Map && o['correct'] == true).length;
    if (options.length < optionMin || options.length > optionMax) {
      bad('Use $optionMin to $optionMax $noun.');
    } else if (!options.every(text)) {
      bad(qtype == 'true_false' ? 'Every statement needs text.' : 'Every option needs text.');
    } else if (qtype == 'multi_select') {
      if (correct() == 0) bad('Mark at least one correct option.');
    } else if (qtype != 'true_false' && correct() != 1) {
      bad('Mark exactly one correct option.');
    }
  } else if (qtype == 'fill_blank') {
    final blanks = a['blanks'] is List ? (a['blanks'] as List) : const [];
    final inStem = _blankPattern.allMatches(stem).length;
    bool okBlank(Object? b) =>
        b is Map && b['accepted'] is List && (b['accepted'] as List).isNotEmpty && (b['accepted'] as List).every(_nonEmpty);
    if (blanks.isEmpty || blanks.length > 10) {
      bad('Add 1 to 10 blanks.');
    } else if (!blanks.every(okBlank)) {
      bad('Every blank needs at least one accepted answer.');
    } else if (inStem != blanks.length) {
      bad('The question has $inStem blank marker(s) like {{1}} but ${blanks.length} answer(s).');
    }
  }
  return issues;
}

Map<String, dynamic> _cleanAnswer(Map<dynamic, dynamic> a) {
  if (a['options'] is List) {
    return {
      'options': [
        for (final o in a['options'] as List)
          {'text': ((o as Map)['text'] as String).trim(), 'correct': o['correct'] == true}
      ]
    };
  }
  return {
    'blanks': [
      for (final b in a['blanks'] as List)
        {
          'accepted': [for (final x in (b as Map)['accepted'] as List) (x as String).trim()]
        }
    ]
  };
}

ValidationResult validateQuestion(Map<String, dynamic> input) {
  final issues = <Issue>[];
  final qtype = input['qtype'];
  if (qtype is! String || !questionTypeLabels.containsKey(qtype)) {
    issues.add(const Issue('qtype', 'Choose a question type.'));
  }
  final stemRaw = input['stem'];
  final stem = stemRaw is String ? stemRaw.trim() : '';
  if (stem.isEmpty) {
    issues.add(const Issue('stem', 'Write the question.'));
  } else if (stem.length > 10000) {
    issues.add(const Issue('stem', 'The question is too long.'));
  }
  final explanation = input['explanation'] is String ? input['explanation'] as String : '';
  if (explanation.length > 10000) issues.add(const Issue('explanation', 'The explanation is too long.'));

  final d = input['difficulty'];
  int? difficulty;
  if (d != null) {
    if (d is! int) {
      issues.add(const Issue('difficulty', 'Difficulty must be a whole number from 1 to 5.'));
    } else if (d < 1) {
      issues.add(const Issue('difficulty', 'Too small: expected number to be >=1'));
    } else if (d > 5) {
      issues.add(const Issue('difficulty', 'Too big: expected number to be <=5'));
    } else {
      difficulty = d;
    }
  }
  final source = input['source'] is String ? (input['source'] as String).trim() : '';
  if (source.length > 200) issues.add(const Issue('source', 'Too big: expected string to have <=200 characters'));

  if (issues.isNotEmpty) return ValidationResult.fail(issues);
  final answerIssues = _answerIssues(qtype as String, stem, input['answer']);
  if (answerIssues.isNotEmpty) return ValidationResult.fail(answerIssues);
  return ValidationResult.ok(ValidQuestion(
    qtype: qtype,
    stem: stem,
    explanation: explanation,
    difficulty: difficulty,
    source: source,
    answer: _cleanAnswer(input['answer'] as Map),
  ));
}
