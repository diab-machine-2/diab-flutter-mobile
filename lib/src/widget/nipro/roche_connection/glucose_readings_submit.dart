/// Sends meter readings to the server, then runs the follow-up work.
///
/// - [post] throws or returns false: returns false and never runs
///   [afterSuccess], so the sync cache is not moved past readings the server
///   did not receive.
/// - [afterSuccess] throws (cache write, tracking): still returns true,
///   because the readings are saved. Showing "failed" here would make the
///   user send them again.
///
/// Every caught error goes to [onError].
Future<bool> submitGlucoseReadings({
  required Future<bool> Function() post,
  required Future<void> Function() afterSuccess,
  required void Function(Object error, StackTrace stack) onError,
}) async {
  final bool saved;
  try {
    saved = await post();
  } catch (e, s) {
    onError(e, s);
    return false;
  }
  if (!saved) return false;
  try {
    await afterSuccess();
  } catch (e, s) {
    onError(e, s);
  }
  return true;
}
