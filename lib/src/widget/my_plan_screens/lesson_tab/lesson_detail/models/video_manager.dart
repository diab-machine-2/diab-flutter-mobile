import 'dart:async';
import 'dart:io';
import 'package:better_player_plus/better_player_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/service/lesson_playback_service.dart';
import 'package:medical/src/widget/my_plan_screens/my_plan/models/completion_status.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'lesson_video_handle.dart';

class VideoManager implements LessonVideoHandle {
  VideoManager({
    required String? url,
    this.onPlay,
    this.onCompleted,
    this.placeHolder,
    this.onExitFullScreen,
    this.callbackByPercentVideo,
    this.callbackEventListener,
    this.percentCallbackDefault = 1,
    this.videoTitle,
    this.videoArtist,
    this.videoThumbnail,
  }) {
    print(
        '[VIDEO] ${_getTimestamp()} - VideoManager constructor called with URL: $url');
    _initializeController(url: url);
  }

  BetterPlayerController? _controller;
  final double percentCallbackDefault;
  final VoidCallback? onPlay;
  final Function(CustomPlayerEventType, Duration)? callbackEventListener;
  final VoidCallback? callbackByPercentVideo;
  final VoidCallback? onExitFullScreen;
  final VoidCallback? onCompleted;
  Widget? placeHolder;
  bool finishedVideo = false;
  bool callbackByPercentVideoSuccess = false;
  bool hasVideo = false;
  bool hasPlayed = false;
  bool _isInitializing = false;
  bool _isDisposed = false;
  bool _isPausing = false;
  bool _keepAliveActive = false;

  /// True while VideoWidget restores the position on a rebuilt player; see
  /// [beginRestore] / [endRestore].
  bool isRestoring = false;

  /// True between a play and the next pause/finish — i.e. the user expects
  /// the video to be playing. Unlike [_keepAliveActive] it survives a player
  /// exception, so a rebuilt player can resume playback.
  bool wasPlaying = false;
  Duration? videoDuration;
  int currentMillisecond = 0;
  CustomPlayerEventType? currentEventState;

  /// Bounded read-ahead. better_player_plus defaults maxBufferMs to ~109 min,
  /// so ExoPlayer keeps buffering a long lesson until its ~128 MB byte cap —
  /// held in the Java heap. Past 3/4 of the heap limit Android releases the
  /// (stopped) activity as soon as the screen locks ("low-mem"), which tears
  /// down the Flutter engine: audio stops and the lesson reopens at 00:00.
  static const BetterPlayerBufferingConfiguration _bufferingConfiguration =
      BetterPlayerBufferingConfiguration(
    minBufferMs: 15000,
    maxBufferMs: 30000,
    bufferForPlaybackMs: 2500,
    bufferForPlaybackAfterRebufferMs: 5000,
  );

  final String? videoTitle;
  final String? videoArtist;
  final String? videoThumbnail;

  StreamController<bool> _placeholderStreamController =
      StreamController.broadcast();

  String _getTimestamp() {
    return DateTime.now().toIso8601String().substring(11, 23); // HH:mm:ss.SSS
  }

  Future<BetterPlayerController?> get controller async {
    print(
        '[VIDEO] ${_getTimestamp()} - controller getter called - disposed: $_isDisposed, initializing: $_isInitializing');

    // Wait for initialization to complete
    int initWaitAttempts = 0;
    while (_isInitializing && initWaitAttempts < 100 && !_isDisposed) {
      await Future.delayed(Duration(milliseconds: 100));
      initWaitAttempts++;
    }

    if (_isDisposed) {
      print(
          '[VIDEO] ${_getTimestamp()} - controller getter aborted - disposed');
      return null;
    }

    // Wait for controller to be available
    int attempts = 0;
    while (_controller == null && hasVideo && attempts < 50 && !_isDisposed) {
      await Future.delayed(Duration(milliseconds: 100));
      attempts++;
    }

    if (_isDisposed) {
      print(
          '[VIDEO] ${_getTimestamp()} - controller getter aborted - disposed during wait');
      return null;
    }

    print(
        '[VIDEO] ${_getTimestamp()} - controller getter returning controller: ${_controller != null}');
    return (hasVideo && !_isDisposed) ? _controller : null;
  }

