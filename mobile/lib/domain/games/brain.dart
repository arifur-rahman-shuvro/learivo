import '../grading.dart';

/// Brain Gym: quick games built from the student's own questions. A port of the web app's
/// `brain/items.ts` and `brain/run.ts`, compared with it through a fixture (seeded shuffles).

/// A question as the games need it.
class BrainQuestion {
  const BrainQuestion({
    required this.id,
    required this.qtype,
    required this.stem,
    required this.explanation,
    required this.path,
    this.options = const [],
    this.blanks = const [],
  });
  final String id, qtype, stem, explanation;

  /// Subject, then chapter, and so on. Empty when the question has no subject.
  final List<String> path;

  /// For the option types: the options and which are marked right.
  final List<({String text, bool correct})> options;

  /// For fill in the blank: the accepted answers of each blank, the first one being the main answer.
  final List<List<String>> blanks;
}

/// One thing to answer: a prompt and a few options, exactly one of them right.
class Item {
  const Item({
    required this.key,
    required this.prompt,
    required this.options,
    required this.correct,
    required this.explanation,
    required this.area,
    this.note,
    this.noteAbove = false,
  });
  final String key, prompt, explanation, area;
  final String? note;

  /// Show the note above the prompt (the question a statement belongs to) instead of below it.
  final bool noteAbove;
  final List<String> options;
  final int correct;

  Item withKey(String k) => Item(
        key: k,
        prompt: prompt,
        options: options,
        correct: correct,
        explanation: explanation,
        area: area,
        note: note,
        noteAbove: noteAbove,
      );
}

String areaOf(List<String> path, [int depth = 2]) {
  final s = path.take(depth).join(' › ');
  return s.isEmpty ? 'Unclassified' : s;
}

List<T> shuffle<T>(List<T> list, double Function() rnd) {
  final a = [...list];
  for (var i = a.length - 1; i > 0; i--) {
    final j = (rnd() * (i + 1)).floor();
    final t = a[i];
    a[i] = a[j];
    a[j] = t;
  }
  return a;
}

bool _distinct(List<String> texts) => {for (final t in texts) normalizeAnswer(t)}.length == texts.length;

/// Single best answer and single choice questions, with their options shuffled.
List<Item> choiceItems(List<BrainQuestion> qs, double Function() rnd) {
  final out = <Item>[];
  for (final q in qs) {
    if (q.qtype != 'sba' && q.qtype != 'single_choice') continue;
    final opts = q.options;
    if (opts.length < 2 || opts.where((o) => o.correct).length != 1) continue;
    if (!_distinct([for (final o in opts) o.text])) continue;
    final order = shuffle(opts, rnd);
    out.add(Item(
      key: q.id,
      prompt: q.stem,
      options: [for (final o in order) o.text],
      correct: order.indexWhere((o) => o.correct),
      explanation: q.explanation,
      area: areaOf(q.path),
    ));
  }
  return out;
}

const trueFalse = ['True', 'False'];

/// Statements to judge as true or false: each statement of a true/false question, and one true and
/// one false claim from each choice question (the stem with the right option, then with a wrong one).
List<Item> statementItems(List<BrainQuestion> qs, double Function() rnd) {
  final out = <Item>[];
  void make(BrainQuestion q, int i, String prompt, String? note, bool truth, {bool noteAbove = false}) {
    out.add(Item(
      key: '${q.id}:$i',
      prompt: prompt,
      note: note,
      noteAbove: noteAbove,
      options: trueFalse,
      correct: truth ? 0 : 1,
      explanation: q.explanation,
      area: areaOf(q.path),
    ));
  }

  for (final q in qs) {
    final opts = q.options;
    if (opts.isEmpty && q.qtype != 'true_false') continue;
    if (q.qtype == 'true_false') {
      for (var i = 0; i < opts.length; i++) {
        make(q, i, opts[i].text, q.stem, opts[i].correct, noteAbove: true);
      }
    } else if (q.qtype == 'sba' || q.qtype == 'single_choice') {
      final right = opts.indexWhere((o) => o.correct);
      final wrong = [for (var i = 0; i < opts.length; i++) if (!opts[i].correct) i];
      if (right < 0 || wrong.isEmpty) continue;
      final w = wrong[(rnd() * wrong.length).floor()];
      make(q, right, q.stem, 'Answer: ${opts[right].text}', true);
      make(q, w, q.stem, 'Answer: ${opts[w].text}', false);
    }
  }
  return out;
}

// ---------- fill the gap ----------

const blankMark = '_____';

String _escapeRegex(String s) => s.replaceAllMapped(RegExp(r'[.*+?^${}()|[\]\\]'), (m) => '\\${m[0]}');

