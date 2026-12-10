/// What the home-screen widget shows. Only counts and short text: no questions, notes or account details leave the app.
class WidgetSummary {
  const WidgetSummary({required this.due, required this.streak, required this.answered, required this.goal, required this.day});
  final int due, streak, answered, goal;

  /// The local day these numbers are for, as year-month-day.
  final String day;

  static String dayOf(DateTime t) => '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  String get dueLine => due == 0 ? 'No cards due' : '$due card${due == 1 ? '' : 's'} due';

  String get streakLine => streak == 0 ? 'No streak yet' : '$streak day${streak == 1 ? '' : 's'} in a row';

  String get goalLine {
    if (goal <= 0) return '$answered answered today';
    return answered >= goal ? 'Goal done: $answered of $goal' : '$answered of $goal answered today';
  }

  /// What is sent to the phone's widget. The widget itself swaps in "Open Learivo to update" when the day has changed.
  Map<String, String> toPayload() => {'day': day, 'line1': dueLine, 'line2': streakLine, 'line3': goalLine};
}
