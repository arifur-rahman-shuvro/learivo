import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/duplicates.dart';

void main() {
  final data = jsonDecode(File('test/fixtures/duplicates.json').readAsStringSync()) as Map<String, dynamic>;
  final items = [
    for (final j in data['items'] as List)
      DupeItem(
        id: j['id'] as String,
        stem: j['stem'] as String,
        qtype: j['qtype'] as String,
        createdAt: j['createdAt'] as String,
        tagIds: List<String>.from(j['tagIds'] as List),
        collectionIds: List<String>.from(j['collectionIds'] as List),
        options: List<String>.from(j['options'] as List),
      ),
  ];
  Map<String, dynamic> out(DuplicateGroup g) => {
        'keep': g.keep.id,
        'extras': [for (final e in g.extras) e.id],
        'moveTags': g.moveTags,
        'moveCollections': g.moveCollections,
      };

  test('exact copy groups match the web: oldest stays, tags and collections move', () {
    expect([for (final g in findDuplicateGroups(items)) out(g)], jsonDecode(jsonEncode(data['groups'])));
  });

  test('a similar pair becomes a group with the older one kept', () {
    expect(out(pairToGroup(items[0], items[2])), jsonDecode(jsonEncode(data['pairToGroup'])));
  });

  test('similar pairs match the web (as a set, with their kind and wording)', () {
    String line(String a, String b, String kind, String why) => '${pairKey(a, b)}|$kind|$why';
    final want = {for (final p in data['pairs'] as List) line(p['a'] as String, p['b'] as String, p['kind'] as String, p['why'] as String)};
    final got = {for (final p in findSimilarPairs(items)) line(p.a.id, p.b.id, p.match.kind, p.match.why)};
    expect(got, want);
  });

  test('the screen list leaves out identical wording but keeps punctuation-only and reworded pairs', () {
    final keys = {for (final p in possibleDuplicates(items)) pairKey(p.a.id, p.b.id)};
    expect(keys, {pairKey('h', 'i'), pairKey('d', 'e')});
  });

  test('a pair key is the same in either order', () {
    final k = data['pairKeys'] as List;
    expect(pairKey('x', 'y'), k[0]);
    expect(pairKey('y', 'x'), k[1]);
  });
}