List<String> _sentencesOf(String text) => [
      for (final p in text.split(RegExp(r'(?<=[.!?])\s+')))
        if (p.trim().length >= 30 && p.trim().length <= 240) p.trim(),
    ];

RegExp _word(String t) => RegExp('\\b${_escapeRegex(t)}\\b', caseSensitive: false);

/// Sentences with one key word hidden, and the word to pick back. From fill in the blank questions
/// (one blank hidden at a time) and from explanations that mention a glossary term (the term is
/// hidden). The other choices come from the student's own answers and terms.
List<Item> gapItems(List<BrainQuestion> qs, List<String> glossary, double Function() rnd) {
  final out = <Item>[];
  final seen = <String>{};
  final blankAnswers = [
    for (final q in qs)
      for (final b in q.blanks)
        if (b.isNotEmpty && b.first.isNotEmpty) b.first,
  ];
  final terms = <String>[];
  for (final g in glossary) {
    final t = g.trim();
    if (t.length >= 3 && !terms.contains(t)) terms.add(t);
  }

  void push(String key, String prompt, String right, List<String> pool, BrainQuestion q) {
    final distinctPool = <String>[];
    for (final p in pool) {
      if (!distinctPool.contains(p) && normalizeAnswer(p) != normalizeAnswer(right)) distinctPool.add(p);
    }
    final wrong = shuffle(distinctPool, rnd).take(3).toList();
    if (wrong.length < 2 || seen.contains(prompt)) return;
    seen.add(prompt);
    final options = shuffle([right, ...wrong], rnd);
    out.add(Item(
      key: key,
      prompt: prompt,
      options: options,
      correct: options.indexOf(right),
      explanation: q.explanation,
      area: areaOf(q.path),
    ));
  }

  for (final q in qs) {
    if (q.qtype == 'fill_blank' && q.blanks.isNotEmpty) {
      for (var i = 0; i < q.blanks.length; i++) {
        final right = q.blanks[i].isEmpty ? null : q.blanks[i].first;
        if (right == null || right.isEmpty) continue;
        var prompt = q.stem;
        for (var j = 0; j < q.blanks.length; j++) {
          final other = q.blanks[j].isEmpty || q.blanks[j].first.isEmpty ? blankMark : q.blanks[j].first;
          prompt = prompt.replaceAll('{{${j + 1}}}', j == i ? blankMark : other);
        }
        push('${q.id}:b$i', prompt, right, blankAnswers, q);
      }
    }
    if (terms.length >= 3 && q.explanation.isNotEmpty) {
      var n = 0;
      for (final s in _sentencesOf(q.explanation)) {
        String? term;
        for (final t in terms) {
          if (_word(t).hasMatch(s)) {
            term = t;
            break;
          }
        }
        if (term == null) continue;
        final shown = _word(term).firstMatch(s)!.group(0)!;
        final others = [for (final t in terms) if (!_word(t).hasMatch(s)) t];
        push('${q.id}:g${n++}', s.replaceFirst(_word(term), blankMark), shown, others, q);
      }
    }
  }
  return out;
}

// ---------- weak spot boss ----------

/// The boss made of the whole bank, for a bank where no single topic has enough questions.
const allTopics = 'All your questions';

class BossChoice {
  const BossChoice(this.area, this.accuracy, this.answered, this.questions);
  final String area;

  /// Share right in past sessions, or null when there is no history for it yet.
  final double? accuracy;
  final int answered, questions;
}

/// The areas a student could fight, weakest first (see the web app's `bossChoices`). [stats] holds the
/// accuracy per subject and chapter from finished sessions.
List<BossChoice> bossChoices(
  List<BrainQuestion> qs,
  List<({String name, int correct, int total})> stats, {
  int minAnswers = 3,
  int minQuestions = 4,
  int max = 3,
}) {
  final count = <String, int>{};
  for (final it in choiceItems(qs, () => 0.5)) {
    count[it.area] = (count[it.area] ?? 0) + 1;
  }
  final rows = <BossChoice>[];
  count.forEach((area, n) {
    if (n < minQuestions) return;
    final matching = stats.where((x) => x.name == area);
    final st = matching.isEmpty ? null : matching.first;
    rows.add(BossChoice(area, st != null && st.total >= minAnswers ? st.correct / st.total : null, st?.total ?? 0, n));
  });
  int byName(BossChoice a, BossChoice b) => a.area.compareTo(b.area);
  final known = rows.where((r) => r.accuracy != null).toList()
    ..sort((a, b) {
      final x = a.accuracy!.compareTo(b.accuracy!);
      if (x != 0) return x;
      final y = b.answered.compareTo(a.answered);
      return y != 0 ? y : byName(a, b);
    });
  final unknown = rows.where((r) => r.accuracy == null).toList()
    ..sort((a, b) {
      final x = b.questions.compareTo(a.questions);
      return x != 0 ? x : byName(a, b);
    });
  final out = [...known, ...unknown].take(max).toList();
  final all = count.values.fold<int>(0, (a, b) => a + b);
  final rest = count.values.any((n) => n >= minQuestions);
  if (!rest && all >= minQuestions) out.add(BossChoice(allTopics, null, 0, all));
  return out;
}

