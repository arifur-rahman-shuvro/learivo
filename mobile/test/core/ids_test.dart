import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/core/ids.dart';

void main() {
  test('newId makes valid, unique UUID v4 values', () {
    final re = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    final ids = {for (var i = 0; i < 500; i++) newId()};
    expect(ids, hasLength(500));
    expect(ids.every(re.hasMatch), isTrue);
  });
}
