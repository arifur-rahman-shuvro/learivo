/// Counts reading time while the reader is on screen and the app is in front. Whole seconds are
/// handed out by [take]; the leftover fraction is kept for next time so nothing is lost.
class ReadingClock {
  ReadingClock(this._now);
  final DateTime Function() _now;
  DateTime? _since;
  int _carryMs = 0;

  bool get running => _since != null;

  void start() => _since ??= _now();

  /// Pauses (the app went to the background or the reader closed).
  void stop() {
    final since = _since;
    if (since == null) return;
    _carryMs += _now().difference(since).inMilliseconds;
    _since = null;
  }

  /// Whole seconds counted since the last call.
  int take() {
    var ms = _carryMs;
    final since = _since;
    if (since != null) {
      final t = _now();
      ms += t.difference(since).inMilliseconds;
      _since = t;
    }
    final seconds = ms ~/ 1000;
    _carryMs = ms % 1000;
    return seconds;
  }
}

/// "under a minute", "12 min", "1 h 05 min".
String readingTimeText(int seconds) {
  if (seconds < 60) return 'under a minute';
  final m = seconds ~/ 60;
  if (m < 60) return '$m min';
  return '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')} min';
}
