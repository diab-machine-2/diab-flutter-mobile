/// What the lesson page needs from the player of the current section's
/// video, whichever player it is: [VideoManager] (BetterPlayer, direct
/// MP4/HLS links) or [YoutubeVideoManager] (official YouTube IFrame player).
///
/// The page only pauses (back, navigating to the review page) and disposes
/// (leaving the page, changing section); everything else stays inside the
/// player's own manager.
abstract class LessonVideoHandle {
  /// Pauses playback. Safe to call before the player is ready or after
  /// [disposeAllVideo].
  Future<void> pause();

  /// Stops playback and releases the player. Idempotent.
  void disposeAllVideo();
}
