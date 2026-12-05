// Port of src/modules/workspace/domain/cards.ts: flashcard and glossary rules.
// Tested against fixtures made by the web code.

const frontMax = 2000, backMax = 5000, termMax = 80, definitionMax = 2000;

/// What the student wrote on a flashcard, cleaned. Throws [FormatException] with the web's message.
({String front, String back}) cleanFlashcard(String front, String back) {
  final f = front.trim();
  final b = back.trim();
  if (f.isEmpty) throw const FormatException('Write the front of the card.');
  if (b.isEmpty) throw const FormatException('Write the back of the card.');
  if (f.length > frontMax) throw const FormatException('The front is too long.');
  if (b.length > backMax) throw const FormatException('The back is too long.');
  return (front: f, back: b);
}

({String term, String definition}) cleanTerm(String term, String definition) {
  final t = term.trim();
  final d = definition.trim();
  if (t.isEmpty) throw const FormatException('Write the term.');
  if (d.isEmpty) throw const FormatException('Write what the term means.');
  if (t.length > termMax) throw const FormatException('The term is too long.');
  if (d.length > definitionMax) throw const FormatException('The definition is too long.');
  return (term: t, definition: d);
}

class Term {
  const Term(this.id, this.term, this.definition);
  final String id, term, definition;
}

/// Terms sorted for display, ignoring case.
List<Term> sortTerms(List<Term> terms) =>
    [...terms]..sort((a, b) => a.term.toLowerCase().compareTo(b.term.toLowerCase()));

/// Terms whose name or definition contains the search words.
List<Term> searchTerms(List<Term> terms, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return [...terms];
  return terms.where((t) => '${t.term}\n${t.definition}'.toLowerCase().contains(needle)).toList();
}

class TermPiece {
  const TermPiece(this.text, [this.term]);
  final String text;
  final Term? term;
}

/// Splits text into plain pieces and glossary hits so a screen can underline the terms.
/// Whole words only, ignoring case; longer terms win over shorter ones.
List<TermPiece> splitByTerms(String text, List<Term> terms) {
  final usable = terms.where((t) => t.term.trim().length >= 2).toList();
  if (usable.isEmpty || text.isEmpty) return [TermPiece(text)];
  final byName = <String, Term>{for (final t in usable) t.term.trim().toLowerCase(): t};
  final names = byName.keys.toList();
  // Stable: equal lengths keep their order.
  final ordered = [for (var i = 0; i < names.length; i++) (i, names[i])]
    ..sort((a, b) => b.$2.length != a.$2.length ? b.$2.length.compareTo(a.$2.length) : a.$1.compareTo(b.$1));
  final pattern = ordered.map((e) => RegExp.escape(e.$2)).join('|');
  final re = RegExp('(?<![\\p{L}\\p{N}])($pattern)(?![\\p{L}\\p{N}])', caseSensitive: false, unicode: true);
  final out = <TermPiece>[];
  var last = 0;
  for (final m in re.allMatches(text)) {
    if (m.start > last) out.add(TermPiece(text.substring(last, m.start)));
    out.add(TermPiece(m.group(0)!, byName[m.group(0)!.toLowerCase()]));
    last = m.end;
  }
  if (last < text.length) out.add(TermPiece(text.substring(last)));
  return out.isEmpty ? [TermPiece(text)] : out;
}
