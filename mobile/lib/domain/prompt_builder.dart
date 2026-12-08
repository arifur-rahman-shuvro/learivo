import 'dart:convert';

/// The AI prompt maker, ported from the web (promptBuilder.ts). The prompts must match the web's
/// character for character, which test/domain/prompt_builder_fixtures_test.dart checks.

/// What the student fills in to get a ready-to-paste prompt for an AI chat.
class PromptSpec {
  const PromptSpec({
    this.mode = 'create',
    this.subject = '',
    this.chapter = '',
    this.topic = '',
    this.subtopic = '',
    this.examName = '',
    this.institution = '',
    this.examYear = '',
    this.source = '',
    this.tags = '',
    this.types = const [],
    this.difficulty,
    this.count = 20,
    this.autoCount = false,
    this.coverage = 'standard',
    this.explanation = 'short',
    this.questionLanguage = 'English',
    this.explanationLanguage = 'English',
    this.level = '',
    this.optionCount = 5,
    this.style = 'exam',
    this.extra = '',
    this.material = '',
  });

  /// "create" (the AI writes new questions) or "convert" (the AI copies questions from files or photos).
  final String mode;
  final String subject, chapter, topic, subtopic, examName, institution, examYear, source;

  /// Comma separated.
  final String tags;

  /// sba, single_choice, multi_select, true_false, fill_blank. Empty means a mix of all five.
  final List<String> types;

  /// 1 to 5, or null for "mixed" (the AI judges each question).
  final int? difficulty;
  final int count;
  final bool autoCount;

  /// key, standard or complete (when the AI decides the number).
  final String coverage;

  /// none, short or detailed.
  final String explanation;
  final String questionLanguage, explanationLanguage, level;

  /// 2 to 5, or null for "auto".
  final int? optionCount;

  /// exam, recall or scenario.
  final String style;
  final String extra, material;

  PromptSpec copyWith({
    String? mode,
    String? subject,
    String? chapter,
    String? topic,
    String? subtopic,
    String? examName,
    String? institution,
    String? examYear,
    String? source,
    String? tags,
    List<String>? types,
    int? difficulty,
    bool clearDifficulty = false,
    int? count,
    bool? autoCount,
    String? coverage,
    String? explanation,
    String? questionLanguage,
    String? explanationLanguage,
    String? level,
    int? optionCount,
    bool clearOptionCount = false,
    String? style,
    String? extra,
    String? material,
  }) =>
      PromptSpec(
        mode: mode ?? this.mode,
        subject: subject ?? this.subject,
        chapter: chapter ?? this.chapter,
        topic: topic ?? this.topic,
        subtopic: subtopic ?? this.subtopic,
        examName: examName ?? this.examName,
        institution: institution ?? this.institution,
        examYear: examYear ?? this.examYear,
        source: source ?? this.source,
        tags: tags ?? this.tags,
        types: types ?? this.types,
        difficulty: clearDifficulty ? null : (difficulty ?? this.difficulty),
        count: count ?? this.count,
        autoCount: autoCount ?? this.autoCount,
        coverage: coverage ?? this.coverage,
        explanation: explanation ?? this.explanation,
        questionLanguage: questionLanguage ?? this.questionLanguage,
        explanationLanguage: explanationLanguage ?? this.explanationLanguage,
        level: level ?? this.level,
        optionCount: clearOptionCount ? null : (optionCount ?? this.optionCount),
        style: style ?? this.style,
        extra: extra ?? this.extra,
        material: material ?? this.material,
      );

  /// Reads the shape the web uses (difficulty and optionCount may be "mixed" / "auto").
  factory PromptSpec.fromJson(Map<String, dynamic> j) {
    int? numOrNull(Object? v) => v is num ? v.toInt() : null;
    String str(String k, String d) => j[k] is String ? j[k] as String : d;
    return PromptSpec(
      mode: str('mode', 'create'),
      subject: str('subject', ''),
      chapter: str('chapter', ''),
      topic: str('topic', ''),
      subtopic: str('subtopic', ''),
      examName: str('examName', ''),
      institution: str('institution', ''),
      examYear: str('examYear', ''),
      source: str('source', ''),
      tags: str('tags', ''),
      types: [for (final t in (j['types'] as List? ?? const [])) t as String],
      difficulty: numOrNull(j['difficulty']),
      count: numOrNull(j['count']) ?? 20,
      autoCount: j['autoCount'] == true,
      coverage: str('coverage', 'standard'),
      explanation: str('explanation', 'short'),
      questionLanguage: str('questionLanguage', 'English'),
      explanationLanguage: str('explanationLanguage', 'English'),
      level: str('level', ''),
      optionCount: numOrNull(j['optionCount']),
      style: str('style', 'exam'),
      extra: str('extra', ''),
      material: str('material', ''),
    );
  }
}

