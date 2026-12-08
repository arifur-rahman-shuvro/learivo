import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Something another app shared to Learivo.
sealed class SharedItem {
  const SharedItem();
}

/// A PDF. The bytes are read only when wanted.
class SharedPdf extends SharedItem {
  const SharedPdf(this.name, this.read);
  final String name;
  final Future<Uint8List> Function() read;
}

/// Plain text, with the sender's subject or title when there is one.
class SharedText extends SharedItem {
  const SharedText(this.text, {this.subject = ''});
  final String text, subject;
}

/// Items arriving from the phone's Share or Open with menu, behind an interface so tests need no phone.
abstract class SharedSource {
  /// An item that arrived before the app was ready to take it, or null.
  Future<SharedItem?> takePending();

  /// Items that arrive while the app is open.
  Stream<SharedItem> get incoming;
}

class DeviceSharedSource implements SharedSource {
  DeviceSharedSource() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shared') {
        final item = _from(call.arguments);
        if (item != null) _controller.add(item);
      }
      return null;
    });
  }

  static const _channel = MethodChannel('app.learivo/share');
  final _controller = StreamController<SharedItem>.broadcast();

  SharedItem? _from(Object? args) {
    final m = Map<Object?, Object?>.from(args as Map);
    if (m['kind'] == 'text') return SharedText(m['text'] as String? ?? '', subject: m['subject'] as String? ?? '');
    final path = m['path'] as String?;
    if (path == null) return null;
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
  Stream<SharedItem> get incoming => _controller.stream;

  @override
  Future<SharedItem?> takePending() async {
    try {
      final r = await _channel.invokeMethod<Object>('takePending');
      return r == null ? null : _from(r);
    } catch (_) {
      return null;
    }
  }
}

final sharedSourceProvider = Provider<SharedSource>((ref) => DeviceSharedSource());
