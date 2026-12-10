import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/ai/ai_client.dart';
import 'package:learivo/domain/ai/ai_generate.dart';
import 'package:learivo/domain/ai/ai_providers.dart';
import 'package:learivo/domain/prompt_builder.dart';

Map<String, dynamic> _load(String f) => jsonDecode(File('test/fixtures/$f').readAsStringSync()) as Map<String, dynamic>;

Future<void> _noSleep(Duration d) async {}

AiConfig _cfg(String provider, String key, String model) => AiConfig(provider: provider, key: key, model: model);

AiHttpResponse _res(int status, Object? body, [Map<String, String> headers = const {}]) =>
    AiHttpResponse(status, body is String ? body : jsonEncode(body), headers);

Future<Map<String, dynamic>> _outcome(AiConfig cfg, int status, Object? body) async {
  try {
    final text = await askAi(cfg, 'p', (r, t) async => _res(status, body), const AskOptions(retryWaits: [], sleep: _noSleep));
    return {'ok': true, 'text': text};
  } on AiError catch (e) {
    return {'ok': false, 'kind': e.kind, 'message': e.message};
  }
}

void _expectResult(Map<String, dynamic> got, Map<String, dynamic> want) {
  expect(got['ok'], want['ok']);
  if (want['ok'] == true) {
    expect(got['text'], want['text']);
  } else {
    expect(got['kind'], want['kind']);
    expect(got['message'], want['message']);
  }
}

