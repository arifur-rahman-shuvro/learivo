import 'dart:convert';

/// Own-key AI, ported from the web (modules/ai/providers.ts). The requests, the way answers and
/// errors are read, and the error wording must match the web, which test/domain/ai_fixtures_test.dart checks.

class AiProvider {
  const AiProvider(this.id, this.label, this.cost, this.keyUrl, this.defaultModel, this.models);
  final String id, label, cost, keyUrl, defaultModel;
  final List<String> models;
}

const aiProviders = <AiProvider>[
  AiProvider('gemini', 'Google Gemini', "Has a free plan with daily limits. Check Google's terms on how free-plan data is used.",
      'https://aistudio.google.com/apikey', 'gemini-flash-latest', ['gemini-flash-latest', 'gemini-2.5-flash', 'gemini-2.5-pro']),
  AiProvider('openai', 'OpenAI', 'Paid. You add credit first and each request uses a little of it.', 'https://platform.openai.com/api-keys',
      'gpt-5-mini', ['gpt-5-mini', 'gpt-4.1-mini', 'gpt-4o-mini']),
  AiProvider('anthropic', 'Anthropic Claude', 'Paid. You add credit first and each request uses a little of it.',
      'https://console.anthropic.com/settings/keys', 'claude-haiku-5-5', ['claude-haiku-5-5', 'claude-sonnet-5-5']),
  AiProvider('openrouter', 'OpenRouter', 'One key for many models. Model names ending in :free cost nothing; others use your credit.',
      'https://openrouter.ai/keys', 'openrouter/auto', ['openrouter/auto']),
];

AiProvider providerOf(String id) => aiProviders.firstWhere((p) => p.id == id, orElse: () => aiProviders.first);

/// key, limit, credit, model, network, blocked or other.
class AiError implements Exception {
  const AiError(this.kind, this.message);
  final String kind, message;
  @override
  String toString() => message;
}

class AiConfig {
  const AiConfig({required this.provider, required this.key, required this.model});
  final String provider, key, model;
}

class AiRequest {
  const AiRequest(this.url, this.headers, this.body);
  final String url;
  final Map<String, String> headers;
  final String body;
}

const _openaiBase = {'openai': 'https://api.openai.com/v1', 'openrouter': 'https://openrouter.ai/api/v1'};

AiRequest buildAiRequest(AiConfig cfg, String prompt, int maxTokens) {
  const json = {'content-type': 'application/json'};
  if (cfg.provider == 'gemini') {
    return AiRequest(
      'https://generativelanguage.googleapis.com/v1beta/models/${Uri.encodeComponent(cfg.model)}:generateContent',
      {...json, 'x-goog-api-key': cfg.key},
      jsonEncode({
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': prompt}
            ]
          }
        ],
        'generationConfig': {'maxOutputTokens': maxTokens},
      }),
    );
  }
  if (cfg.provider == 'anthropic') {
    return AiRequest(
      'https://api.anthropic.com/v1/messages',
      {...json, 'x-api-key': cfg.key, 'anthropic-version': '2023-06-01'},
      jsonEncode({
        'model': cfg.model,
        'max_tokens': maxTokens,
        'messages': [
          {'role': 'user', 'content': prompt}
        ],
      }),
    );
  }
  return AiRequest(
    '${_openaiBase[cfg.provider]}/chat/completions',
    {...json, 'authorization': 'Bearer ${cfg.key}'},
    jsonEncode({
      'model': cfg.model,
      'messages': [
        {'role': 'user', 'content': prompt}
      ],
    }),
  );
}

Map<String, dynamic> _obj(Object? v) => v is Map ? Map<String, dynamic>.from(v) : const {};
String? _s(Object? v) => v is String ? v : null;

/// The provider's own error text, with the key removed and shortened.
String _detail(Object? body, String key) {
  final b = _obj(body);
  final raw = _s(_obj(b['error'])['message']) ?? _s(b['message']) ?? '';
  final clean = key.isNotEmpty ? raw.split(key).join('***') : raw;
  final t = clean.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length > 200 ? t.substring(0, 200) : t;
}

AiError aiFailure(int status, Object? body, AiConfig cfg) {
  final label = providerOf(cfg.provider).label;
  final why = _detail(body, cfg.key);
  final more = why.isNotEmpty ? ' ($why)' : '';
  if (status == 401 || status == 403 || (status == 400 && RegExp(r'api key|api_key|key not valid', caseSensitive: false).hasMatch(why))) {
    return AiError('key', '$label did not accept this key. Check that you copied all of it.$more');
  }
  if (status == 402) return AiError('credit', '$label says your account has no credit left.$more');
  if (status == 404) return AiError('model', '$label does not know the model "${cfg.model}". Change the model name.$more');
  if (status == 429) {
    return AiError('limit', '$label says you have used up your limit for now. Wait a little, or check your plan.$more');
  }
  if (status >= 500) return AiError('other', '$label is busy or down right now. Try again in a minute.$more');
  return AiError('other', '$label could not do that (error $status).$more');
}

String _joinTexts(Object? parts) =>
    (parts is List ? parts : const []).map((p) => _s(_obj(p)['text']) ?? '').join();

bool _truthy(Object? v) => v != null && v != false && v != 0 && v != '';

/// The text of a successful answer. Throws an "blocked" error when Gemini refused.
String aiTextOf(AiConfig cfg, Object? body) {
  final b = _obj(body);
  if (cfg.provider == 'gemini') {
    final cands = b['candidates'];
    final first = cands is List && cands.isNotEmpty ? cands.first : null;
    final text = _joinTexts(_obj(_obj(first)['content'])['parts']);
    if (text.isEmpty && _truthy(_obj(b['promptFeedback'])['blockReason'])) {
      throw const AiError('blocked', 'Gemini refused this request. Change the topic or notes and try again.');
    }
    return text;
  }
  if (cfg.provider == 'anthropic') return _joinTexts(b['content']);
  final ch = b['choices'];
  final first = ch is List && ch.isNotEmpty ? ch.first : null;
  return _s(_obj(_obj(first)['message'])['content']) ?? '';
}
