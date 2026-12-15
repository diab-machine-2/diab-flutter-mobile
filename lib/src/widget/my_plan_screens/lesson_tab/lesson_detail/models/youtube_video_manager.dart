import 'package:flutter/foundation.dart';
import 'package:medical/src/widget/my_plan_screens/my_plan/models/completion_status.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'lesson_video_handle.dart';
import 'video_manager.dart' show PlaybackKeepAlive;

/// States reported by the YouTube IFrame API (`YT.PlayerState`).
class YoutubePlayerState {
  YoutubePlayerState._();

  static const int unstarted = -1;
  static const int ended = 0;
  static const int playing = 1;
  static const int paused = 2;
  static const int buffering = 3;
  static const int cued = 5;
}

/// Lesson-side logic for a YouTube section played in the official IFrame
/// player (see `YoutubeIframePlayer`).
///
/// Turns the raw player events into the same lesson callbacks the
/// BetterPlayer-based [VideoManager] fires, so the completion flow is
/// unchanged: [onPlay] on the first play, [callbackByPercentVideo] once at
/// [percentCallbackDefault], [onCompleted] at the end, and
/// [callbackEventListener] for analytics (pause / seek / completed / replay).
///
/// Unlike [VideoManager] it never keeps playback alive in the background:
/// YouTube doesn't allow background play, so the screen is only kept on
/// while the video plays (wakelock), and the widget pauses the video when the
/// app goes to the background.
class YoutubeVideoManager implements LessonVideoHandle {
  YoutubeVideoManager({
    this.onPlay,
    this.onCompleted,
    this.callbackByPercentVideo,
    this.callbackEventListener,
    this.percentCallbackDefault = 1,
  });

  final VoidCallback? onPlay;
  final VoidCallback? onCompleted;
  final VoidCallback? callbackByPercentVideo;
  final Function(CustomPlayerEventType, Duration)? callbackEventListener;
  final double percentCallbackDefault;

  /// Sends a pause to the player; set by the widget once the player exists.
  Future<void> Function()? pauseCommand;

  bool hasPlayed = false;
  bool finishedVideo = false;
  bool callbackByPercentVideoSuccess = false;
  bool isPlaying = false;
  bool get isDisposed => _isDisposed;

  Duration videoDuration = Duration.zero;
  Duration position = Duration.zero;
  CustomPlayerEventType? currentEventState;

  bool _isDisposed = false;
  bool _wakelockHeld = false;
  bool _hasProgressBaseline = false;

  /// Progress jumps bigger than this between two ticks are a seek.
  @visibleForTesting
  static const Duration seekThreshold = Duration(seconds: 3);

  /// Called with each `YT.PlayerState` change.
  void onStateChange(int state, {Duration? position, Duration? duration}) {
    if (_isDisposed) return;
    _updateTimes(position: position, duration: duration);
    switch (state) {
      case YoutubePlayerState.playing:
        if (finishedVideo) {
          _emit(CustomPlayerEventType.videoReplay);
          finishedVideo = false;
        }
        if (!hasPlayed) {
          hasPlayed = true;
          onPlay?.call();
        }
        isPlaying = true;
        _setWakelock(true);
        break;
      case YoutubePlayerState.paused:
        isPlaying = false;
        _emit(CustomPlayerEventType.videoPause);
        _setWakelock(false);
        break;
      case YoutubePlayerState.ended:
        isPlaying = false;
        _setWakelock(false);
        if (!finishedVideo) {
          _emit(CustomPlayerEventType.videoCompleted);
          onCompleted?.call();
          finishedVideo = true;
        }
        // Reaching the end also passes the percentage milestone (e.g. the
        // user dragged straight to the end).
        _checkPercent(force: true);
        break;
      default:
        break;
    }
  }

  /// Called on each periodic progress tick while the page is open.
  void onProgress(Duration position, Duration duration) {
    if (_isDisposed) return;
    final previous = this.position;
    _updateTimes(position: position, duration: duration);
    final delta = position - previous;
    // The first tick only sets the baseline: a player that opens mid-video
    // (e.g. a `start` offset) is not a user seek.
    if (_hasProgressBaseline) {
      if (delta > seekThreshold + const Duration(seconds: 1)) {
        _emit(CustomPlayerEventType.videoFoward);
      } else if (delta < -const Duration(seconds: 1)) {
        _emit(CustomPlayerEventType.videoPrevious);
      }
    }
    _hasProgressBaseline = true;
    _checkPercent();
  }

  void _updateTimes({Duration? position, Duration? duration}) {
    if (duration != null && duration > Duration.zero) {
      videoDuration = duration;
    }
    if (position != null) this.position = position;
  }

  void _checkPercent({bool force = false}) {
    if (callbackByPercentVideoSuccess || callbackByPercentVideo == null) return;
    final totalMs = videoDuration.inMilliseconds;
    if (totalMs <= 0) return;
    final reached = position.inMilliseconds / totalMs >= percentCallbackDefault;
    if (reached || force) {
      callbackByPercentVideoSuccess = true;
      callbackByPercentVideo!.call();
    }
  }

  /// Same de-duplication as [VideoManager.checkCallbackEventListener]: one
  /// event per state change, nothing after the end except a replay.
  void _emit(CustomPlayerEventType type) {
    final listener = callbackEventListener;
    if (listener == null) return;
    if ((currentEventState != type && !finishedVideo) ||
        type == CustomPlayerEventType.videoReplay) {
      currentEventState = type;
      try {
        listener(type, videoDuration);
      } catch (e) {
        debugPrint('[YT] callbackEventListener failed: $e');
      }
    }
  }

  /// Keeps the screen on while the video plays inline. Leaves the wakelock
  /// alone when a BetterPlayer/audio keep-alive also holds it.
  void _setWakelock(bool on) {
    if (on == _wakelockHeld) return;
    _wakelockHeld = on;
    if (!on && PlaybackKeepAlive.activeCount > 0) return;
    try {
      (on ? WakelockPlus.enable() : WakelockPlus.disable())
          .catchError((Object e) => debugPrint('[YT] wakelock toggle failed: $e'));
    } catch (e) {
      debugPrint('[YT] wakelock toggle failed: $e');
    }
  }

  @override
  Future<void> pause() async {
    if (_isDisposed) return;
    try {
      await pauseCommand?.call();
    } catch (e) {
      debugPrint('[YT] pause failed: $e');
    }
  }

  @override
  void disposeAllVideo() {
    if (_isDisposed) return;
    // Pause first: the WebView may outlive this call by a frame.
    pause();
    _isDisposed = true;
    isPlaying = false;
    _setWakelock(false);
    pauseCommand = null;
  }
}