  Future<void> refreshUrl({required String? url}) async {
    print('[VIDEO] ${_getTimestamp()} - refreshUrl started');
    if (_isDisposed) return;

    finishedVideo = false;
    callbackByPercentVideoSuccess = false;
    hasPlayed = false;

    if (url == null || url.isEmpty) {
      try {
        await _controller?.seekTo(Duration.zero);
        await _controller?.pause();
      } catch (e) {
        print(
            '[VIDEO] ${_getTimestamp()} - Error seeking/pausing during refresh: $e');
      }
      hasVideo = false;
      return;
    } else {
      hasVideo = true;
    }

    if (_controller == null) {
      print(
          '[VIDEO] ${_getTimestamp()} - Controller is null, initializing new controller');
      await initController(url: url);
    } else {
      try {
        print(
            '[VIDEO] ${_getTimestamp()} - Setting up data source for existing controller');
        final dataSource = BetterPlayerDataSource(
          BetterPlayerDataSourceType.network,
          url,
          bufferingConfiguration: _bufferingConfiguration,
          notificationConfiguration: BetterPlayerNotificationConfiguration(
            showNotification: true,
            title: videoTitle ?? 'DiaB Lesson',
            author: videoArtist ?? 'DiaB',
            imageUrl: videoThumbnail,
          ),
          headers: {
            'User-Agent': 'diaB Video Player',
            'Accept': '*/*',
          },
        );

        await _controller!.setupDataSource(dataSource);
        print(
            '[VIDEO] ${_getTimestamp()} - Data source setup completed, waiting 1 second');
        await Future.delayed(Duration(milliseconds: 1000)); // Increased delay

        if (!_isDisposed) {
          await _controller?.seekTo(Duration.zero);
          await _controller?.pause();
          print(
              '[VIDEO] ${_getTimestamp()} - Seek to zero and pause completed');
        }
      } catch (e) {
        print("[VIDEO] ${_getTimestamp()} - Error refreshing URL: $e");
        // Reinitialize if refresh fails
        if (!_isDisposed) {
          await initController(url: url);
        }
      }
    }
    print('[VIDEO] ${_getTimestamp()} - refreshUrl completed');
  }

  Future<void> _initializeController({String? url}) async {
    if (_isInitializing || _isDisposed) return;

    print('[VIDEO] ${_getTimestamp()} - _initializeController started');
    _isInitializing = true;
    try {
      await initController(url: url);
    } catch (e) {
      print('[VIDEO] ${_getTimestamp()} - Error in _initializeController: $e');
      hasVideo = false;
    } finally {
      _isInitializing = false;
      print('[VIDEO] ${_getTimestamp()} - _initializeController completed');
    }
  }

