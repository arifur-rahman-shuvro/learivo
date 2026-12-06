// Port of paper.ts: a printable question paper or exam paper as one self-contained HTML page.
// Tested against pages made by the web code, character for character.
import 'dart:convert';

import 'js_math.dart';

/// A question as the paper needs it.
class PaperQuestion {
  const PaperQuestion({required this.qtype, required this.stem, required this.explanation, required this.answer});
  final String qtype, stem, explanation;

  /// The answer spec: `{options: [{text, correct}]}` or `{blanks: [{accepted: [..]}]}`.
  final Map<String, dynamic> answer;

  factory PaperQuestion.fromRow(String qtype, String stem, String? explanation, String answerSpec) =>
      PaperQuestion(qtype: qtype, stem: stem, explanation: explanation ?? '', answer: jsonDecode(answerSpec) as Map<String, dynamic>);

  List<Map<String, dynamic>> get options =>
      answer['options'] is List ? [for (final o in answer['options'] as List) o as Map<String, dynamic>] : const [];
  bool get hasOptions => answer.containsKey('options');
}

/// What is printed above the questions when the paper is an exam.
class ExamMeta {
  const ExamMeta({required this.instructions, required this.minutes, required this.marksCorrect, required this.marksWrong});
  final String instructions;
  final int? minutes;
  final double marksCorrect, marksWrong;
}

class PaperOptions {
  const PaperOptions({required this.title, required this.key, required this.explanations, this.exam});
  final String title;
  final bool key, explanations;
  final ExamMeta? exam;
}

String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

String _letter(int i) => String.fromCharCode(65 + i);
final _blank = RegExp(r'\{\{\s*\d+\s*\}\}');

const _sectionOrder = ['sba', 'single_choice', 'multi_select', 'true_false', 'fill_blank'];

const _typeLabels = {
  'sba': 'Single best answer',
  'single_choice': 'Single choice',
  'multi_select': 'Multiple select',
  'true_false': 'True or false',
  'fill_blank': 'Fill in the blank',
};

const _directions = {
  'sba': 'Choose the single best answer.',
  'single_choice': 'Choose the one correct answer.',
  'multi_select': 'Choose all the correct answers.',
  'true_false': 'Mark each statement True or False.',
  'fill_blank': 'Write the missing word or words in each blank.',
};

const _choice = {'sba', 'single_choice', 'multi_select'};

String _body(PaperQuestion q, bool grouped, bool withKey) {
  final stem = _esc(q.stem);
  if (q.qtype == 'fill_blank') {
    return '<p class="stem">${_esc(q.stem.replaceAll(_blank, '__________'))}</p>';
  }
  final o = q.options;
  if (q.qtype == 'true_false') {
    final rows = [
      for (var i = 0; i < o.length; i++)
        '<li${withKey ? ' data-ok="${o[i]['correct'] == true ? 'T' : 'F'}"' : ''}><span class="tl">${_letter(i).toLowerCase()}</span><span class="ot">${_esc('${o[i]['text']}')}</span>'
            '<span class="tfs"><b class="bub" data-k="T">T</b><b class="bub" data-k="F">F</b></span></li>'
    ].join();
    return '<p class="stem">$stem</p><ol class="opts tf">$rows</ol>';
  }
  final hint = q.qtype == 'multi_select' && !grouped ? '<p class="hint">Choose all that apply.</p>' : '';
  final rows = [
    for (var i = 0; i < o.length; i++)
      '<li data-k="${_letter(i)}"><b class="bub">${_letter(i)}</b><span class="ot">${_esc('${o[i]['text']}')}</span></li>'
  ].join();
  return '<p class="stem">$stem</p>$hint<ol class="opts">$rows</ol>';
}

