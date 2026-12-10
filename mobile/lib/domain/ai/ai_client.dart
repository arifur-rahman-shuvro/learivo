import 'dart:async';
import 'dart:convert';

import 'ai_providers.dart';

class AiHttpResponse {
  const AiHttpResponse(this.status, this.body, [this.headers = const {}]);
  final int status;
  final String body;

  /// Header names in lower case.
  final Map<String, String> headers;
  bool get ok => status >= 200 && status < 300;
}

/// Sends one request. Throws [TimeoutException] when [timeout] passes; any other throw means the
/// provider could not be reached.
typedef AiSend = Future<AiHttpResponse> Function(AiRequest req, Duration timeout);

/// Lets the student press Stop: wakes a waiting retry at once and ends the run.
class AiCancel {
  final _wake = Completer<void>();
  bool get cancelled => _wake.isCompleted;
  void cancel() {
    if (!_wake.isCompleted) _wake.complete();
  }

  Future<void> get whenCancelled => _wake.future;
}

typedef AiSleep = Future<void> Function(Duration d);

/// Longest wait for one answer.
const aiTimeout = Duration(seconds: 90);
const _defaultWaits = [3000, 9000];

class AskOptions {
  const AskOptions({this.cancel, this.timeout = aiTimeout, this.maxTokens = 16000, this.retryWaits = _defaultWaits, this.onWait, this.sleep});
  final AiCancel? cancel;
  final Duration timeout;
  final int maxTokens;

  /// Milliseconds to wait before each retry of a busy, rate-limited or unreachable provider.
  final List<int> retryWaits;

  /// Called while waiting to retry: seconds and why (busy, limit, network).
  final void Function(int seconds, String why)? onWait;

  /// Replaces the real sleep in tests.
  final AiSleep? sleep;
}

Future<void> _pause(int ms, AskOptions o) async {
  final c = o.cancel;
  if (c != null && c.cancelled) throw const AiError('other', 'Stopped.');
  final wait = (o.sleep ?? (d) => Future<void>.delayed(d))(Duration(milliseconds: ms));
  if (c == null) return wait;
  var stopped = false;
  await Future.any<void>([wait, c.whenCancelled.then((_) => stopped = true)]);
  if (stopped) throw const AiError('other', 'Stopped.');
}

Object? _decode(String s) {
  try {
    return jsonDecode(s);
  } catch (_) {
    return null;
  }
}

/// Sends one prompt to the student's AI and returns its text. The key goes only to that provider. A busy
/// provider (5xx), a rate limit (429) or a dropped connection is retried with a pause.
Future<String> askAi(AiConfig cfg, String prompt, AiSend send, [AskOptions opts = const AskOptions()]) async {
  final req = buildAiRequest(cfg, prompt, opts.maxTokens);
  final waits = opts.retryWaits;
  final label = providerOf(cfg.provider).label;
  for (var attempt = 0;; attempt++) {
    if (opts.cancel?.cancelled ?? false) throw const AiError('other', 'Stopped.');
    AiHttpResponse res;
    try {
      final call = send(req, opts.timeout);
      final c = opts.cancel;
      if (c == null) {
        res = await call;
      } else {
        var stopped = false;
        final r = await Future.any<AiHttpResponse?>([call, c.whenCancelled.then((_) {
          stopped = true;
          return null;
        })]);
        if (stopped || r == null) throw const AiError('other', 'Stopped.');
        res = r;
      }
    } on AiError {
      rethrow;
    } on TimeoutException {
      throw AiError('other', '$label took too long to answer. Ask for fewer questions, or try again.');
    } catch (_) {
      if (attempt < waits.length) {
        opts.onWait?.call((waits[attempt] / 1000).round(), 'network');
        await _pause(waits[attempt], opts);
        continue;
      }
      throw AiError('network', 'Could not reach $label. Check your internet and try again.');
    }
    final body = _decode(res.body);
    if (!res.ok) {
      final retryable = res.status == 429 || res.status >= 500;
      if (retryable && attempt < waits.length) {
        final header = double.tryParse((res.headers['retry-after'] ?? '').trim());
        final wait = res.status == 429 && header != null && header.isFinite && header > 0
            ? ((header * 1000) < 30000 ? header * 1000 : 30000).round()
            : waits[attempt];
        opts.onWait?.call((wait / 1000).round(), res.status == 429 ? 'limit' : 'busy');
        await _pause(wait, opts);
        continue;
      }
      throw aiFailure(res.status, body, cfg);
    }
    final text = aiTextOf(cfg, body).trim();
    if (text.isEmpty) throw AiError('other', '$label sent back an empty answer. Try again.');
    return text;
  }
}
