/// Opens the lesson or activity a deep link asked for.
///
/// BranchioLinkConfig skips new activity links while an activity navigation
/// is in progress: `consumeActivityId()` sets that guard and
/// `removeActivityId()` clears it. The guard used to stay set for the rest of
/// the session when a lesson link won over an activity, or when opening the
/// activity threw, so every later activity link was ignored.
Future<void> openContentDeeplink({
  required String? lessonId,
  required bool hasActivity,
  required String? Function() consumeActivityId,
  required void Function() releaseActivity,
  required void Function() showLibrary,
  required void Function() showProgram,
  required Future<void> Function(String activityId) openActivity,
}) async {
  if (lessonId != null) {
    // The lesson wins. An activity id that came with it is dropped, as
    // before, but the guard is released.
    if (hasActivity) releaseActivity();
    showLibrary();
    return;
  }
  final activityId = consumeActivityId();
  if (activityId == null) return;
  try {
    showProgram();
    await openActivity(activityId);
  } finally {
    releaseActivity();
  }
}
