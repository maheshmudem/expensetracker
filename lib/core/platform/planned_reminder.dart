/// One local notification to show at [at].
///
/// Plain Dart so domain code can plan reminders. Titles and bodies must
/// never contain amounts or other financial figures: they can appear on the
/// lock screen.
class PlannedReminder {
  /// Creates a reminder.
  const PlannedReminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
  });

  /// Stable identifier; scheduling the same id again replaces it.
  final int id;

  /// Local date and time to show it.
  final DateTime at;

  /// Short title.
  final String title;

  /// One-line body.
  final String body;

  @override
  bool operator ==(Object other) =>
      other is PlannedReminder &&
      other.id == id &&
      other.at == at &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(id, at, title, body);

  @override
  String toString() => 'PlannedReminder($id, $at, $title)';
}
