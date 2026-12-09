import 'md5.dart';
import 'similarity.dart';

/// A question as the duplicate finder needs it.
class DupeItem {
  const DupeItem({
    required this.id,
    required this.stem,
    required this.qtype,
    required this.createdAt,
    this.tagIds = const [],
    this.collectionIds = const [],
    this.options = const [],
  });
  final String id, stem, qtype;

  /// Sorted as text, oldest first. UTC ISO-8601 so text order is time order.
  final String createdAt;
  final List<String> tagIds, collectionIds;
  final List<String> options;
}

class DuplicateGroup {
  const DuplicateGroup(this.keep, this.extras, this.moveTags, this.moveCollections);

  /// The oldest question: the one that stays.
  final DupeItem keep;
  final List<DupeItem> extras;

  /// Tags and collections the extras have that the kept question lacks.
  final List<String> moveTags, moveCollections;
}

int _older(DupeItem a, DupeItem b) {
  final c = a.createdAt.compareTo(b.createdAt);
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Groups questions with the same wording and type. The oldest of each group is kept.
List<DuplicateGroup> findDuplicateGroups(List<DupeItem> questions) {
  final groups = <String, List<DupeItem>>{};
  for (final q in questions) {
    (groups[contentHash(q.stem, q.qtype)] ??= []).add(q);
  }
  final out = <DuplicateGroup>[];
  for (final list in groups.values) {
    if (list.length < 2) continue;
    final sorted = [...list]..sort(_older);
    final keep = sorted.first, extras = sorted.sublist(1);
    final tags = keep.tagIds.toSet(), cols = keep.collectionIds.toSet();
    out.add(DuplicateGroup(
      keep,
      extras,
      {for (final e in extras) ...e.tagIds}.where((t) => !tags.contains(t)).toList(),
      {for (final e in extras) ...e.collectionIds}.where((c) => !cols.contains(c)).toList(),
    ));
  }
  out.sort((a, b) => a.keep.stem.compareTo(b.keep.stem));
  return out;
}

/// Turns two questions that look alike into a group: the older stays, the newer is the extra.
DuplicateGroup pairToGroup(DupeItem a, DupeItem b) {
  final keep = _older(a, b) <= 0 ? a : b;
  final extra = identical(keep, a) ? b : a;
  return DuplicateGroup(
    keep,
    [extra],
    extra.tagIds.where((t) => !keep.tagIds.contains(t)).toList(),
    extra.collectionIds.where((c) => !keep.collectionIds.contains(c)).toList(),
  );
}

/// A stable key for a pair, so "not a duplicate" is remembered whichever order it comes in.
String pairKey(String a, String b) => a.compareTo(b) < 0 ? '$a|$b' : '$b|$a';

class SimilarPair {
  const SimilarPair(this.a, this.b, this.match);
  final DupeItem a, b;
  final SimilarMatch match;
}

/// Pairs that look like the same question, best first. Each pair appears once. Same as the web's
/// `findSimilarPairs`: identical wording is included here (the screen leaves it out, see
/// [possibleDuplicates]).
List<SimilarPair> findSimilarPairs(List<DupeItem> items) {
  SimilarityItem asItem(DupeItem q) => SimilarityItem(id: q.id, stem: q.stem, qtype: q.qtype, options: q.options);
  final comparables = [for (final q in items) asItem(q)];
  final index = SimilarityIndex(comparables);
  final order = {for (var i = 0; i < items.length; i++) items[i].id: i};
  final byId = {for (final q in items) q.id: q};
  final out = <SimilarPair>[];
  for (final a in items) {
    for (final h in index.matches(asItem(a))) {
      if (order[a.id]! < order[h.item.id]!) {
        out.add(SimilarPair(a, byId[h.item.id]!, h.match));
      }
    }
  }
  out.sort((x, y) {
    final e = (y.match.kind == 'exact' ? 1 : 0) - (x.match.kind == 'exact' ? 1 : 0);
    if (e != 0) return e;
    final s = y.match.score.compareTo(x.match.score);
    return s != 0 ? s : x.a.stem.compareTo(y.a.stem);
  });
  return out;
}

/// What the Find duplicates screen lists under "Possible duplicates": similar pairs whose wording is
/// not identical, because identical wording is already in the exact-copies list.
List<SimilarPair> possibleDuplicates(List<DupeItem> items) => [
      for (final p in findSimilarPairs(items))
        if (contentHash(p.a.stem, p.a.qtype) != contentHash(p.b.stem, p.b.qtype)) p,
    ];
