import 'package:flutter/foundation.dart';

/// Removes things that must never reach logs or crash reports:
/// email addresses, bearer/JWT tokens and Supabase keys.
String redact(String input) {
  var s = input;
  s = s.replaceAll(RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'), '[email]');
  s = s.replaceAll(RegExp(r'Bearer\s+[A-Za-z0-9._~+/=-]+', caseSensitive: false), 'Bearer [token]');
  s = s.replaceAll(RegExp(r'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}'), '[jwt]');
  s = s.replaceAll(RegExp(r'sb_(publishable|secret)_[A-Za-z0-9_-]+'), '[supabase-key]');
  return s;
}

/// Turns any error into a short message that is safe to show to a student.
String friendlyError(Object error) {
  final text = error.toString().toLowerCase();
  if (text.contains('socketexception') ||
      text.contains('failed host lookup') ||
      text.contains('clientexception') ||
      text.contains('timeout')) {
    return 'No connection right now. Your work is saved on this phone and will sync when you are back online.';
  }
  return 'Something went wrong. Try again. If it keeps happening, restart the app.';
}

typedef ErrorSink = void Function(Object error, StackTrace? stack);

/// Central place for errors: prints a redacted line in debug builds and forwards to [sink]
/// (Sentry when it is configured).
class ErrorReporter {
  ErrorReporter({this.sink});
  ErrorSink? sink;
  final List<String> recent = [];

  void report(Object error, [StackTrace? stack]) {
    final line = redact('$error');
    recent.add(line);
    if (recent.length > 50) recent.removeAt(0);
    if (kDebugMode) debugPrint('[learivo] $line');
    sink?.call(error, stack);
  }
}

final errorReporter = ErrorReporter();