// ---------- the run ----------

/// How a round is scored and when it ends: 'streak', 'boss' (with [hp] and [hearts]) or 'count' (with [limit]).
class Rules {
  const Rules.streak()
      : kind = 'streak',
        hp = 0,
        hearts = 0,
        limit = 0;
  const Rules.boss({this.hp = 10, this.hearts = 3})
      : kind = 'boss',
        limit = 0;
  const Rules.count(this.limit)
      : kind = 'count',
        hp = 0,
        hearts = 0;
  final String kind;
  final int hp, hearts, limit;
}

const bossComboAt = 3;

class RunState {
  const RunState({
    required this.items,
    this.index = 0,
    this.right = 0,
    this.wrong = 0,
    this.streak = 0,
    this.best = 0,
    this.hp = 0,
    this.hearts = 0,
    this.picked,
    this.over = false,
    this.won = false,
  });
  final List<Item> items;
  final int index, right, wrong, streak, best, hp, hearts;

  /// The option chosen for the current item, until Next.
  final int? picked;
  final bool over, won;

  RunState copy({int? index, int? right, int? wrong, int? streak, int? best, int? hp, int? hearts, int? picked, bool clearPicked = false, bool? over, bool? won}) =>
      RunState(
        items: items,
        index: index ?? this.index,
        right: right ?? this.right,
        wrong: wrong ?? this.wrong,
        streak: streak ?? this.streak,
        best: best ?? this.best,
        hp: hp ?? this.hp,
        hearts: hearts ?? this.hearts,
        picked: clearPicked ? null : (picked ?? this.picked),
        over: over ?? this.over,
        won: won ?? this.won,
      );
}

/// A boss fight needs enough items to finish even if the pool is small, so a small pool repeats.
List<Item> bossItems(List<Item> pool, {int hp = 10, int hearts = 3}) {
  final need = hp + hearts - 1;
  final out = <Item>[];
  for (var i = 0; out.length < need && pool.isNotEmpty; i++) {
    out.add(pool[i % pool.length].withKey('${pool[i % pool.length].key}#$i'));
  }
  return out;
}

RunState startRun(List<Item> items, Rules rules) => RunState(
      items: items,
      hp: rules.kind == 'boss' ? rules.hp : 0,
      hearts: rules.kind == 'boss' ? rules.hearts : 0,
      over: items.isEmpty,
    );

Item? currentItem(RunState s) => s.index < s.items.length ? s.items[s.index] : null;

/// The most items a round will ask.
int totalItems(RunState s, Rules rules) => rules.kind == 'count' ? (rules.limit < s.items.length ? rules.limit : s.items.length) : s.items.length;

/// Answers the current item. Does nothing if it is already answered or the round is over.
RunState pickAnswer(RunState s, int choice, Rules rules) {
  final item = currentItem(s);
  if (item == null || s.picked != null || s.over || choice < 0 || choice >= item.options.length) return s;
  final ok = choice == item.correct;
  var right = s.right, wrong = s.wrong, streak = s.streak, best = s.best, hp = s.hp, hearts = s.hearts;
  if (ok) {
    right++;
    streak++;
    if (streak > best) best = streak;
    if (rules.kind == 'boss') {
      // Three right in a row, and every hit after that does double damage.
      final left = hp - (streak > bossComboAt ? 2 : 1);
      hp = left < 0 ? 0 : left;
    }
  } else {
    wrong++;
    streak = 0;
    if (rules.kind == 'boss') hearts = hearts - 1 < 0 ? 0 : hearts - 1;
  }
  final last = s.index + 1 >= totalItems(s, rules);
  final over = switch (rules.kind) {
    'streak' => !ok || last,
    'boss' => hp == 0 || hearts == 0 || last,
    _ => last,
  };
  final won = rules.kind == 'boss' ? hp == 0 : (rules.kind == 'streak' ? ok && last : false);
  return s.copy(picked: choice, right: right, wrong: wrong, streak: streak, best: best, hp: hp, hearts: hearts, over: over, won: won);
}

/// Moves to the next item. Stays on the last one once the round is over.
RunState advanceRun(RunState s) => s.picked == null || s.over ? s : s.copy(index: s.index + 1, clearPicked: true);

/// What a round scored, for the result line and for saving the best.
int runScore(RunState s, Rules rules) => rules.kind == 'streak' ? s.best : s.right;