/// The answer in a short, printable form.
String answerText(PaperQuestion q) {
  if (q.answer.containsKey('blanks')) {
    final blanks = q.answer['blanks'] as List;
    return [
      for (var i = 0; i < blanks.length; i++)
        '${i + 1}) ${[for (final a in ((blanks[i] as Map)['accepted'] as List? ?? const [])) if ('$a'.isNotEmpty) '$a'].join(' / ')}'
    ].join('   ');
  }
  final o = q.options;
  if (q.qtype == 'true_false') {
    return [for (var i = 0; i < o.length; i++) '${_letter(i).toLowerCase()}) ${o[i]['correct'] == true ? 'True' : 'False'}'].join('   ');
  }
  final s = [for (var i = 0; i < o.length; i++) if (o[i]['correct'] == true) _letter(i)].join(', ');
  return s.isEmpty ? '-' : s;
}

class _Section {
  _Section(this.type, this.questions);
  final String? type;
  final List<PaperQuestion> questions;
}

List<_Section> _sectionsOf(List<PaperQuestion> qs) => [
      for (final t in _sectionOrder)
        if (qs.any((q) => q.qtype == t)) _Section(t, [for (final q in qs) if (q.qtype == t) q])
    ];

const _style = r""":root { --ink: #16243f; --gold: #b7791f; --tint: #eef1f7; --rule: #c4cbdb; --soft: #5b667d; }
@page { size: A4; margin: 18mm 14mm 20mm; @bottom-right { content: "Page " counter(page) " of " counter(pages); font: 9pt system-ui, sans-serif; color: #5b667d; } @bottom-left { content: var(--foot); font: 9pt system-ui, sans-serif; color: #5b667d; } }
* { box-sizing: border-box; -webkit-print-color-adjust: exact; print-color-adjust: exact; }
body { font-family: Georgia, "Times New Roman", "Noto Serif Bengali", "Noto Sans Bengali", "Nirmala UI", Kalpurush, serif; color: #111827; background: #fff; font-size: 12pt; line-height: 1.45; margin: 0; padding: 0 14px 24px; }
.sans, .bar, .chips, .box, .sec, .bub, .cell, .num, .grade { font-family: system-ui, -apple-system, "Segoe UI", Roboto, "Noto Sans Bengali", "Nirmala UI", Kalpurush, sans-serif; }
.bar { position: sticky; top: 0; z-index: 5; display: flex; flex-wrap: wrap; gap: 6px; align-items: center; background: #fff; border-bottom: 1px solid var(--rule); padding: 8px 0; margin: 0 0 10px; font-size: 13px; }
.bar a, .bar button { font: inherit; color: var(--ink); background: var(--tint); border: 1px solid var(--rule); border-radius: 999px; padding: 4px 12px; text-decoration: none; cursor: pointer; min-height: 32px; }
.bar button.go { background: var(--ink); color: #fff; border-color: var(--ink); }
.bar .prog { margin-left: auto; color: var(--soft); }
.cover { background: var(--ink); color: #fff; padding: 18px 22px 16px; border-radius: 6px; border-bottom: 5px solid var(--gold); break-inside: avoid; }
.cover h1 { font-size: 23pt; line-height: 1.15; margin: 0; letter-spacing: .01em; }
.cover .kind { margin: 0 0 6px; font: 600 9.5pt system-ui, sans-serif; color: #e9c46a; }
.chips { display: flex; flex-wrap: wrap; gap: 8px; margin: 14px 0 0; padding: 0; list-style: none; font-size: 10.5pt; }
.chips li { border: 1px solid rgba(255,255,255,.55); border-radius: 999px; padding: 3px 12px; }
.chips b { color: #e9c46a; }
.info { display: grid; grid-template-columns: 2fr 1fr 1fr; gap: 10px; margin: 12px 0; break-inside: avoid; }
.box { border: 1.5px solid var(--ink); border-radius: 5px; padding: 4px 9px 18px; font-size: 8.5pt; color: var(--soft); min-height: 44px; }
.box.score { border-style: dashed; }
.instr { border-left: 5px solid var(--gold); background: var(--tint); padding: 8px 14px; margin: 0 0 14px; font-size: 12pt; white-space: pre-wrap; break-inside: avoid; }
.instr h2 { font: 700 10.5pt system-ui, sans-serif; margin: 0 0 3px; }
.scheme { width: 100%; border-collapse: collapse; margin: 0 0 14px; font: 10pt system-ui, sans-serif; break-inside: avoid; }
.scheme td { border: 1px solid var(--rule); padding: 5px 10px; }
.scheme td:first-child { background: var(--tint); font-weight: 600; width: 34%; }
.sec { display: flex; align-items: center; gap: 12px; margin: 20px 0 10px; padding: 7px 12px; background: var(--tint); border-left: 6px solid var(--ink); border-radius: 0 5px 5px 0; break-after: avoid; break-inside: avoid; }
.sec .ltr { flex: none; width: 30px; height: 30px; border-radius: 50%; background: var(--ink); color: #fff; font-weight: 700; display: grid; place-items: center; }
.sec h3 { margin: 0; font: 700 13pt system-ui, sans-serif; }
.sec p { margin: 0; font: 10.5pt system-ui, sans-serif; color: var(--soft); }
.sec .pts { margin-left: auto; text-align: right; font: 700 10pt system-ui, sans-serif; white-space: nowrap; }
.cols { column-count: 2; column-gap: 12mm; column-rule: 1.5px solid var(--rule); }
.q { display: flex; gap: 9px; break-inside: avoid; margin: 0 0 4px; padding: 7px 0 9px; border-bottom: 1px dotted var(--rule); }
.q .num { flex: none; min-width: 28px; height: 28px; padding: 0 5px; border-radius: 6px; background: var(--ink); color: #fff; font-weight: 700; font-size: 11pt; display: grid; place-items: center; }
.qb { flex: 1; min-width: 0; }
.stem { margin: 2px 0 6px; white-space: pre-wrap; }
.hint { margin: 0 0 6px; font: italic 11pt Georgia, serif; color: var(--soft); }
.opts { list-style: none; margin: 0; padding: 0; display: grid; gap: 4px; }
.opts li { display: flex; gap: 9px; align-items: flex-start; padding: 2px 4px; border-radius: 5px; }
.opts .ot { white-space: pre-wrap; padding-top: 1px; flex: 1; }
.bub { flex: none; width: 24px; height: 24px; border: 1.5px solid var(--ink); border-radius: 50%; display: grid; place-items: center; font-size: 10.5pt; font-weight: 600; color: var(--ink); background: #fff; }
.opts .tl { flex: none; width: 16px; font: 600 11pt system-ui, sans-serif; color: var(--soft); }
.tfs { display: flex; gap: 6px; }
.on .bub, li.on > .bub, .bub.on { background: var(--ink); color: #fff; }
.wait li, .wait .bub { cursor: pointer; }
.q.good { border-color: #2f855a; box-shadow: inset 5px 0 0 #2f855a; }
.q.bad { border-color: #c53030; box-shadow: inset 5px 0 0 #c53030; }
li.right > .bub, .bub.right { background: #2f855a !important; border-color: #2f855a; color: #fff !important; }
li.wrong > .bub, .bub.wrong { background: #c53030 !important; border-color: #c53030; color: #fff !important; }
.work { margin: 18px 0 0; min-height: 52mm; border: 1.5px dashed var(--rule); border-radius: 6px; padding: 6px 12px; font: 9pt system-ui, sans-serif; color: var(--soft); break-inside: avoid; background-image: radial-gradient(#c4cbdb 1px, transparent 1.2px); background-size: 7mm 7mm; }
.keypage { break-before: page; }
.keypage .cover { padding: 14px 22px; }
.keypage .cover h1 { font-size: 19pt; }
.keypage h3 { margin: 18px 0 8px; font: 700 11.5pt system-ui, sans-serif; color: var(--ink); border-bottom: 2px solid var(--gold); padding-bottom: 3px; break-after: avoid; }
.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(34mm, 1fr)); gap: 6px; }
.cell { display: flex; align-items: center; gap: 8px; border: 1px solid var(--rule); border-radius: 5px; padding: 4px 8px; break-inside: avoid; font-size: 12pt; }
.cell.wide { grid-column: span 2; }
.cell b { flex: none; min-width: 24px; height: 24px; display: grid; place-items: center; border-radius: 5px; background: var(--ink); color: #fff; font-size: 9.5pt; }
.cell span { font-weight: 700; }
.whypage { break-before: page; }
.whypage li { margin: 0 0 8px; break-inside: avoid; }
.whypage .ans { font: 700 10pt system-ui, sans-serif; color: var(--ink); }
.why { display: block; white-space: pre-wrap; font-size: 12pt; color: #374151; }
@media screen { body { max-width: 820px; margin: 0 auto; background: #f3f4f8; padding: 0 14px 40px; } .page { background: #fff; padding: 4px 4px 8px; } .keypage, .whypage { margin-top: 28px; padding-top: 14px; border-top: 3px dashed var(--rule); } .q.live:hover { border-color: var(--ink); } }
@media print { .bar, .noprint { display: none !important; } body { background: #fff; padding: 0; max-width: none; font-size: 10pt; line-height: 1.4; }
  .instr, .cell { font-size: 10pt; } .why { font-size: 9.5pt; } .hint { font-size: 9.5pt; } .opts { gap: 2px; } .stem { margin: 1px 0 4px; }
  .q { padding: 5px 0 7px; gap: 7px; } .q .num { min-width: 22px; height: 22px; font-size: 9.5pt; } .bub { width: 20px; height: 20px; font-size: 9pt; } .opts .tl { font-size: 9.5pt; } .opts li { gap: 7px; padding: 1px 3px; } }
@media screen and (max-width: 640px) { .cols { column-count: 1; column-rule: 0; } }
@media (max-width: 520px) { .info { grid-template-columns: 1fr; } .cover h1 { font-size: 18pt; } .sec { flex-wrap: wrap; } }""";
const _script = r"""(function () {
  var d = document, qs = function (s, r) { return Array.prototype.slice.call((r || d).querySelectorAll(s)); };
  var body = d.body, checking = false, ready = body.getAttribute("data-check") === "1";
  var qsAll = qs(".q.live");
  function clear() { qs(".on,.right,.wrong,.good,.bad").forEach(function (e) { e.classList.remove("on", "right", "wrong", "good", "bad"); }); checking = false; body.classList.add("wait"); }
  function progress() {
    var done = qsAll.filter(function (q) { return q.querySelector(".on"); }).length;
    var p = d.getElementById("prog"); if (p) p.textContent = done + " of " + qsAll.length + " answered";
  }
  body.classList.add("wait");
  qsAll.forEach(function (q) {
    var multi = q.getAttribute("data-multi") === "1";
    qs(".opts li", q).forEach(function (li) {
      if (q.getAttribute("data-tf") === "1") {
        qs(".bub", li).forEach(function (b) { b.addEventListener("click", function () {
          if (checking) return; var on = b.classList.contains("on");
          qs(".bub", li).forEach(function (x) { x.classList.remove("on"); }); if (!on) b.classList.add("on"); progress(); }); });
      } else li.addEventListener("click", function () {
        if (checking) return; var on = li.classList.contains("on");
        if (!multi) qs(".opts li", q).forEach(function (x) { x.classList.remove("on"); });
        li.classList.toggle("on", !on); progress(); });
    });
  });
  var chk = d.getElementById("check"), rst = d.getElementById("reset");
  if (rst) rst.addEventListener("click", function () { clear(); progress(); });
  if (chk && ready) chk.addEventListener("click", function () {
    qs(".right,.wrong,.good,.bad").forEach(function (e) { e.classList.remove("right", "wrong", "good", "bad"); }); checking = true; var good = 0;
    qsAll.forEach(function (q) {
      var ok = true;
      if (q.getAttribute("data-tf") === "1") {
        qs(".opts li", q).forEach(function (li) {
          var want = li.getAttribute("data-ok"), pick = qs(".bub.on", li)[0];
          if (!pick || pick.getAttribute("data-k") !== want) ok = false;
          qs(".bub", li).forEach(function (b) { if (b.getAttribute("data-k") === want) b.classList.add("right"); else if (b.classList.contains("on")) b.classList.add("wrong"); });
        });
      } else {
        var want = (q.getAttribute("data-ok") || "").split(",");
        qs(".opts li", q).forEach(function (li) {
          var k = li.getAttribute("data-k"), isRight = want.indexOf(k) >= 0, picked = false;
          picked = li.classList.contains("on");
          if (isRight !== picked) ok = false;
          li.classList.remove("on");
          if (isRight) li.classList.add("right"); else if (picked) li.classList.add("wrong");
        });
      }
      q.classList.add(ok ? "good" : "bad"); if (ok) good++;
    });
    var p = d.getElementById("prog"); if (p) p.textContent = good + " of " + qsAll.length + " correct";
  });
  progress();
})();""";