void main() {
  final p = _load('ai_providers.json');
  final key = p['key'] as String;

  test('provider list matches the web', () {
    final web = p['providers'] as List;
    expect(aiProviders.length, web.length);
    for (var i = 0; i < web.length; i++) {
      final w = web[i] as Map<String, dynamic>;
      final d = aiProviders[i];
      expect([d.id, d.label, d.cost, d.keyUrl, d.defaultModel, d.models], [w['id'], w['label'], w['cost'], w['keyUrl'], w['defaultModel'], w['models']]);
    }
  });

  group('requests match the web', () {
    var n = 0;
    for (final r in p['requests'] as List) {
      final m = r as Map<String, dynamic>;
      test('#${n++} ${m['provider']} ${m['model']}', () {
        final req = buildAiRequest(_cfg(m['provider'] as String, key, m['model'] as String), m['prompt'] as String, (m['maxTokens'] as int?) ?? 16000);
        expect(req.url, m['url']);
        // The web adds a header that only browsers need.
        final want = Map<String, dynamic>.from(m['headers'] as Map)..remove('anthropic-dangerous-direct-browser-access');
        expect(req.headers, want);
        expect(jsonDecode(req.body), m['body']);
      });
    }
  });

  test('answers are read like the web reads them', () async {
    for (final a in p['answers'] as List) {
      final m = a as Map<String, dynamic>;
      final got = await _outcome(_cfg(m['provider'] as String, key, 'm'), 200, m['body']);
      _expectResult(got, Map<String, dynamic>.from(m['result'] as Map));
    }
  });

  test('errors are worded like the web, and never show the key', () async {
    var n = 0;
    for (final f in p['failures'] as List) {
      final m = f as Map<String, dynamic>;
      final got = await _outcome(_cfg(m['provider'] as String, key, 'bad-model'), m['status'] as int, m['body']);
      _expectResult(got, Map<String, dynamic>.from(m['result'] as Map));
      expect(got['message'], isNot(contains(key)));
      n++;
    }
    expect(n, greaterThan(200));
  });

  test('retries, waits and give-ups match the web', () async {
    for (final c in p['retryCases'] as List) {
      final m = c as Map<String, dynamic>;
      final script = m['script'] as List;
      var i = 0;
      var calls = 0;
      final waits = <List<Object?>>[];
      Map<String, dynamic> result;
      try {
        final text = await askAi(_cfg('openai', key, 'm'), 'p', (r, t) async {
          calls++;
          final s = script[i < script.length ? i : script.length - 1] as List;
          i++;
          final st = s[0];
          final extra = s[1];
          if (st == 'net') throw const SocketLikeError();
          if (st == 200) return _res(200, {'choices': [{'message': {'content': extra}}]});
          return _res(st as int, {'error': {'message': 'busy'}}, extra is Map ? {for (final e in extra.entries) e.key as String: e.value as String} : const {});
        }, AskOptions(retryWaits: const [3, 9], sleep: _noSleep, onWait: (s, w) => waits.add([s, w])));
        result = {'ok': true, 'text': text};
      } on AiError catch (e) {
        result = {'ok': false, 'kind': e.kind, 'message': e.message};
      }
      expect(calls, m['calls'], reason: '$script');
      expect(waits, m['waits'], reason: '$script');
      _expectResult(result, Map<String, dynamic>.from(m['result'] as Map));
    }
  });

  final g = _load('ai_generate.json');

  test('coverage plans are read like the web reads them', () {
    for (final c in g['plans'] as List) {
      final m = c as Map<String, dynamic>;
      final got = parsePlan(m['text'] as String);
      final want = m['plan'] as List?;
      if (want == null) {
        expect(got, isNull, reason: m['text'] as String);
      } else {
        expect([for (final i in got!) {'point': i.point, 'questions': i.questions}], want);
      }
    }
  });

  test('plans are grouped into batches like the web does', () {
    for (final c in g['batches'] as List) {
      final m = c as Map<String, dynamic>;
      final plan = [for (final i in m['plan'] as List) PlanItem(i['point'] as String, i['questions'] as int)];
      final got = [
        for (final b in planBatches(plan)) [for (final i in b) {'point': i.point, 'questions': i.questions}]
      ];
      expect(got, m['batches']);
    }
  });

  group('whole writing runs match the web', () {
    for (final c in g['generated'] as List) {
      final m = c as Map<String, dynamic>;
      test(m['name'] as String, () async {
        final replies = m['replies'] as List;
        var i = 0;
        final prompts = <String>[];
        final progress = <Map<String, Object?>>[];
        Map<String, dynamic> result;
        try {
          final out = await generateMany(_cfg('openai', key, 'm'), PromptSpec.fromJson(Map<String, dynamic>.from(m['spec'] as Map)), (r, t) async {
            prompts.add((jsonDecode(r.body) as Map)['messages'][0]['content'] as String);
            final rep = i < replies.length ? replies[i] as Map : {'text': ''};
            i++;
            if (rep['status'] != null) return _res(rep['status'] as int, {'error': {'message': 'nope'}});
            return _res(200, {'choices': [{'message': {'content': rep['text']}}]});
          }, opts: const AskOptions(retryWaits: [], sleep: _noSleep), onProgress: (p) => progress.add({'phase': p.phase, 'batch': p.batch, 'batches': p.batches, 'have': p.have}));
          result = {'ok': true, 'text': jsonDecode(out.text), 'retried': out.retried, 'asked': out.asked, 'wanted': out.wanted, 'stoppedBecause': out.stoppedBecause};
        } on AiError catch (e) {
          result = {'ok': false, 'message': e.message};
        }
        final want = Map<String, dynamic>.from(m['result'] as Map);
        expect(prompts, m['prompts']);
        expect(progress, [for (final x in m['progress'] as List) {for (final e in (x as Map).entries) e.key as String: e.value}]);
        expect(result['ok'], want['ok']);
        if (want['ok'] == true) {
          expect(result['text'], jsonDecode(want['text'] as String));
          expect(result['retried'], want['retried']);
          expect(result['asked'], want['asked']);
          expect(result['wanted'], want['wanted']);
          expect(result['stoppedBecause'], want['stoppedBecause']);
        } else {
          expect(result['message'], want['message']);
        }
      });
    }
  });

  test('Stop wakes a waiting retry and ends the run', () async {
    final cancel = AiCancel();
    var calls = 0;
    final f = askAi(_cfg('openai', key, 'm'), 'p', (r, t) async {
      calls++;
      return _res(500, {'error': {'message': 'busy'}});
    }, AskOptions(cancel: cancel, retryWaits: const [60000], sleep: (d) => Completer<void>().future));
    await Future<void>.delayed(Duration.zero);
    cancel.cancel();
    await expectLater(f, throwsA(isA<AiError>().having((e) => e.message, 'message', 'Stopped.')));
    expect(calls, 1);
  });
}

class SocketLikeError implements Exception {
  const SocketLikeError();
}
