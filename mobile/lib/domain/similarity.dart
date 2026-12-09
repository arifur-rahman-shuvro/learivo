/// Finds questions that say the same thing in slightly different words. A port of the web app's
/// `similarity.ts`: changed punctuation or numbering, accents, a word added or dropped, and the same
/// options under a reworded stem. Two stems that differ by a negation or a number never match.
class SimilarityItem {
  const SimilarityItem({required this.id, required this.stem, required this.qtype, required this.options});
  final String id, stem, qtype;

  /// Option texts (or accepted answers for fill-in-the-blank). Empty when there are none.
  final List<String> options;
}

class SimilarMatch {
  const SimilarMatch({required this.kind, required this.score, required this.optionScore, required this.why});

  /// 'exact' or 'near'.
  final String kind;
  final double score;
  final double? optionScore;
  final String why;
}

const _stop = {
  'a', 'an', 'the', 'of', 'in', 'on', 'at', 'to', 'for', 'and', 'or', 'is', 'are', 'was', 'were', 'be', 'been', 'being',
  'which', 'what', 'who', 'whom', 'whose', 'that', 'this', 'these', 'those', 'with', 'by', 'from', 'as', 'it', 'its',
  'into', 'than', 'then', 'there', 'their', 'they', 'he', 'she', 'we', 'you', 'your', 'do', 'does', 'did', 'has', 'have',
  'had', 'can', 'could', 'should', 'would', 'may', 'might', 'will', 'shall', 'following', 'one', 'ones', 'also', //
};

const _negations = {
  'not', 'no', 'none', 'never', 'neither', 'nor', 'except', 'cannot', 'cant', 'false', 'incorrect', 'wrong', 'non',
  'without', 'unlikely', 'least', 'না', 'নয়', 'নেই', 'নন', 'ছাড়া', 'ভুল', //
};

// Dart has no Unicode normalisation, so the common precomposed Latin letters are mapped to their
// base letter, and combining marks (U+0300 to U+036F) are dropped, which is what the web does.
const _accentFrom = 'àáâãäåāăąçćĉċčďèéêëēĕėęěĝğġģĥìíîïĩīĭįĵķĺļľñńņňòóôõöōŏőŕŗřśŝşšţťùúûüũūŭůűųŵýÿŷźżžÀÁÂÃÄÅĀĂĄÇĆĈĊČĎÈÉÊËĒĔĖĘĚĜĞĠĢĤÌÍÎÏĨĪĬĮİĴĶĹĻĽÑŃŅŇÒÓÔÕÖŌŎŐŔŖŘŚŜŞŠŢŤÙÚÛÜŨŪŬŮŰŲŴÝŸŶŹŻŽ';
const _accentTo = 'aaaaaaaaacccccdeeeeeeeeegggghiiiiiiiijklllnnnnoooooooorrrssssttuuuuuuuuuuwyyyzzzAAAAAAAAACCCCCDEEEEEEEEEGGGGHIIIIIIIIIJKLLLNNNNOOOOOOOORRRSSSSTTUUUUUUUUUUWYYYZZZ';

String _stripAccents(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 0x300 && r <= 0x36f) continue;
    final c = String.fromCharCode(r);
    final i = _accentFrom.indexOf(c);
    b.write(i >= 0 && i < _accentTo.length ? _accentTo[i] : c);
  }
  return b.toString();
}

final _leadingNumber = RegExp(r'^\s*(?:q(?:uestion)?\s*)?\d{1,3}\s*[.):-]\s+', unicode: true);
final _punct = RegExp(r'[\p{P}\p{S}]+', unicode: true);
final _spaces = RegExp(r'\s+', unicode: true);

/// Lower case, accents and punctuation removed, leading "1." or "Q2)" numbering dropped.
String canon(String text) => _stripAccents(text)
    .toLowerCase()
    .replaceFirst(_leadingNumber, '')
    .replaceAll(_punct, ' ')
    .replaceAll(_spaces, ' ')
    .trim();

List<String> _tokensOf(String text) => canon(text).split(' ').where((t) => t.isNotEmpty).toList();
List<String> contentTokens(String text) => _tokensOf(text).where((t) => !_stop.contains(t)).toList();

double _jaccard(Set<String> a, Set<String> b) {
  if (a.isEmpty && b.isEmpty) return 1;
  var inter = 0;
  for (final x in a) {
    if (b.contains(x)) inter++;
  }
  return inter / (a.length + b.length - inter);
}

final _digit = RegExp(r'\d');