String _plural(int n, String w) => '$n $w${n == 1 ? '' : 's'}';

String _marks(double n) {
  final v = jsRound(n * 100) / 100;
  return v == v.truncateToDouble() ? v.toInt().toString() : v.toString();
}

/// Text for a CSS string (the page footer), so it can never end the style block or the string.
String _cssText(String s) => s
    .replaceAllMapped(RegExp(r'[\\"]'), (m) => '\\${m[0]}')
    .replaceAll('<', r'\3c ')
    .replaceAll(RegExp(r'[\r\n]+'), ' ');

String _chips(int count, ExamMeta m) =>
    '<ul class="chips"><li><b>$count</b> ${count == 1 ? 'question' : 'questions'}</li>'
    '<li>Total marks: <b>${_marks(count * m.marksCorrect)}</b></li>'
    '<li>${m.minutes != null && m.minutes != 0 ? 'Time: <b>${m.minutes} minutes</b>' : '<b>No time limit</b>'}</li></ul>';

String _schemeTable(ExamMeta m) {
  final wrong = m.marksWrong > 0 ? '${_marks(m.marksWrong)} deducted for each wrong answer' : 'No marks are lost for a wrong answer';
  return '<table class="scheme"><tr><td>Each correct answer</td><td>${_marks(m.marksCorrect)} ${m.marksCorrect == 1 ? 'mark' : 'marks'}</td></tr>'
      '<tr><td>Wrong answers</td><td>$wrong.</td></tr></table>';
}

