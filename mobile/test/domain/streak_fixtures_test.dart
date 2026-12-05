import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/streak.dart';

void main() {
  final cases = jsonDecode(File('test/fixtures/streak.json').readAsStringSync()) as List;
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i] as Map<String, dynamic>;
    test('streak case $i matches the web app', () {
      final p = (c['today'] as String).split('-').map(int.parse).toList();
      final days = {for (final d in c['days'] as List) d as String};
      expect(streak(days, DateTime(p[0], p[1], p[2], 12)), c['expected']);
    });
  }

  test('dayKey uses the local calendar day', () {
    expect(dayKey(DateTime(2026, 1, 5, 23, 59)), '2026-01-05');
  });
}