  Future<void> initController({required String? url}) async {
    print(
        '[VIDEO] ${_getTimestamp()} - initController started - disposed: $_isDisposed, url: $url');
    if (_isDisposed) {
      print(
          '[VIDEO] ${_getTimestamp()} - initController aborted - already disposed');
      return;
    }

    if (url?.isNotEmpty != true) {
      print(
          '[VIDEO] ${_getTimestamp()} - initController aborted - no URL provided');
      hasVideo = false;
      return;
    }

    print(
        '[VIDEO] ${_getTimestamp()} - Initializing video controller for URL: $url');

    BetterPlayerController? newController;
    try {
      print('[VIDEO] ${_getTimestamp()} - Creating BetterPlayer configuration');
      // Create configuration with better error handling
      final configuration = BetterPlayerConfiguration(
        placeholder: placeHolder ?? _buildDefaultPlaceholder(),
        showPlaceholderUntilPlay: true,
        aspectRatio: 16 / 9,
        autoDetectFullscreenAspectRatio: true,
        autoDispose: false,
        expandToFill: false,
        allowedScreenSleep: false,
        fit: BoxFit.contain,
        deviceOrientationsAfterFullScreen: [
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ],
        systemOverlaysAfterFullScreen: [
          SystemUiOverlay.top,
          SystemUiOverlay.bottom,
        ],
        handleLifecycle: false,
        autoPlay: false,
        startAt: Duration.zero,
        controlsConfiguration: BetterPlayerControlsConfiguration(
          enableProgressText: true,
          enableProgressBar: true,
          enablePlayPause: true,
          enableMute: true,
          enableFullscreen: true,
          enableSubtitles: false,
          enableAudioTracks: false,
          enableOverflowMenu: true,
          enablePlaybackSpeed: true,
          progressBarPlayedColor: R.color.greenGradientBottom,
          progressBarHandleColor: R.color.greenGradientBottom,
        ),
      );

      print('[VIDEO] ${_getTimestamp()} - Creating BetterPlayerController');
      if (_isDisposed) {
        print(
            '[VIDEO] ${_getTimestamp()} - initController aborted - disposed during setup');
        return;
      }

      newController = BetterPlayerController(configuration);

      // Immediately check if disposed after controller creation
      if (_isDisposed) {
        print(
            '[VIDEO] ${_getTimestamp()} - initController aborted - disposed after controller creation, disposing controller');
        newController.dispose();
        return;
      }

      print('[VIDEO] ${_getTimestamp()} - Creating BetterPlayerDataSource');
      if (_isDisposed) {
        print(
            '[VIDEO] ${_getTimestamp()} - initController aborted - disposed during data source creation');
        newController.dispose();
        return;
      }

      BetterPlayerDataSource betterPlayerDataSource = BetterPlayerDataSource(
        BetterPlayerDataSourceType.network,
        url!,
        bufferingConfiguration: _bufferingConfiguration,
        notificationConfiguration: BetterPlayerNotificationConfiguration(
          showNotification: true,
          title: videoTitle ?? 'DiaB Lesson',
          author: videoArtist ?? 'DiaB',
          imageUrl: videoThumbnail,
        ),
        videoFormat: BetterPlayerVideoFormat.other,
      );

      if (_isDisposed) {
        print(
            '[VIDEO] ${_getTimestamp()} - initController aborted - disposed before data source setup');
        newController.dispose();
        return;
      }

      print(
          '[VIDEO] ${_getTimestamp()} - Setting up data source on controller');
      await newController.setupDataSource(betterPlayerDataSource);

      // CRITICAL: Immediately pause after setupDataSource to prevent auto-play
      try {
        await newController.pause();
        print('[VIDEO] ${_getTimestamp()} - Video paused immediately after setupDataSource');
      } catch (e) {
        print('[VIDEO] ${_getTimestamp()} - Error pausing after setupDataSource: $e');
      }

      // Critical check: Verify disposal state after async operation
      if (_isDisposed) {
        print(
            '[VIDEO] ${_getTimestamp()} - initController aborted - disposed after data source setup, disposing controller');
        // Force pause again before disposing to prevent audio
        try {
          await newController.pause();
        } catch (e) {
          print('[VIDEO] ${_getTimestamp()} - Error pausing before dispose: $e');
        }
        newController.dispose();
        return;
      }

      // Final disposal check before setting the controller
      if (_isDisposed) {
        print(
            '[VIDEO] ${_getTimestamp()} - initController aborted - disposed before adding event listeners');
        // Force pause before disposing to prevent audio
        try {
          await newController.pause();
        } catch (e) {
          print('[VIDEO] ${_getTimestamp()} - Error pausing before dispose: $e');
        }
        newController.dispose();
        return;
      }

      print('[VIDEO] ${_getTimestamp()} - Adding event listeners');
      // Add event listeners with null checks
      newController.addEventsListener(_handlePlayerEvent);

      final videoPlayerController = newController.videoPlayerController;
      if (videoPlayerController != null) {
        videoPlayerController
            .addListener(() => _handleVideoPlayerEvents(newController!));
      }

      // Final check before assignment - this prevents the background audio issue
      if (!_isDisposed) {
        hasVideo = true;
        _controller = newController;
        print(
            '[VIDEO] ${_getTimestamp()} - Video controller initialized successfully');
      } else {
        print(
            '[VIDEO] ${_getTimestamp()} - initController aborted - disposed before final assignment, disposing controller');
        // Force pause before disposing to prevent audio
        try {
          await newController.pause();
        } catch (e) {
          print('[VIDEO] ${_getTimestamp()} - Error pausing before dispose: $e');
        }
        newController.dispose();
        return;
      }
    } catch (e) {
      print(
          '[VIDEO] ${_getTimestamp()} - Error initializing video controller: $e');
      // Dispose the controller if it was created but initialization failed
      if (newController != null) {
        try {
          // Force pause before disposing to prevent audio
          await newController.pause();
        } catch (e) {
          print('[VIDEO] ${_getTimestamp()} - Error pausing before dispose: $e');
        }
        try {
          newController.dispose();
        } catch (disposeError) {
          print(
              '[VIDEO] ${_getTimestamp()} - Error disposing controller during cleanup: $disposeError');
        }
      }
      hasVideo = false;
      _controller = null;
      rethrow;
    }
  }