/// A complete, self-contained page that prints cleanly. Everything typed by the student is escaped.
String paperHtml(List<PaperQuestion> questions, PaperOptions opts) {
  final trimmed = opts.title.trim();
  final title = trimmed.isEmpty ? 'Question paper' : trimmed;
  final exam = opts.exam;
  final secs = exam != null ? _sectionsOf(questions) : [_Section(null, [...questions])];
  final ordered = [for (final s in secs) ...s.questions];
  var n = 0;
  String item(PaperQuestion q, bool grouped) {
    final i = ++n;
    final live = _choice.contains(q.qtype) || q.qtype == 'true_false';
    final ok = q.hasOptions ? [for (var k = 0; k < q.options.length; k++) if (q.options[k]['correct'] == true) _letter(k)] : <String>[];
    final String attrs;
    if (live) {
      attrs = ' live" id="q$i"${q.qtype == 'multi_select' ? ' data-multi="1"' : ''}'
          '${q.qtype == 'true_false' ? ' data-tf="1"' : opts.key ? ' data-ok="${ok.join(',')}"' : ''}';
    } else {
      attrs = '" id="q$i"';
    }
    return '<section class="q$attrs><span class="num">$i</span><div class="qb">${_body(q, grouped, opts.key)}</div></section>';
  }

  final marksEach = exam != null ? _marks(exam.marksCorrect) : '';
  final items = [
    for (var i = 0; i < secs.length; i++)
      () {
        final s = secs[i];
        final qs = '<div class="cols">${[for (final q in s.questions) item(q, s.type != null)].join('\n')}</div>';
        if (s.type == null) return qs;
        return '<div class="sec" id="s$i"><span class="ltr">${_letter(i)}</span><div><h3>Section ${_letter(i)}: ${_esc(_typeLabels[s.type]!)}</h3>'
            '<p>${_esc(_directions[s.type]!)}</p></div><span class="pts">${_plural(s.questions.length, 'question')}<br>$marksEach each</span></div>\n$qs';
      }()
  ].join('\n');

  final nav = secs.length > 1 && exam != null ? [for (var i = 0; i < secs.length; i++) '<a href="#s$i">Section ${_letter(i)}</a>'].join() : '';
  final bar = '<nav class="bar noprint" aria-label="Paper tools">$nav'
      '${opts.key ? '<button type="button" class="go" id="check">Check my answers</button>' : ''}'
      '<button type="button" id="reset">Clear</button><span class="prog" id="prog" aria-live="polite"></span></nav>';

  const info = '<div class="info"><div class="box">Name</div><div class="box">Roll / ID</div><div class="box">Date</div></div>';
  final kind = exam != null ? 'Exam paper' : 'Question paper';
  final cover = '<header class="cover"><p class="kind">$kind</p><h1>${_esc(title)}</h1>'
      '${exam != null ? _chips(questions.length, exam) : '<ul class="chips"><li><b>${questions.length}</b> ${questions.length == 1 ? 'question' : 'questions'}</li></ul>'}'
      '</header>';
  final instr = exam != null && exam.instructions.trim().isNotEmpty ? '<div class="instr"><h2>Instructions</h2>${_esc(exam.instructions)}</div>' : '';
  final work = exam != null ? '<div class="work">Rough work</div>' : '';

  String cell(PaperQuestion q, int i) =>
      '<div class="cell${q.qtype == 'true_false' || q.qtype == 'fill_blank' ? ' wide' : ''}"><b>$i</b><span>${_esc(answerText(q))}</span></div>';
  var k = 0;
  final keyBody = [
    for (var i = 0; i < secs.length; i++)
      (secs[i].type == null ? '' : '<h3>Section ${_letter(i)}: ${_esc(_typeLabels[secs[i].type]!)}</h3>') +
          '<div class="grid">${[for (final q in secs[i].questions) cell(q, ++k)].join()}</div>'
  ].join();
  final key = opts.key
      ? '<main class="keypage"><header class="cover"><p class="kind">For the teacher</p><h1>Answer key</h1><ul class="chips"><li>${_esc(title)}</li></ul></header>$keyBody</main>'
      : '';
  var w = 0;
  final why = opts.key && opts.explanations
      ? [
          for (final q in ordered)
            () {
              final i = ++w;
              return q.explanation.trim().isNotEmpty
                  ? '<li value="$i"><span class="ans">Q$i: ${_esc(answerText(q))}</span><span class="why">${_esc(q.explanation)}</span></li>'
                  : '';
            }()
        ].join()
      : '';
  final whyPage = why.isNotEmpty
      ? '<main class="whypage"><header class="cover"><p class="kind">For the teacher</p><h1>Explanations</h1><ul class="chips"><li>${_esc(title)}</li></ul></header><ol style="list-style:none;padding:0;margin-top:14px">$why</ol></main>'
      : '';

  return '<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${_esc(title)}</title>'
      '<style>:root{--foot:"${_cssText(title)}"}\n$_style\n</style></head>'
      '<body data-check="${opts.key ? 1 : 0}">$bar<main class="page">$cover$info$instr${exam != null ? _schemeTable(exam) : ''}$items$work</main>$key$whyPage<script>\n$_script\n</script></body></html>';
}