/// The most pasted text a prompt carries, so one request stays within what AI services accept.
const materialMax = 12000;

/// Most questions per reply; long answers get cut off by chat tools.
const batchSize = 25;

/// The most questions the AI may decide on for one topic.
const coverageMax = 120;

const promptTypes = <({String id, String label})>[
  (id: 'sba', label: 'Single best answer (SBA)'),
  (id: 'single_choice', label: 'Single choice'),
  (id: 'multi_select', label: 'Multiple answer'),
  (id: 'true_false', label: 'True / False (several statements)'),
  (id: 'fill_blank', label: 'Fill in the blank'),
];

const coverageLevels = <({String id, String label, String hint})>[
  (id: 'key', label: 'Key points', hint: 'Only what real exams test again and again'),
  (id: 'standard', label: 'Standard', hint: 'Everything a student is expected to know'),
  (id: 'complete', label: 'Complete', hint: 'Every testable point, including the rare ones'),
];

String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

List<String> _tagList(String s) {
  final seen = <String>{};
  for (final part in s.split(RegExp(r'[,;]'))) {
    final t = _clean(part);
    if (t.isNotEmpty) seen.add(t);
  }
  return seen.take(20).toList();
}

String _json(Object? v) => jsonEncode(v);

List<String> _coverageRules(PromptSpec spec) {
  final depth = {
    'key': 'KEY POINTS: only the high-yield points that real exams test repeatedly. For a normal topic that is usually about 10 to 25 questions.',
    'standard': 'STANDARD: every point a student is expected to know, weighted by how much real exams test it. For a normal topic that is usually about 25 to 60 questions.',
    'complete': 'COMPLETE: every testable point, including the less common ones. For a normal topic that is usually about 50 to 120 questions.',
  }[spec.coverage];
  return [
    'COVERAGE (you decide the number of questions, I do not):',
    '- Depth: $depth',
    '- The ranges are only a guide. A narrow topic needs fewer questions and a broad one more. Never pad to reach a number, and never leave out a testable point to stay short.',
    '- Hard limit: $coverageMax questions in total.',
    '- Weight by exam importance: a point that exams test often or heavily gets more questions (up to 5), a minor point gets one. Stay inside the topic I named.',
  ];
}

/// The prompt that asks the AI only for the coverage plan.
String buildPlanPrompt(PromptSpec spec) {
  final about = [spec.subject, spec.chapter, spec.topic, spec.subtopic].map(_clean).where((s) => s.isNotEmpty).join(' > ');
  final level = _clean(spec.level);
  final exam = _clean(spec.examName);
  return [
    'You are planning exam questions for a private question bank about: ${about.isEmpty ? 'the topic I give you' : about}${level.isNotEmpty ? ', at the level of: $level' : ''}${exam.isNotEmpty ? ', for the exam: $exam' : ''}.',
    'Do not write any questions yet. List every sub-topic or learning point of this topic that the exam can test, and how many questions each deserves.',
    ..._coverageRules(spec),
    '',
    'Reply with JSON only, in one code block, in exactly this shape (at most 30 items):',
    '{"plan": [{"point": "Blood supply of the heart", "questions": 3}]}',
    'Each point is a short phrase. Each "questions" is a whole number from 1 to 5.',
  ].join('\n');
}

List<String> _autoRules() => [
      'PLAN, QUALITY AND LIMITS (these rules stay in force for every reply, including after I say "continue"):',
      '- First reply only: before the code block write PLAN: then a numbered list (at most 30 lines) of every testable point, each with the number of questions you will write for it, then TOTAL: and the total. Do not write the plan again later.',
      '- Then write the first batch in the code block: the first questions of the plan in order, never more than $batchSize in any reply. Then STOP. Do not carry on past the limit even if you could.',
      '- Quality beats quantity. Before you include a question, check it: the facts are correct, exactly one option is clearly best, the wrong options are plausible, the stem is clear, and it is not a repeat. Never pad.',
      '- Do not let quality fall in later batches: the last question must be as good as the first. Never repeat or rephrase an earlier question.',
      '- After each code block add one line: NOTE: Batch done, questions A to B of TOTAL. Say continue for the next batch.',
      '- When I say "continue", write only the next batch (at most $batchSize) from the plan, then stop and add the same NOTE line.',
      '- After the last batch add COVERAGE: and one line per plan point with the number of questions written. If any point was left out or cut short, say which and why. Then write nothing more unless I ask.',
    ];

