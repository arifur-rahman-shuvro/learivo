// Port of the exam rules in src/modules/practice/domain/session.ts and the builder's checks.
import 'dart:math';

/// One rule: take [count] questions from a subject (or from everything when [nodeId] is null).
class ExamRule {
  const ExamRule(this.nodeId, this.count);
  final String? nodeId;
  final int count;

  Map<String, dynamic> toJson() => {'nodeId': nodeId, 'count': count};
  static ExamRule fromJson(Map<String, dynamic> j) => ExamRule(j['nodeId'] as String?, (j['count'] as num).toInt());
}

class RuleCheck {
  const RuleCheck(this.rule, this.available, this.short);
  final ExamRule rule;
  final int available;
  final bool short;
}

/// How many questions each rule can really get. Rules are drawn in order from the pool.
List<RuleCheck> checkRules(List<ExamRule> rules, List<String> pool, bool Function(String? nodeId, String id) inside) {
  final used = <String>{};
  return [
    for (final rule in rules)
      () {
        final free = [for (final id in pool) if (!used.contains(id) && inside(rule.nodeId, id)) id];
        used.addAll(free.take(rule.count));
        return RuleCheck(rule, free.length, free.length < rule.count);
      }()
  ];
}

/// Draws question ids for an exam by its rules. Never repeats a question.
List<String> drawByRules(
  List<ExamRule> rules,
  List<String> pool,
  bool Function(String? nodeId, String id) inside, [
  Random? rng,
]) {
  final r = rng ?? Random();
  final used = <String>{};
  final picked = <String>[];
  for (final rule in rules) {
    final free = [for (final id in pool) if (!used.contains(id) && inside(rule.nodeId, id)) id]..shuffle(r);
    final take = free.take(rule.count).toList();
    used.addAll(take);
    picked.addAll(take);
  }
  return picked;
}

const maxExamQuestions = 500;

/// The web builder's checks. Returns null when the exam can be saved.
String? examProblem(String title, List<ExamRule> rules) {
  if (title.trim().isEmpty) return 'Give the exam a title.';
  if (title.trim().length > 120) return 'The title is too long (120 characters at most).';
  if (rules.isEmpty || rules.any((r) => r.count < 1)) return 'Add at least one rule that takes 1 or more questions.';
  if (rules.fold<int>(0, (n, r) => n + r.count) > maxExamQuestions) return 'An exam can have at most 500 questions.';
  return null;
}
