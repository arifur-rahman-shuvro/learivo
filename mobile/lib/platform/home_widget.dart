import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/widget_summary.dart';

/// The Android home-screen widget, behind a small interface so screens and tests need no phone.
abstract class HomeWidgetService {
  Future<void> publish(WidgetSummary s);

  /// Empties the widget (sign out, account deleted).
  Future<void> clear();
}

class ChannelHomeWidget implements HomeWidgetService {
  static const _channel = MethodChannel('app.learivo/widget');

  @override
  Future<void> publish(WidgetSummary s) => _call('update', s.toPayload());

  @override
  Future<void> clear() => _call('clear', null);

  // A widget that cannot be updated must never break a screen.
  Future<void> _call(String method, Object? args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (_) {}
  }
}

final homeWidgetProvider = Provider<HomeWidgetService>((ref) => ChannelHomeWidget());
