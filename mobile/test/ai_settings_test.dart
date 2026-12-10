import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/ai_settings.dart';

void main() {
  test('no key means no active AI; a key uses the default model until one is typed', () {
    expect(AiSettings.empty.active, isNull);
    final s = AiSettings.empty.save('openai', '  sk-abc  ', '');
    expect(s.provider, 'openai');
    expect(s.active!.key, 'sk-abc');
    expect(s.active!.model, 'gpt-5-mini');
    final m = s.save('openai', 'sk-abc', ' gpt-4o-mini ');
    expect(m.active!.model, 'gpt-4o-mini');
  });

  test('each provider keeps its own key; removing one leaves the others', () {
    var s = AiSettings.empty.save('gemini', 'g-key', '').save('anthropic', 'a-key', '');
    expect(s.provider, 'anthropic');
    expect(s.withProvider('gemini').active!.key, 'g-key');
    s = s.removeKey('anthropic');
    expect(s.active, isNull);
    expect(s.withProvider('gemini').active!.key, 'g-key');
  });

  test('forgetting keys clears all of them but keeps the choice of provider', () {
    final s = AiSettings.empty.save('gemini', 'g', '').save('openai', 'o', '').forgetKeys();
    expect(s.keys, isEmpty);
    expect(s.provider, 'openai');
  });

  test('saved text round-trips, and junk gives an empty setting', () {
    final s = AiSettings.empty.save('openrouter', 'r-key', 'x/y:free');
    final back = AiSettings.fromJson(s.toJson());
    expect(back.provider, 'openrouter');
    expect(back.keys, {'openrouter': 'r-key'});
    expect(back.models, {'openrouter': 'x/y:free'});
    for (final junk in [null, '', 'nope', '[]', '5', '{"provider":3,"keys":"x"}']) {
      expect(AiSettings.fromJson(junk).active, isNull, reason: '$junk');
    }
    final odd = AiSettings.fromJson('{"provider":"bogus","keys":{"bogus":"k","gemini":"g","openai":5}}');
    expect(odd.provider, 'gemini');
    expect(odd.keys, {'gemini': 'g'});
  });
}