  Widget _buildDefaultPlaceholder() {
    return Container(
      color: R.color.black,
      child: Center(
        child: CircularProgressIndicator(
          color: Colors.white,
        ),
      ),
    );
  }

  void removeEventListeners() {
    try {
      print('[VIDEO] ${_getTimestamp()} - removeEventListeners begin');
      if (_controller != null && !_isDisposed) {
        _controller!.removeEventsListener(_handlePlayerEvent);

        final videoPlayerController = _controller!.videoPlayerController;
        if (videoPlayerController != null) {
          videoPlayerController
              .removeListener(() => _handleVideoPlayerEvents(_controller!));
        }
      }
      print('[VIDEO] ${_getTimestamp()} - removeEventListeners done');
    } catch (e) {
      print('[VIDEO] ${_getTimestamp()} - Error removing event listeners: $e');
    }
  }

  Future<void> _handlePlayerEvent(BetterPlayerEvent event) async {
    if (_isDisposed) return;

    try {
      switch (event.betterPlayerEventType) {
        case BetterPlayerEventType.play:
          if (finishedVideo) {
            checkCallbackEventListener(CustomPlayerEventType.videoReplay);
            finishedVideo = false;
          }

          // iOS: re-assert AVAudioSessionCategoryPlayback on every play.
          // better_player only sets it once when the player is created, and
          // other audio plugins in the app (audioplayers/just_audio/Zoom) can
          // change the shared session category afterwards; with a
          // non-playback category iOS stops the audio as soon as the screen
          // locks. (Android is left alone — this call would change its
          // audio-focus behaviour.)
          if (Platform.isIOS) {
            try {
              _controller?.setMixWithOthers(false);
            } catch (e) {
              print(
                  '[VIDEO] ${_getTimestamp()} - Error setting audio session: $e');
            }
          }

          if (!hasPlayed && onPlay != null && !isRestoring) {
            onPlay!();
            hasPlayed = true;
          }

          _placeholderStreamController.add(true);
          wasPlaying = true;
          _setPlaybackActive(true);
          break;

        case BetterPlayerEventType.pause:
          checkCallbackEventListener(CustomPlayerEventType.videoPause);
          wasPlaying = false;
          _setPlaybackActive(false);
          break;

        case BetterPlayerEventType.finished:
          wasPlaying = false;
          _setPlaybackActive(false);
          break;

        case BetterPlayerEventType.exception:
          _setPlaybackActive(false);
          break;

        case BetterPlayerEventType.progress:
          if (_controller?.videoPlayerController?.value != null) {
            final position = _controller!.videoPlayerController!.value.position;
            currentMillisecond = position.inMilliseconds;
          }
          break;

        case BetterPlayerEventType.seekTo:
          if (_controller?.videoPlayerController?.value != null) {
            final currentPosition = _controller!
                .videoPlayerController!.value.position.inMilliseconds;
            if (currentMillisecond > currentPosition) {
              checkCallbackEventListener(CustomPlayerEventType.videoPrevious);
            } else {
              checkCallbackEventListener(CustomPlayerEventType.videoFoward);
            }
          }
          break;

        case BetterPlayerEventType.hideFullscreen:
          // better_player_plus calls WakelockPlus.disable() right after it
          // emits hideFullscreen; re-take the wakelock once that has run if
          // the video is still playing inline.
          Future.delayed(const Duration(milliseconds: 500), () {
            if (!_isDisposed && _controller?.isPlaying() == true) {
              _setPlaybackActive(true);
            }
          });
          if (onExitFullScreen != null) {
            await Future.delayed(const Duration(seconds: 1));
            onExitFullScreen!.call();
          }
          break;

        default:
          break;
      }
    } catch (e) {
      print('[VIDEO] ${_getTimestamp()} - Error handling player event: $e');
    }
  }

