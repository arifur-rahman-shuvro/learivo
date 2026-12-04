import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/merge.dart';

void main() {
  final cases = jsonDecode(File('test/fixtures/merge.json').readAsStringSync()) as List;
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i] as Map<String, dynamic>;
    test('three-way merge case $i matches the web app', () {
      final r = threeWay(
        c['base'] as Map<String, dynamic>?,
        c['mine'] as Map<String, dynamic>,
        c['theirs'] as Map<String, dynamic>,
      );
      expect(r.clashes, c['clashes']);
      expect(jsonEncode(r.merged), jsonEncode(c['merged']));
    });
  }
}