/// The lines that describe the shared details every question must carry.
List<String> _context(PromptSpec spec) {
  final rows = <(String, String)>[
    ('subject', _clean(spec.subject)),
    ('chapter', _clean(spec.chapter)),
    ('topic', _clean(spec.topic)),
    ('subtopic', _clean(spec.subtopic)),
    ('institution', _clean(spec.institution)),
    ('exam_name', _clean(spec.examName)),
    ('exam_year', _clean(spec.examYear)),
    ('source', _clean(spec.source)),
  ];
  final out = [for (final (k, v) in rows) if (v.isNotEmpty) '- "$k": ${_json(v)}'];
  final tags = _tagList(spec.tags);
  out.add(tags.isNotEmpty
      ? '- "tags": ${_json(tags)} (use exactly these tags and add no others)'
      : '- "tags": [] (I gave no tags: write an empty list and never invent tags)');
  if (spec.difficulty != null) out.add('- "difficulty": ${spec.difficulty}');
  return out;
}

Object _yearValue(String year) {
  final n = num.tryParse(year);
  if (n == null || n == 0 || n.isNaN) return year;
  return n is double && n == n.truncateToDouble() ? n.toInt() : n;
}

String _example(PromptSpec spec) {
  final shared = <String, Object?>{};
  if (_clean(spec.subject).isNotEmpty) shared['subject'] = _clean(spec.subject);
  if (_clean(spec.chapter).isNotEmpty) shared['chapter'] = _clean(spec.chapter);
  if (_clean(spec.topic).isNotEmpty) shared['topic'] = _clean(spec.topic);
  if (_clean(spec.subtopic).isNotEmpty) shared['subtopic'] = _clean(spec.subtopic);
  if (_clean(spec.institution).isNotEmpty) shared['institution'] = _clean(spec.institution);
  if (_clean(spec.examName).isNotEmpty) shared['exam_name'] = _clean(spec.examName);
  if (_clean(spec.examYear).isNotEmpty) shared['exam_year'] = _yearValue(_clean(spec.examYear));
  if (_clean(spec.source).isNotEmpty) shared['source'] = _clean(spec.source);
  final tags = _tagList(spec.tags);
  final diff = spec.difficulty ?? 3;
  final n = spec.optionCount ?? 4;
  final sba = <String, Object?>{
    'type': 'sba',
    'stem': 'Question text',
    'options': [
      for (var i = 0; i < n; i++) {'text': 'Option ${String.fromCharCode(65 + i)}', 'correct': i == 1},
    ],
    if (spec.explanation != 'none') 'explanation': 'Why the answer is right',
    'difficulty': diff,
    ...shared,
    'tags': tags,
  };
  return const JsonEncoder.withIndent('  ').convert([sba]);
}

String _optionRule(PromptSpec spec) =>
    spec.optionCount == null ? 'between 2 and 5 options (4 or 5 is usual)' : 'EXACTLY ${spec.optionCount} options';

List<String> _typeRules(PromptSpec spec) {
  final allowed = spec.types.isNotEmpty ? spec.types : [for (final t in promptTypes) t.id];
  final lines = ['"type" must be one of: ${allowed.join(', ')}.'];
  if (spec.types.isEmpty || allowed.length > 1) lines.add('Use a sensible mix of these types.');
  final opt = allowed.where((t) => t != 'fill_blank').toList();
  if (opt.isNotEmpty) {
    lines.add('Every ${opt.join(', ')} question has ${_optionRule(spec)}, each with "text" and "correct" (true or false).');
  }
  if (allowed.contains('sba') || allowed.contains('single_choice')) {
    lines.add('sba and single_choice: exactly ONE option has "correct": true.');
  }
  if (allowed.contains('multi_select')) {
    lines.add('multi_select: one or more options are correct (usually 2 or 3). Never mark every option correct.');
  }
  if (allowed.contains('true_false')) {
    lines.add('true_false: "stem" is a short lead-in (for example "Heart has-") and the options are statements. Set "correct": true for each statement that is TRUE and false for each that is FALSE. Mix true and false statements.');
  }
  if (allowed.contains('fill_blank')) {
    lines.add('fill_blank: write {{1}}, {{2}} in the stem where the blanks go and give "blanks": [["answer for 1", "other accepted spelling"], ["answer for 2"]]. No "options".');
  }
  return lines;
}

