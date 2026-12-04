import 'dart:convert';

/// Port of threeWay in src/platform/offline/merge.ts. Maps use the web's field names:
/// qtype, stem, explanation, answer, difficulty, source, institution, examName, examYear, path, tags.
const mergeFields = [
  'stem', 'answer', 'explanation', 'qtype', 'difficulty', 'path', 'tags', 'source', 'institution', 'examName', 'examYear',
];

Object? _canon(Object? v) {
  if (v is Map) {
    final keys = v.keys.map((k) => k.toString()).toList()..sort();
    return {for (final k in keys) k: _canon(v[k])};
  }
  if (v is List) return [for (final x in v) _canon(x)];
  return v;
}

String _norm(String key, Object? v) {
  if (key == 'tags') {
    final t = [for (final x in (v as List)) (x as String).toLowerCase()]..sort();
    return jsonEncode(t);
  }
  return jsonEncode(_canon(v));
}

bool same(String key, Map<String, dynamic> a, Map<String, dynamic> b) => _norm(key, a[key]) == _norm(key, b[key]);

Map<String, dynamic> _clone(Map<String, dynamic> m) => jsonDecode(jsonEncode(m)) as Map<String, dynamic>;

class MergeResult {
  const MergeResult(this.merged, this.clashes);
  final Map<String, dynamic> merged;
  final List<String> clashes;
}

/// Compares the student's offline edit with what is in the account now, field by field, against
/// the version the edit started from. A field changed on one side only is taken from that side.
/// A field changed on both sides, differently, is a clash. Without a starting version, every
/// field that differs is a clash.
MergeResult threeWay(Map<String, dynamic>? base, Map<String, dynamic> mine, Map<String, dynamic> theirs) {
  final merged = _clone(theirs);
  final clashes = <String>[];
  for (final key in mergeFields) {
    if (same(key, mine, theirs)) continue;
    if (base != null && same(key, mine, base)) continue; // only the account changed it
    if (base != null && same(key, theirs, base)) {
      merged[key] = jsonDecode(jsonEncode(mine[key])); // only I changed it
      continue;
    }
    clashes.add(key);
  }
  return MergeResult(merged, clashes);
}
