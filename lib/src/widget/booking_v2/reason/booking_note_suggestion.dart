/// The "Gợi ý" chips of HF4 write into the note itself: the note is all the
/// booking sends, so what the doctor gets is what the user sees.

bool noteHasSuggestion(String note, String suggestion) =>
    note.toLowerCase().contains(suggestion.toLowerCase());

/// Adds [suggestion] to [note], or takes it out when it is there. Null when
/// it does not fit in [maxLength].
String? toggleNoteSuggestion(String note, String suggestion, int maxLength) {
  final at = note.toLowerCase().indexOf(suggestion.toLowerCase());
  if (at >= 0) {
    var before = note.substring(0, at).trimRight();
    var after = note.substring(at + suggestion.length).trimLeft();
    if (after.startsWith(',')) {
      after = after.substring(1).trimLeft();
    } else if (before.endsWith(',')) {
      before = before.substring(0, before.length - 1);
    }
    if (before.isEmpty) return after;
    if (after.isEmpty) return before;
    return RegExp(r'^[.,;!?]').hasMatch(after)
        ? '$before$after'
        : '$before $after';
  }
  final start = note.trimRight();
  final String next;
  if (start.isEmpty) {
    next = suggestion;
  } else if (RegExp(r'[.,;:!?\n]$').hasMatch(start)) {
    next = '$start $suggestion';
  } else {
    next = '$start, $suggestion';
  }
  return next.length > maxLength ? null : next;
}