String _languageLine(PromptSpec spec) {
  final q = _clean(spec.questionLanguage).isEmpty ? 'English' : _clean(spec.questionLanguage);
  final e = _clean(spec.explanationLanguage).isEmpty ? q : _clean(spec.explanationLanguage);
  return spec.explanation == 'none'
      ? 'Write the questions and options in $q.'
      : 'Write the questions and options in $q, and the explanations in $e.';
}

String _explanationRule(PromptSpec spec) {
  if (spec.explanation == 'none') return 'Leave "explanation" out.';
  return spec.explanation == 'short'
      ? 'Give every question an "explanation" of one or two sentences saying why the answer is right.'
      : 'Give every question a detailed "explanation": why the answer is right, why the main wrong options are wrong, and one point worth remembering.';
}

List<String> _styleRules(PromptSpec spec) {
  if (spec.style == 'recall') {
    return ['- STYLE: direct questions only. Short stems that ask for a fact, a name, a value, a site, a cause, a feature, a classification or a mechanism. Do NOT write patient cases or long scenarios.'];
  }
  if (spec.style == 'scenario') {
    return ['- STYLE: at least two thirds of the questions present a short scenario, case, data or problem and ask what follows from it. Keep the rest as direct questions.'];
  }
  return [
    '- STYLE: EXAM SIMULATION. Write the questions the way the REAL exam named above (or, if none is named, the real professional exam for this level and subject) writes them. First decide from the exam name, institution, level and subject what that exam is really like, then follow it:',
    '  * Exams that are almost entirely clinical vignettes (for example UKMLA AKT and PLAB 1: single best answer, age, sex, presentation, findings, then the most likely diagnosis, the next best step or the best management, guided by current UK guidance such as NICE; USMLE Step 1 and Step 2 CK; MRCP Part 1): make nearly every question a vignette of that kind.',
    '  * Exams that are mostly direct (for example Bangladesh MBBS professional exams in the basic science years: short stems, true/false items with several statements, single best answer): make about 60 to 70 percent direct questions such as "The nerve supply of ... is", "Drug of choice for ...", "Investigation of choice in ...", "Characteristic feature of ...", "Normal value of ..."; about 20 to 30 percent short application with one or two lines of data; and at most 10 percent full cases (almost none in anatomy, physiology or biochemistry).',
    '  * Mixed exams (for example final professional, NEET-PG, INI-CET, FCPS part 1): roughly half direct or short-application and half clinical cases, leaning clinical for clinical subjects.',
    '  * Use the question formats that exam really uses, within the allowed types: for example UKMLA AKT and PLAB 1 are single best answer only, so use sba and no other type; Bangladesh MBBS papers use true/false items with several statements as well as single best answer. This overrides the general advice to mix types.',
    '  * If you are not sure what the exam is like, use a balanced mix and add one line after the code block starting with NOTE: saying what you assumed. Do not guess a style silently.',
    '  * Set the depth to the exam level: a first-year paper tests core facts and mechanisms, a final or licensing paper tests integration, management and judgement. Never write below or above that level, except as the difficulty rule below says.',
    '  * Vary the wording: do not start more than two questions in a row the same way. "All of the following are true EXCEPT" and "Which of the following is NOT ..." are normal exam wording; use them for at most one question in six, with NOT or EXCEPT in capitals.',
    '  * Never claim that a question was in a past paper.',
  ];
}

