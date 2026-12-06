// Port of the picking rules in src/modules/practice/domain/session.ts and groups.ts.
// Tested against fixtures made by the web code, including its seeded random generator.

typedef Rand = double Function();

/// Small deterministic random generator, the same as the web's, so a draw can be repeated in tests.
Rand mulberry32(int seed) {
  var a = seed & 0xFFFFFFFF;
  int imul(int x, int y) => (x * y) & 0xFFFFFFFF;
  return () {
    a = (a + 0x6d2b79f5) & 0xFFFFFFFF;
    var t = a;
    t = imul(t ^ (t >> 15), t | 1);
    t = (t ^ (t + imul(t ^ (t >> 7), t | 61))) & 0xFFFFFFFF;
    return ((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296;
  };
}

List<T> shuffled<T>(Iterable<T> items, Rand rand) {
  final out = [...items];
  for (var i = out.length - 1; i > 0; i--) {
    final j = (rand() * (i + 1)).floor();
    final tmp = out[i];
    out[i] = out[j];
    out[j] = tmp;
  }
  return out;
}

/// What the student did the last times they answered a question.
class Past {
  const Past({required this.lastCorrect, required this.times, this.reason, this.confidence});
  final bool lastCorrect;
  final int times;
  final String? reason, confidence;
}

const reasonFilters = ['careless', 'not_known', 'mixed_up', 'guessed'];

/// Filters for a practice session, beyond subject, tag and collection.
const practiceFilters = [
  ('all', 'All questions'),
  ('unattempted', 'Not tried yet'),
  ('incorrect', 'All missed'),
  ('careless', 'Missed: careless'),
  ('not_known', 'Missed: did not know'),
  ('mixed_up', 'Missed: mixed up'),
  ('guessed', 'Missed: guessed'),
  ('overconfident', 'Sure but wrong'),
  ('shaky', 'Right but unsure'),
  ('skipped', 'Skipped last time'),
  ('bookmarked', 'Bookmarked'),
];

bool inGroup(Past? p, String group) {
  if (p == null) return false;
  final wrong = !p.lastCorrect;
  switch (group) {
    case 'wrong':
      return wrong;
    case 'overconfident':
      return wrong && p.confidence == 'sure';
    case 'shaky':
      return !wrong && (p.confidence == 'unsure' || p.confidence == 'guess');
    default:
      return wrong && p.reason == group;
  }
}

List<String> applyFilter(
  List<String> pool,
  String filter,
  Map<String, Past> past, [
  Set<String> bookmarks = const {},
  Set<String> skipped = const {},
]) {
  switch (filter) {
    case 'bookmarked':
      return [for (final id in pool) if (bookmarks.contains(id)) id];
    case 'skipped':
      return [for (final id in pool) if (skipped.contains(id)) id];
    case 'unattempted':
      return [for (final id in pool) if (!past.containsKey(id)) id];
    case 'all':
      return [...pool];
    default:
      final group = filter == 'incorrect' ? 'wrong' : filter;
      return [for (final id in pool) if (inGroup(past[id], group)) id];
  }
}

/// Share of a mixed session that comes from the subjects of the student's coming exam.
const examFocusShare = 0.5;

/// Picks [count] items so that about [share] satisfy [isFocus]. Other items still appear.
List<T> focusedDraw<T>(List<T> items, int count, bool Function(T) isFocus, Rand rand, [double share = examFocusShare]) {
  final focus = shuffled([for (final x in items) if (isFocus(x)) x], rand);
  final other = shuffled([for (final x in items) if (!isFocus(x)) x], rand);
  final want = (count * share + 0.5).floor();
  final f = focus.take(want).toList();
  final o = other.take(count - f.length).toList();
  final out = [...f, ...o];
  if (out.length < count) out.addAll(focus.skip(f.length).take(count - out.length));
  return shuffled(out, rand);
}

class SmartPools {
  const SmartPools({required this.due, required this.weak, required this.fresh, required this.rest});
  final List<String> due, weak, fresh, rest;
}

typedef Pick = List<String> Function(List<String>);

int _round(num x) => (x + 0.5).floor();

/// A study session that fits the day: about 40% revision due, 35% weak areas, 25% new questions.
List<String> composeSmart(SmartPools pools, int count, Pick pick) {
  final used = <String>{};
  List<String> take(List<String> ids, int n) {
    final out = <String>[];
    for (final id in pick(ids)) {
      if (out.length >= n) break;
      if (used.contains(id)) continue;
      used.add(id);
      out.add(id);
    }
    return out;
  }

  final dueN = _round(count * 0.4);
  final weakN = _round(count * 0.35);
  final out = [
    ...take(pools.due, dueN),
    ...take(pools.weak, weakN),
    ...take(pools.fresh, count - dueN - weakN),
  ];
  for (final group in [pools.due, pools.weak, pools.fresh, pools.rest]) {
    if (out.length >= count) break;
    out.addAll(take(group, count - out.length));
  }
  return pick(out);
}

List<String> composeSmartFocused(SmartPools pools, int count, bool Function(String) isFocus, Pick pick, [double share = examFocusShare]) {
  SmartPools only(bool keep) => SmartPools(
        due: [for (final id in pools.due) if (isFocus(id) == keep) id],
        weak: [for (final id in pools.weak) if (isFocus(id) == keep) id],
        fresh: [for (final id in pools.fresh) if (isFocus(id) == keep) id],
        rest: [for (final id in pools.rest) if (isFocus(id) == keep) id],
      );
  final f = composeSmart(only(true), _round(count * share), pick);
  final o = composeSmart(only(false), count - f.length, pick);
  final out = [...f, ...o];
  if (out.length < count) {
    final used = out.toSet();
    final more = composeSmart(only(true), count, pick).where((id) => !used.contains(id)).toList();
    out.addAll(more.take(count - out.length));
  }
  return pick(out);
}