  Future<void> _handleVideoPlayerEvents(
      BetterPlayerController controller) async {
    if (_isPausing || _isDisposed) return;

    try {
      final videoPlayerController = controller.videoPlayerController;
      if (videoPlayerController?.value == null) return;

      final value = videoPlayerController!.value;

      // Handle iOS-specific completion logic
      if (Platform.isIOS && value.duration != null) {
        final position = value.position.inMilliseconds;
        final duration = value.duration!.inMilliseconds;

        if (position >= duration && value.isPlaying) {
          _isPausing = true;
          try {
            await controller.pause();
            controller.exitFullScreen();
          } finally {
            _isPausing = false;
          }
        }
      }

      // Check if video is properly initialized
      if (value.initialized && value.duration != null) {
        final duration = value.duration!;
        final position = value.position;

        // Store video duration if not already set
        if (videoDuration == null && duration.inMilliseconds > 0) {
          videoDuration = duration;
        }

        // Handle video completion
        if (duration.inMilliseconds > 0 &&
            position >= duration &&
            value.isPlaying) {
          _isPausing = true;
          try {
            checkCallbackEventListener(CustomPlayerEventType.videoCompleted);
            controller.exitFullScreen();

            if (onExitFullScreen != null) {
              await Future.delayed(const Duration(seconds: 1));
              onExitFullScreen!.call();
            }

            await controller.pause();
            onCompleted?.call();
            finishedVideo = true;
          } finally {
            _isPausing = false;
          }
        }

        // Handle percentage callback
        if (!callbackByPercentVideoSuccess &&
            callbackByPercentVideo != null &&
            duration.inMilliseconds > 0) {
          final progressPercentage = position.inSeconds / duration.inSeconds;
          if (progressPercentage >= percentCallbackDefault) {
            callbackByPercentVideo!.call();
            callbackByPercentVideoSuccess = true;
          }
        }
      }
    } catch (e) {
      print(
          '[VIDEO] ${_getTimestamp()} - Error handling video player events: $e');
    }
  }

  /// While a video plays: keep the screen on (better_player_plus only does
  /// that in fullscreen) and, on Android, keep the mediaPlayback foreground
  /// service up so locking the screen doesn't cut the audio. Released on
  /// pause / finish / error / dispose.
  void _setPlaybackActive(bool active) {
    // The restore's internal play/pause isn't a user play; endRestore()
    // re-activates if playback should continue.
    if (active && isRestoring) return;
    // Only release what this manager took, so disposing/pausing an idle
    // player doesn't drop another player's keep-alive.
    if (!active && !_keepAliveActive) return;
    try {
      if (active) {
        if (!_keepAliveActive) {
          _keepAliveActive = true;
          PlaybackKeepAlive.acquire(videoTitle);
        } else {
          // Already counted; re-take the wakelock (e.g. after better_player
          // dropped it on leaving fullscreen).
          PlaybackKeepAlive.refresh(videoTitle);
        }
      } else {
        _keepAliveActive = false;
        PlaybackKeepAlive.release();
      }
    } catch (e) {
      print('[VIDEO] ${_getTimestamp()} - Error toggling playback keep-alive: $e');
    }
  }

  /// Starts a position restore on a freshly rebuilt player (see VideoWidget):
  /// the play → seek (→ pause) it does is not a user action, so it must not
  /// fire onPlay / tracking callbacks or toggle the keep-alive.
  void beginRestore() {
    isRestoring = true;
  }

  /// Ends a restore. If [playing], the user was playing before the player
  /// was rebuilt: mark it so and take the keep-alive.
  void endRestore({required bool playing}) {
    isRestoring = false;
    if (_isDisposed) return;
    if (playing) {
      wasPlaying = true;
      _setPlaybackActive(true);
    } else {
      wasPlaying = false;
    }
  }

