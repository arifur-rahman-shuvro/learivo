import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/prompt_builder.dart';

void main() {
  final d = jsonDecode(File('test/fixtures/prompt_builder.json').readAsStringSync()) as Map<String, dynamic>;
  for (final c in d['cases'] as List) {
    final spec = PromptSpec.fromJson(Map<String, dynamic>.from(c['spec'] as Map));
    test('prompt: ${c['name']} matches the web exactly', () {
      expect(buildPrompt(spec), c['prompt']);
    });
    test('plan prompt: ${c['name']} matches the web exactly', () {
      expect(buildPlanPrompt(spec), c['plan']);
    });
  }
  var i = 0;
  for (final f in d['fixes'] as List) {
    final errors = [for (final e in f['errors'] as List) (row: e['row'] as int, message: e['message'] as String)];
    test('fix prompt #${i++} matches the web exactly', () {
      expect(buildFixPrompt(errors), f['expected']);
    });
  }
}
