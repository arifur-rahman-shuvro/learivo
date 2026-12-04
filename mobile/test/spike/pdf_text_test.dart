import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/features/spike/sample_pdf.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  test('pdfrx reads text and character boxes from a PDF', () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    final dir = Directory.systemTemp.createTempSync('pdfrx_test').path;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir,
    );
    await pdfrxFlutterInitialize();
    final doc = await PdfDocument.openData(buildSamplePdf('Learivo spike text'));
    expect(doc.pages.length, 1);
    final text = await doc.pages[0].loadText();
    expect(text, isNotNull);
    expect(text!.fullText, contains('Learivo spike text'));
    expect(text.charRects.length, greaterThanOrEqualTo('Learivo spike text'.length));
    await doc.dispose();
  });
}