List<String> _qualityRules(PromptSpec spec) {
  final rules = <String>[
    '',
    'QUALITY STANDARD',
    'Write like an experienced examiner who sets real papers for this exam, not like a textbook summary.',
    '- One question tests one clear point. The stem holds every fact needed, so a well-prepared student can answer without seeing the options.',
    ..._styleRules(spec),
    '- End the stem with a clear question or instruction, or a lead-in that the options complete.',
    '- Every question has ONE defensible correct answer that a standard textbook or guideline supports. Do not invent facts, numbers, drug doses, names or studies. If you are not sure of an answer, either leave that question out and say why in the NOTE line.',
    '- Wrong options (distractors) must be plausible to a student who half-knows the topic: real, related concepts that are wrong for this exact case. Make them similar in length, wording and detail to the correct option. Do not make the correct option the longest or most detailed one.',
    '- No clues: no grammar that gives the answer away, no repeated words from the stem only in the correct option, no overlapping or duplicate options, no "all of the above", "none of the above", "always" or "never". Put the correct option in a different position from question to question.',
    "- Cover the topic widely: no two questions may test the same point or give away each other's answer. Spread them across the subtopics.",
  ];
  if (spec.difficulty == null) {
    rules.add(spec.style == 'exam'
        ? '- Difficulty mix: most questions (about 65%) at the normal difficulty of the real exam at this level, about 15% easier openers, and about 20% clearly harder than that: the kind that separate the top candidates (several steps of reasoning, close distractors, an unusual presentation of a common topic), never obscure trivia. Rate each question 1 to 5 relative to this exam level, where 3 is the exam\'s normal level.'
        : '- Difficulty mix: about 20% easy (1 to 2), 50% medium (3), 30% hard (4 to 5). Hard means needs reasoning or several steps, not obscure trivia.');
  }
  if (spec.types.isEmpty || spec.types.contains('true_false')) {
    rules.add('- True/false: every statement must be clearly true or clearly false on its own, with no "depends". Mix true and false statements; do not make them all the same.');
  }
  if (spec.types.isEmpty || spec.types.contains('multi_select')) {
    rules.add('- Multiple answer: judge each option separately; each must be clearly correct or clearly wrong.');
  }
  if (spec.types.isEmpty || spec.types.contains('fill_blank')) {
    rules.add('- Fill in the blank: blank out a key term or value, not a trivial word. Each blank has a short answer (one to three words) and list common accepted spellings.');
  }
  if (spec.explanation != 'none') {
    rules.add('- The explanation must agree with the marked answer and teach the point; never write an explanation that supports a different option.');
  }
  if (RegExp('bangla|bengali|বাংলা', caseSensitive: false).hasMatch('${spec.questionLanguage} ${spec.explanationLanguage}')) {
    rules.add('- Write natural, exam-style Bangla. Keep standard technical terms in English where students normally use the English term.');
  }
  rules.addAll([
    '',
    'BEFORE YOU REPLY, CHECK EVERY QUESTION',
    '1. Is the marked answer really correct, and is every other option really wrong?',
    '2. Could a strong student argue for a second answer? If yes, rewrite the question or remove it.',
    '3. Is it a duplicate or near-duplicate of another question in this reply? If yes, replace it.',
    '4. Is the JSON valid: straight double quotes, no trailing commas, no line breaks inside text values (use a space), no markdown inside values?',
  ]);
  return rules;
}

List<String> _batchRules(int total) {
  final first = total < batchSize ? total : batchSize;
  final rules = <String>[
    'QUALITY AND LIMITS (these rules stay in force for every reply, including after I say "continue"):',
    '- Write exactly $first question${first == 1 ? '' : 's'} in this reply, never more than $batchSize in any reply. Then STOP. Do not carry on past the limit even if you could.',
    '- Quality beats quantity. Before you include a question, check it: the facts are correct, exactly one option is clearly best, the wrong options are plausible, the stem is clear, and it is not a repeat. If you cannot write a good question, write fewer and say why in the NOTE line. Never pad.',
    '- Do not let quality fall in later batches: the last question must be as good as the first. Cover different sub-topics and angles, and never repeat or rephrase an earlier question.',
  ];
  if (total > batchSize) {
    rules.addAll([
      '- I need $total questions in total, delivered in batches of $batchSize. After each reply add one line after the code block: NOTE: Batch done, questions A to B of $total. Say continue for the next batch.',
      '- When I say "continue", write only the next batch (at most $batchSize), then stop and add the same NOTE line. When all $total are done, add: NOTE: All $total questions done. Write nothing more unless I ask.',
    ]);
  } else {
    rules.add('- After the code block add one line: NOTE: Done. Write nothing more unless I ask.');
  }
  return rules;
}

