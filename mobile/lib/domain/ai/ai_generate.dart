import 'dart:convert';

import '../import_export.dart';
import '../prompt_builder.dart';
import 'ai_client.dart';
import 'ai_providers.dart';

/// Writing questions with the student's own AI, ported from the web (modules/ai/generate.ts).
/// Whatever comes back still goes through the import preview, so nothing is saved unseen.

class Generated {
  const Generated(this.text, this.retried, this.asked);
  final String text;

  /// True when the first reply was unreadable and the AI was asked once more.
  final bool retried;
  final int asked;
}

Future<Generated> generateQuestions(AiConfig cfg, PromptSpec spec, AiSend send, [AskOptions opts = const AskOptions()]) async {
  final asked = spec.mode == 'create' ? (spec.count < 1 ? 1 : (spec.count > batchSize ? batchSize : spec.count)) : batchSize;
  final prompt = buildPrompt(spec.copyWith(count: asked));
  final first = await askAi(cfg, prompt, send, opts);
  final rep = analyzeImport(first, 'json', <String>{});
  if (rep.ok && rep.rows.isNotEmpty) return Generated(first, false, asked);

  final why = rep.ok ? rep.errors.take(10).map((e) => '- Question ${e.row}: ${e.message}').join('\n') : rep.message!;
  final second = await askAi(cfg, '$prompt\n\nYour last reply could not be used:\n$why\n\nReply again with the complete, corrected JSON only.', send, opts);
  return Generated(second, true, asked);
}

class PlanItem {
  const PlanItem(this.point, this.questions);
  final String point;
  final int questions;
}

/// Reads the AI's coverage plan. Null when it cannot be used. The total is capped at [coverageMax].
List<PlanItem>? parsePlan(String text) {
  final fenced = RegExp(r'```[a-zA-Z]*[ \t]*\r?\n?([\s\S]*?)```').firstMatch(text);
  final body = (fenced?.group(1) ?? text).trim();
  final from = body.indexOf('{');
  final to = body.lastIndexOf('}');
  if (from < 0 || to <= from) return null;
  Object? data;
  try {
    data = jsonDecode(body.substring(from, to + 1));
  } catch (_) {
    return null;
  }
  final list = data is Map ? data['plan'] : null;
  if (list is! List) return null;
  final plan = <PlanItem>[];
  var total = 0;
  for (final raw in list.take(30)) {
    if (raw is! Map) continue;
    final p = raw['point'];
    final point = p is String ? (p.trim().length > 120 ? p.trim().substring(0, 120) : p.trim()) : '';
    final q = raw['questions'];
    final double n = q is num ? q.toDouble() : (q is String ? (double.tryParse(q.trim()) ?? double.nan) : (q is bool ? (q ? 1.0 : 0.0) : 0.0));
    if (point.isEmpty || n.isNaN || n.isInfinite || n.round() < 1) continue;
    final r = n.round();
    final questions = r > 5 ? 5 : r;
    if (total + questions > coverageMax) break;
    plan.add(PlanItem(point, questions));
    total += questions;
  }
  return plan.isEmpty ? null : plan;
}

Future<List<PlanItem>> planCoverage(AiConfig cfg, PromptSpec spec, AiSend send, [AskOptions opts = const AskOptions()]) async {
  final prompt = buildPlanPrompt(spec);
  final first = parsePlan(await askAi(cfg, prompt, send, opts));
  if (first != null) return first;
  final second = parsePlan(await askAi(cfg, '$prompt\n\nYour last reply could not be used. Reply again with the JSON only.', send, opts));
  if (second != null) return second;
  throw const AiError('other', 'The AI did not give a usable plan of what to cover. Try again.');
}

/// Groups plan points into batches of at most [batchSize] questions, keeping the plan order.
List<List<PlanItem>> planBatches(List<PlanItem> plan) {
  final batches = <List<PlanItem>>[];
  var current = <PlanItem>[];
  var size = 0;
  for (final item in plan) {
    if (size + item.questions > batchSize && current.isNotEmpty) {
      batches.add(current);
      current = [];
      size = 0;
    }
    current.add(item);
    size += item.questions;
  }
  if (current.isNotEmpty) batches.add(current);
  return batches;
}

class Progress {
  const Progress({this.phase, required this.batch, required this.batches, required this.have});

  /// "plan" while the AI decides what to cover, otherwise "write".
  final String? phase;
  final int batch, batches, have;
}

class GeneratedMany {
  const GeneratedMany({required this.text, required this.retried, required this.asked, required this.wanted, required this.stoppedBecause});
  final String text;
  final bool retried;
  final int asked, wanted;

  /// Set when a later batch failed: the earlier questions are still returned.
  final String? stoppedBecause;
}

/// Writes more than one batch of questions, one request per batch. Each request lists the statements already
/// written so the AI does not repeat them. If a later batch fails, what was collected is kept.
Future<GeneratedMany> generateMany(AiConfig cfg, PromptSpec spec, AiSend send,
    {AskOptions opts = const AskOptions(), void Function(Progress)? onProgress}) async {
  final auto = spec.mode == 'create' && spec.autoCount;
  List<List<PlanItem>>? plan;
  if (auto) {
    onProgress?.call(const Progress(phase: 'plan', batch: 0, batches: 0, have: 0));
    plan = planBatches(await planCoverage(cfg, spec, send, opts));
  }
  final wanted = plan != null
      ? plan.expand((b) => b).fold<int>(0, (n, i) => n + i.questions)
      : spec.mode == 'create'
          ? (spec.count < 1 ? 1 : (spec.count > 200 ? 200 : spec.count))
          : batchSize;
  final batches = plan != null ? plan.length : (wanted / batchSize).ceil();
  final records = <Map<String, dynamic>>[];
  var retried = false;
  String? stoppedBecause;

  for (var b = 0; b < batches; b++) {
    onProgress?.call(Progress(phase: 'write', batch: b + 1, batches: batches, have: records.length));
    final part = plan?[b];
    final count = part != null
        ? part.fold<int>(0, (n, i) => n + i.questions)
        : (batchSize < wanted - records.length ? batchSize : wanted - records.length);
    final cover = part != null
        ? 'Write exactly these questions, the number for each point in brackets:\n${part.map((i) => '- ${i.point} (${i.questions})').join('\n')}'
        : '';
    final recent = records.length > 60 ? records.sublist(records.length - 60) : records;
    final earlier = recent.map((r) {
      final stem = (r['stem'] ?? '').toString();
      return '- ${stem.length > 90 ? stem.substring(0, 90) : stem}';
    }).join('\n');
    final note = [
      spec.extra,
      cover,
      earlier.isEmpty ? '' : 'Do not repeat or reword any of these questions already written:\n$earlier',
    ].where((x) => x.trim().isNotEmpty).join('\n');
    try {
      final out = await generateQuestions(cfg, spec.copyWith(count: count, autoCount: false, extra: note), send, opts);
      retried = retried || out.retried;
      final file = parseImportFile(out.text, 'json');
      if (!file.ok) throw AiError('other', file.message!);
      records.addAll(file.records.map((r) => r.raw));
    } catch (e) {
      if (records.isEmpty) rethrow;
      stoppedBecause = e is AiError ? e.message : 'A later batch failed.';
      break;
    }
  }
  return GeneratedMany(text: jsonEncode(records), retried: retried, asked: records.length, wanted: wanted, stoppedBecause: stoppedBecause);
}