bool _meaningChanged(List<String> a, List<String> b) {
  final sa = a.toSet(), sb = b.toSet();
  for (final t in sa) {
    if (!sb.contains(t) && (_negations.contains(t) || _digit.hasMatch(t))) return true;
  }
  for (final t in sb) {
    if (!sa.contains(t) && (_negations.contains(t) || _digit.hasMatch(t))) return true;
  }
  return false;
}

double _statementScore(SimilarityItem a, SimilarityItem b) {
  final ca = contentTokens(a.stem), cb = contentTokens(b.stem);
  if (ca.length < 3 || cb.length < 3) return _jaccard(_tokensOf(a.stem).toSet(), _tokensOf(b.stem).toSet());
  return _jaccard(ca.toSet(), cb.toSet());
}

double? _optionScore(SimilarityItem a, SimilarityItem b) {
  if (a.options.isEmpty || b.options.isEmpty) return null;
  return _jaccard(a.options.map(canon).toSet(), b.options.map(canon).toSet());
}

/// How two questions relate, or null when they are different questions.
SimilarMatch? compareQuestions(SimilarityItem a, SimilarityItem b) {
  if (a.qtype != b.qtype) return null;
  final same = canon(a.stem) == canon(b.stem);
  final opts = _optionScore(a, b);
  if (same) {
    return SimilarMatch(
      kind: 'exact',
      score: 1,
      optionScore: opts,
      why: a.stem.trim().toLowerCase() == b.stem.trim().toLowerCase()
          ? 'The same statement.'
          : 'The same statement apart from punctuation, spacing or numbering.',
    );
  }
  if (_meaningChanged(_tokensOf(a.stem), _tokensOf(b.stem))) return null;
  final score = _statementScore(a, b);
  if (score >= 0.8) return SimilarMatch(kind: 'near', score: score, optionScore: opts, why: 'Very similar wording.');
  if (score >= 0.7 && opts != null && opts >= 0.6) {
    return SimilarMatch(kind: 'near', score: score, optionScore: opts, why: 'Similar wording and mostly the same options.');
  }
  if (score >= 0.55 && opts != null && opts >= 0.9 && a.options.length >= 3) {
    return SimilarMatch(kind: 'near', score: score, optionScore: opts, why: 'The same options under a reworded statement.');
  }
  return null;
}

/// Lets a question be compared with a large bank without checking every pair.
class SimilarityIndex {
  SimilarityIndex(this.items) {
    for (var i = 0; i < items.length; i++) {
      final set = contentTokens(items[i].stem).toSet();
      _tokens.add(set);
      for (final t in set) {
        (_postings[t] ??= []).add(i);
      }
    }
  }
  final List<SimilarityItem> items;
  final _postings = <String, List<int>>{};
  final _tokens = <Set<String>>[];

  List<int> _candidates(SimilarityItem q) {
    final mine = contentTokens(q.stem).toSet();
    final counts = <int, int>{};
    for (final t in mine) {
      final list = _postings[t];
      if (list == null || list.length > 300) continue;
      for (final j in list) {
        counts[j] = (counts[j] ?? 0) + 1;
      }
    }
    final need = (((mine.length < 6 ? mine.length : 6) * 0.5).ceil()).clamp(2, 1 << 30);
    final out = <int>[];
    counts.forEach((j, n) {
      final theirs = _tokens[j].length;
      if (n >= (need < theirs ? need : theirs) || mine.length < 3 || theirs < 3) out.add(j);
    });
    return out;
  }

  /// Every item that matches [q], best first. Never returns [q] itself.
  List<({SimilarityItem item, SimilarMatch match})> matches(SimilarityItem q) {
    final found = <({SimilarityItem item, SimilarMatch match})>[];
    for (final j in _candidates(q)) {
      final item = items[j];
      if (item.id == q.id) continue;
      final m = compareQuestions(q, item);
      if (m != null) found.add((item: item, match: m));
    }
    found.sort((x, y) {
      final e = (y.match.kind == 'exact' ? 1 : 0) - (x.match.kind == 'exact' ? 1 : 0);
      if (e != 0) return e;
      return y.match.score.compareTo(x.match.score);
    });
    return found;
  }
}

/// Option texts of a stored answer, for comparison.
List<String> optionTexts(Map<String, dynamic> answer) {
  final o = answer['options'];
  if (o is List) return [for (final x in o) if (x is Map && x['text'] is String) x['text'] as String];
  final b = answer['blanks'];
  if (b is List) {
    return [
      for (final x in b)
        if (x is Map && x['accepted'] is List) for (final a in x['accepted'] as List) if (a is String) a,
    ];
  }
  return [];
}
