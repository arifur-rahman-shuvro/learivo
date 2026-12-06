import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/pdf_marks.dart';
import 'package:learivo/features/spike/sample_pdf.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  test('character boxes of a real PDF become sane highlight boxes', () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    final dir = Directory.systemTemp.createTempSync('pdfrx_marks').path;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir,
    );
    await pdfrxFlutterInitialize();
    const sentence = 'Learivo spike text';
    final doc = await PdfDocument.openData(buildSamplePdf(sentence));
    final page = doc.pages[0];
    final text = (await page.loadText())!;
    final start = text.fullText.indexOf('spike');
    expect(start, greaterThanOrEqualTo(0));
    final boxes = <PageRect>[];
    for (var i = start; i < start + 5; i++) {
      final c = text.charRects[i];
      final r = fromPdfBox(c.left, c.top, c.right, c.bottom, page.width, page.height);
      if (r != null) boxes.add(r);
    }
    expect(boxes, isNotEmpty);
    final marks = tighten(boxes);
    expect(marks, hasLength(1), reason: 'one word on one line is one marker stroke');
    final m = marks.single;
    expect(m.x, inInclusiveRange(0, 1));
    expect(m.y, inInclusiveRange(0, 1));
    expect(m.x + m.w, lessThanOrEqualTo(1));
    expect(m.y + m.h, lessThanOrEqualTo(1));
    expect(m.w, greaterThan(0.01));
    expect(m.h, greaterThan(0.001));
    await doc.dispose();
  });
}
