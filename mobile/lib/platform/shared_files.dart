import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A PDF another app shared to Learivo. The bytes are read only when wanted.
class SharedPdf {
  const SharedPdf(this.name, this.read);
  final String name;
  final Future<Uint8List> Function() read;
}

/// PDFs arriving from the phone's Share or Open with menu, behind an interface so tests need no phone.
abstract class SharedPdfSource {
  /// A PDF that arrived before the app was ready to take it, or null.
  Future<SharedPdf?> takePending();

  /// PDFs that arrive while the app is open.
  Stream<SharedPdf> get incoming;
}

class DeviceSharedPdfSource implements SharedPdfSource {
  DeviceSharedPdfSource() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'sharedPdf') _controller.add(_from(call.arguments));
      return null;
    });
  }

  static const _channel = MethodChannel('app.learivo/share');
  final _controller = StreamController<SharedPdf>.broadcast();

  SharedPdf _from(Object? args) {
    final m = Map<Object?, Object?>.from(args as Map);
    final path = m['path'] as String;
    return SharedPdf(m['name'] as String? ?? 'shared.pdf', () async {
      final f = File(path);
      try {
        return await f.readAsBytes();
      } finally {
        try {
          await f.delete();
        } catch (_) {}
      }
    });
  }

  @override
  Stream<SharedPdf> get incoming => _controller.stream;

  @override
  Future<SharedPdf?> takePending() async {
    try {
      final r = await _channel.invokeMethod<Object>('takePending');
      return r == null ? null : _from(r);
    } catch (_) {
      return null;
    }
  }
}

final sharedPdfSourceProvider = Provider<SharedPdfSource>((ref) => DeviceSharedPdfSource());
