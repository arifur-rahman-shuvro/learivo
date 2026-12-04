import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/core/logging.dart';

void main() {
  test('redact removes emails, tokens and keys', () {
    const raw = 'login failed for shuvro@example.com with Bearer abc.def-123 '
        'key sb_publishable_5RUNCi_mpSj6JggSRXN1RA_uc2OSGAk '
        'jwt eyJhbGciOiJIUzI1NiIs.eyJpc3MiOiJzdXBhYmFz.9zc7VlP7btpHfLV';
    final out = redact(raw);
    expect(out, isNot(contains('shuvro@example.com')));
    expect(out, isNot(contains('abc.def-123')));
    expect(out, isNot(contains('sb_publishable')));
    expect(out, isNot(contains('eyJhbGci')));
    expect(out, contains('[email]'));
    expect(out, contains('[jwt]'));
  });

  test('friendlyError separates network from other errors', () {
    expect(friendlyError(Exception('SocketException: Failed host lookup')), contains('No connection'));
    expect(friendlyError(StateError('boom')), contains('Something went wrong'));
    expect(friendlyError(StateError('boom')), isNot(contains('boom')));
  });

  test('reporter keeps a redacted history and calls the sink', () {
    final seen = <Object>[];
    final r = ErrorReporter(sink: (e, s) => seen.add(e));
    r.report('bad token for a@b.com');
    expect(r.recent.single, 'bad token for [email]');
    expect(seen, hasLength(1));
  });
}
