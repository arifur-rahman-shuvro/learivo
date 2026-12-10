import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../domain/ai/ai_client.dart';
import '../domain/ai/ai_providers.dart';

/// The student's AI keys. They live only on this phone (Android Keystore through secure storage), are
/// never sent to Learivo's servers, and are never saved in the database or the cloud.
class AiSettings {
  const AiSettings({this.provider = 'gemini', this.keys = const {}, this.models = const {}});
  final String provider;
  final Map<String, String> keys, models;

  static const empty = AiSettings();

  /// The chosen provider's settings, or null when no key is saved for it.
  AiConfig? get active {
    final key = (keys[provider] ?? '').trim();
    if (key.isEmpty) return null;
    final m = (models[provider] ?? '').trim();
    return AiConfig(provider: provider, key: key, model: m.isEmpty ? providerOf(provider).defaultModel : m);
  }

  AiSettings save(String provider, String key, String model) =>
      AiSettings(provider: provider, keys: {...keys, provider: key.trim()}, models: {...models, provider: model.trim()});

  AiSettings removeKey(String provider) => AiSettings(provider: this.provider, keys: {...keys}..remove(provider), models: models);

  AiSettings withProvider(String id) => AiSettings(provider: id, keys: keys, models: models);

  AiSettings forgetKeys() => AiSettings(provider: provider, keys: const {}, models: models);

  String toJson() => jsonEncode({'provider': provider, 'keys': keys, 'models': models});

  /// Reads what [toJson] wrote. Anything unreadable gives [empty], and unknown providers are dropped.
  factory AiSettings.fromJson(String? raw) {
    try {
      final o = jsonDecode(raw ?? 'null');
      if (o is! Map) return empty;
      final ids = aiProviders.map((p) => p.id).toSet();
      Map<String, String> pick(Object? m) => {
            if (m is Map)
              for (final e in m.entries)
                if (ids.contains(e.key) && e.value is String) e.key as String: e.value as String,
          };
      final p = o['provider'];
      return AiSettings(provider: p is String && ids.contains(p) ? p : 'gemini', keys: pick(o['keys']), models: pick(o['models']));
    } catch (_) {
      return empty;
    }
  }
}

abstract class AiKeyStore {
  Future<AiSettings> load();
  Future<void> save(AiSettings s);
}

class SecureAiKeyStore implements AiKeyStore {
  SecureAiKeyStore([FlutterSecureStorage? s]) : _s = s ?? const FlutterSecureStorage();
  final FlutterSecureStorage _s;
  static const _name = 'learivo.ai';

  @override
  Future<AiSettings> load() async {
    try {
      return AiSettings.fromJson(await _s.read(key: _name));
    } catch (_) {
      return AiSettings.empty;
    }
  }

  @override
  Future<void> save(AiSettings s) => _s.write(key: _name, value: s.toJson());
}

/// Sends the request to the provider over the internet.
Future<AiHttpResponse> sendAiOverHttp(AiRequest r, Duration timeout) async {
  final res = await http.post(Uri.parse(r.url), headers: r.headers, body: r.body).timeout(timeout);
  return AiHttpResponse(res.statusCode, utf8.decode(res.bodyBytes), res.headers);
}

/// Forgets every saved key, so the next person on this phone has none. Never throws.
Future<void> forgetAiKeys(AiKeyStore store) async {
  try {
    await store.save((await store.load()).forgetKeys());
  } catch (_) {}
}