  void checkCallbackEventListener(CustomPlayerEventType type) {
    if (isRestoring) return;
    try {
      if (callbackEventListener != null &&
              currentEventState != type &&
              !finishedVideo ||
          type == CustomPlayerEventType.videoReplay) {
        currentEventState = type;
        callbackEventListener!(type, videoDuration ?? Duration.zero);
      }
    } catch (e) {
      print(
          '[VIDEO] ${_getTimestamp()} - Error in callback event listener: $e');
    }
  }

  void stopCache() {
    try {
      if (_controller?.betterPlayerDataSource?.url != null) {
        final dataSource = BetterPlayerDataSource(
          BetterPlayerDataSourceType.network,
          _controller!.betterPlayerDataSource!.url,
          notificationConfiguration: BetterPlayerNotificationConfiguration(
            showNotification: true,
            title: videoTitle ?? 'DiaB Lesson',
            author: videoArtist ?? 'DiaB',
            imageUrl: videoThumbnail,
          ),
        );

        _controller?.stopPreCache(dataSource);
      }
    } catch (e) {
      print('[VIDEO] ${_getTimestamp()} - Error stopping cache: $e');
    }
  }

  @override
  Future<void> pause() async {
    final controller = _controller;
    if (_isDisposed || controller == null) return;
    try {
      await controller.pause();
    } catch (e) {
      print('[VIDEO] ${_getTimestamp()} - Error pausing: $e');
    }
  }

  @override
  void disposeAllVideo() {
    print('[VIDEO] ${_getTimestamp()} - disposeAllVideo started');
    _isDisposed = true;
    _isInitializing = false;
    hasVideo = false;
    _setPlaybackActive(false);

    try {
      print(
          '[VIDEO] ${_getTimestamp()} - disposeAllVideo closing placeholder stream');
      _placeholderStreamController.close();
      removeEventListeners();

      // Force pause immediately to stop any background audio
      try {
        _controller?.pause();
        print('[VIDEO] ${_getTimestamp()} - Controller paused during disposal');
      } catch (e) {
        print('[VIDEO] ${_getTimestamp()} - Error pausing during dispose: $e');
      }

      // Additional pause check for video player controller
      if (_controller?.videoPlayerController?.value.initialized == true) {
        try {
          _controller?.videoPlayerController?.pause();
        } catch (e) {
          print(
              '[VIDEO] ${_getTimestamp()} - Error pausing video player controller: $e');
        }
      }

      // Force dispose with aggressive cleanup
      try {
        _controller?.dispose(forceDispose: true);
      } catch (e) {
        print('[VIDEO] ${_getTimestamp()} - Error disposing controller: $e');
      }

      _controller = null;
      print('[VIDEO] ${_getTimestamp()} - disposeAllVideo completed');
    } catch (e) {
      print('[VIDEO] ${_getTimestamp()} - Error disposing video: $e');
    }
  }
}

/// Process-wide playback keep-alive (screen wakelock + Android
/// [LessonPlaybackService]). Both are global, so they're reference-counted
/// across VideoManager instances: released only when the last active player
/// lets go, so one player pausing/disposing can't drop another's keep-alive.
class PlaybackKeepAlive {
  PlaybackKeepAlive._();

  static int _activeCount = 0;

  /// Number of players currently holding the keep-alive.
  static int get activeCount => _activeCount;

  @visibleForTesting
  static void Function(String? title) onActivate = _activate;

  @visibleForTesting
  static void Function() onDeactivate = _deactivate;

  @visibleForTesting
  static void debugReset() {
    _activeCount = 0;
    onActivate = _activate;
    onDeactivate = _deactivate;
  }

  static void _activate(String? title) {
    WakelockPlus.enable();
    LessonPlaybackService.start(title: title);
  }

  static void _deactivate() {
    WakelockPlus.disable();
    LessonPlaybackService.stop();
  }

  static void acquire(String? title) {
    _activeCount++;
    onActivate(title);
  }

  /// Re-applies the keep-alive for a player that already holds it.
  static void refresh(String? title) {
    if (_activeCount > 0) onActivate(title);
  }

  static void release() {
    if (_activeCount == 0) return;
    _activeCount--;
    if (_activeCount == 0) onDeactivate();
  }
}