/// The full prompt, ready to paste. Everything the student typed is quoted as plain text, never run.
String buildPrompt(PromptSpec spec) {
  final lines = <String>[];
  final level = _clean(spec.level);
  final count = spec.count == 0 ? 1 : spec.count.clamp(1, 200);
  final auto = spec.mode == 'create' && spec.autoCount;

  if (spec.mode == 'create') {
    final about = [_clean(spec.subject), _clean(spec.chapter), _clean(spec.topic), _clean(spec.subtopic)].where((s) => s.isNotEmpty).join(' > ');
    lines.add('You are helping me build a private question bank. Write ${auto ? 'exam-style questions' : '$count exam-style questions'}${about.isNotEmpty ? ' about: $about' : ''}${level.isNotEmpty ? ', at the level of: $level' : ''}.');
    if (auto) lines.addAll(['', ..._coverageRules(spec), '']);
    lines.add('If I attached notes, pages or photos, base the questions on them. Otherwise use well-established textbook knowledge only.');
  } else {
    lines.add('I attached photos, screenshots, PDF pages or pasted text that contain exam questions. Copy ALL of them into the format below. Do not write new questions.');
    if (level.isNotEmpty) lines.add('The questions are for: $level.');
    lines.addAll([
      "Keep each question's wording and option order exactly as in the source. Fix only clear typing or scanning mistakes.",
      'Go through the pages in order and do not skip any question.',
    ]);
  }

  final ctx = _context(spec);
  if (ctx.isNotEmpty) lines.addAll(['', 'Put these exact values on EVERY question:', ...ctx]);

  lines.addAll(['', 'RULES', '- ${_languageLine(spec)}', ..._typeRules(spec).map((r) => '- $r')]);
  lines.add('- ${_explanationRule(spec)}');
  if (spec.difficulty == null) lines.add('- Give each question a "difficulty" from 1 (easy) to 5 (hard).');

  if (spec.mode == 'create') {
    lines.addAll(_qualityRules(spec));
  } else {
    lines.addAll([
      '- If the source shows the answer key, use it. If it does not, work out the most likely answer yourself and list its question number in a NOTE line after the code block (NOTE: answer worked out by me for questions 3, 7), because you must not add tags.',
      spec.optionCount == null
          ? '- Keep the number of options the source has (2 to 5). Do not add or remove options.'
          : '- If a question has fewer than ${spec.optionCount} options, add plausible options to reach exactly ${spec.optionCount} and list its question number in the NOTE line (options added). If it has more, keep the correct option(s) and the ${spec.optionCount} most plausible in total, and list its question number in the NOTE line (options removed).',
      '- My app cannot store pictures. If a question depends on a picture, diagram or graph, describe what it shows in words inside the question, starting with "[Picture: " and ending with "]".',
      '- True/false is several statements under one lead-in. If the source has single statements, group related ones under a short lead-in.',
    ]);
  }
  if (_clean(spec.extra).isNotEmpty) lines.add('- Also: ${_clean(spec.extra)}');

  final trimmed = spec.material.trim();
  final material = trimmed.length > materialMax ? trimmed.substring(0, materialMax) : trimmed;
  if (material.isNotEmpty) {
    lines.addAll([
      '',
      'SOURCE MATERIAL',
      spec.mode == 'create'
          ? 'Write the questions only from the text between the two lines of dashes. Do not add facts that are not in it. If it does not hold enough for the number I asked for, write fewer.'
          : 'The questions to copy are in the text between the two lines of dashes.',
      '-----',
      material,
      '-----',
    ]);
  }

  lines.addAll([
    '',
    'OUTPUT',
    auto
        ? 'Reply with the PLAN (first reply only), then one list of question objects in a single code block, in exactly this shape:'
        : 'Reply with JSON only: one list of question objects in a single code block, in exactly this shape:',
    _example(spec),
    '',
    ...(auto
        ? _autoRules()
        : spec.mode == 'create'
            ? _batchRules(count)
            : ['Put at most $batchSize questions in one reply. If there are more, stop after $batchSize and I will say "continue".']),
    'TAGS: use only the tags I listed above, exactly as written. Never add, invent or suggest any other tag (no topic tags, no difficulty tags, no "ai" tags). If I listed none, "tags" is an empty list.',
    'Do not add any text inside the JSON. If you skipped or could not read something, add one line starting with NOTE: after the code block.',
  ]);
  return lines.join('\n');
}

/// What to send back to the AI when some questions failed the check.
String buildFixPrompt(Iterable<({int row, String message})> errors) {
  final byRow = <int, List<String>>{};
  for (final e in errors) {
    byRow.putIfAbsent(e.row, () => []).add(e.message);
  }
  final rows = byRow.keys.toList()..sort();
  final lines = [
    for (final row in rows.take(100)) '- Question $row: ${byRow[row]!.toSet().join(' ')}',
  ];
  return [
    'My app rejected these questions from your last answer:',
    ...lines,
    '',
    'Fix only these questions. Keep every other detail the same.',
    'Reply with JSON only: a list containing just the corrected question objects, in the same format as before, in one code block.',
    'Remember: sba, single_choice, multi_select and true_false need 2 to 5 options with "text" and "correct"; sba and single_choice have exactly one correct option; fill_blank uses {{1}} in the stem and a "blanks" list.',
  ].join('\n');
}
