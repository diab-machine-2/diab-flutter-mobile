import 'package:better_player_plus/better_player_plus.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/utils/youtube_video_extractor.dart';
import 'package:medical/src/widget/my_plan_screens/lesson_tab/lesson_detail/models/lesson_video_handle.dart';
import 'package:medical/src/widget/my_plan_screens/lesson_tab/lesson_detail/models/video_manager.dart';
import 'package:medical/src/widget/my_plan_screens/lesson_tab/lesson_detail/models/youtube_video_manager.dart';
import 'package:medical/src/widget/my_plan_screens/my_plan/models/completion_status.dart';
import 'package:medical/src/widgets/gap_widget.dart';
import 'package:medical/src/widgets/youtube_iframe_player.dart';
import 'package:url_launcher/url_launcher.dart';

class VideoWidget extends StatefulWidget {
  VideoWidget({
    required this.url,
    required this.onComplete,
    this.onPlay,
    this.callbackByPercentVideo,
    this.percentCallbackDefault = 1,
    required this.setVideoManager,
    this.callbackEventListener,
    this.videoTitle,
    this.videoArtist,
    this.videoThumbnail,
    this.isYouTubeLink = false,
  });

  final String url;
  final VoidCallback onComplete;
  final VoidCallback? onPlay;
  final VoidCallback? callbackByPercentVideo;
  final Function(CustomPlayerEventType, Duration)? callbackEventListener;
  final double percentCallbackDefault;
  /// Receives the manager of the player built for [url]: a [VideoManager]
  /// (BetterPlayer) or, for YouTube links, a [YoutubeVideoManager].
  final Function(LessonVideoHandle) setVideoManager;
  final String? videoTitle;
  final String? videoArtist;
  final String? videoThumbnail;
  final bool isYouTubeLink;

  @override
  _VideoWidgetState createState() => _VideoWidgetState();
}

class _VideoWidgetState extends State<VideoWidget> with WidgetsBindingObserver {
  String? url;
  VideoManager? videoManager;
  bool isInitializing = true;
  BetterPlayerController? playerController;
  bool hasError = false;
  String? errorMessage;
  int retryCount = 0;
  static const int maxRetries = 1;
  bool _isDisposed = false;
  bool _isInitializing = false;

  /// Playback position to restore after the player is rebuilt on app resume
  /// (see [didChangeAppLifecycleState]); null when nothing to restore.
  Duration? _positionToRestore;

  /// Whether to resume playback after restoring [_positionToRestore].
  bool _resumePlaybackAfterRestore = false;

  /// One-shot flags carried from the errored manager to the rebuilt one, so
  /// onPlay and the completion-percentage callback don't fire a second time.
  bool _carryHasPlayed = false;
  bool _carryPercentCallbackDone = false;

  /// When the app last resumed; a player exception shortly after this is
  /// treated like an error that happened while backgrounded.
  DateTime? _resumedAt;
  static const Duration _resumeErrorWindow = Duration(seconds: 5);

  /// True while [_rebuildPlayerKeepingPosition] is rebuilding the player.
  bool _isRebuilding = false;

  String _getTimestamp() {
    return DateTime.now().toIso8601String().substring(11, 23); // HH:mm:ss.SSS
  }

  // ---- YouTube (official IFrame player) ----

  /// Manager of the YouTube player; null when [url] isn't a YouTube link.
  YoutubeVideoManager? _youtubeManager;

  /// Player error code, null while there's no error (YouTube only).
  int? _youtubeErrorCode;

  /// Bumped by "Thử lại" to rebuild the WebView from scratch.
  int _youtubeAttempt = 0;

  bool get _isYoutube => widget.isYouTubeLink || isYouTubeLink(widget.url);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    url = widget.url;
    debugPrint(
        '[VIDEO][${_getTimestamp()}] VideoWidget.initState url=$url isYouTube=${widget.isYouTubeLink}');
    if (_isYoutube) {
      _initYoutube();
    } else {
      initializeVideo();
    }
  }

  @override
  void didUpdateWidget(VideoWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      url = widget.url;
      retryCount = 0;
      _clearRestoreState();
      debugPrint(
          '[VIDEO][${_getTimestamp()}] VideoWidget.didUpdateWidget url changed to $url');
      _disposeYoutube();
      if (_isYoutube) {
        // A BetterPlayer from the previous (non-YouTube) section must go.
        _cleanup(isFullDisposal: false);
        setState(_initYoutube);
      } else {
        _cleanupAndRefresh();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    debugPrint(
        '[VIDEO][${_getTimestamp()}] VideoWidget.dispose called, starting cleanup');
    _isDisposed = true;
    _isInitializing = false;
    _disposeYoutube();
    _cleanup(isFullDisposal: true);
    super.dispose();
  }

  void _initYoutube() {
    _youtubeErrorCode = null;
    final manager = YoutubeVideoManager(
      onPlay: widget.onPlay,
      onCompleted: widget.onComplete,
      callbackByPercentVideo: widget.callbackByPercentVideo,
      callbackEventListener: widget.callbackEventListener,
      percentCallbackDefault: widget.percentCallbackDefault,
    );
    _youtubeManager = manager;
    isInitializing = false;
    hasError = false;
    widget.setVideoManager(manager);
  }

  void _disposeYoutube() {
    _youtubeManager?.disposeAllVideo();
    _youtubeManager = null;
  }

  void _retryYoutube() {
    if (!mounted || _isDisposed) return;
    // Keep the one-shot flags: a retry must not fire onPlay / the 50%
    // callback a second time.
    final previous = _youtubeManager;
    _disposeYoutube();
    setState(() {
      _youtubeAttempt++;
      _initYoutube();
      _youtubeManager!
        ..hasPlayed = previous?.hasPlayed ?? false
        ..callbackByPercentVideoSuccess =
            previous?.callbackByPercentVideoSuccess ?? false;
    });
  }

  Widget _buildYoutube() {
    final code = _youtubeErrorCode;
    if (code != null) return _buildYoutubeError(code);
    final manager = _youtubeManager;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: YoutubeIframePlayer(
        key: ValueKey('${widget.url}#$_youtubeAttempt'),
        url: widget.url,
        onPauseCommandReady: (pause) => manager?.pauseCommand = pause,
        onStateChange: (state, position, duration) => manager?.onStateChange(
            state,
            position: position,
            duration: duration),
        onProgress: (position, duration) =>
            manager?.onProgress(position, duration),
        onError: (code) {
          if (!mounted || _isDisposed) return;
          setState(() => _youtubeErrorCode = code);
        },
      ),
    );
  }

  Widget _buildYoutubeError(int code) {
    final blocked = YoutubeIframePlayer.isEmbedBlocked(code);
    final unavailable = YoutubeIframePlayer.isVideoUnavailable(code);
    final message = blocked
        ? R.string.youtube_embed_blocked.tr()
        : unavailable
            ? R.string.youtube_video_unavailable.tr()
            : R.string.video_load_error.tr();
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        color: R.color.black,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, color: R.color.white, size: 40),
            GapH(12),
            Text(
              message,
              style: TextStyle(color: R.color.white, fontSize: 12),
              textAlign: TextAlign.center,
            ),
            GapH(12),
            Wrap(
              spacing: 12,
              alignment: WrapAlignment.center,
              children: [
                if (!blocked && !unavailable)
                  ElevatedButton(
                    onPressed: _retryYoutube,
                    child: Text(R.string.retry.tr()),
                  ),
                if (!unavailable)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: R.color.white,
                      side: BorderSide(color: R.color.white),
                    ),
                    onPressed: () => launchUrl(Uri.parse(widget.url),
                        mode: LaunchMode.externalApplication),
                    child: Text(R.string.watch_on_youtube.tr()),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _cleanup({bool isFullDisposal = false}) {
    try {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] VideoWidget._cleanup begin - isInitializing: $_isInitializing, isFullDisposal: $isFullDisposal');
      if (isFullDisposal) {
        _isDisposed = true;
      }
      _isInitializing = false;

      // IMPORTANT: Pause playerController FIRST before disposing videoManager
      // because videoManager.disposeAllVideo() will dispose the controller
      // and playerController might be the same object
      if (playerController != null) {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] Pausing player controller before disposal');
        try {
          // Check if controller is still valid before pausing
          final videoPlayerController = playerController!.videoPlayerController;
          if (videoPlayerController != null &&
              videoPlayerController.value.initialized == true &&
              !videoPlayerController.value.hasError) {
            playerController!.pause();
            debugPrint('[VIDEO][${_getTimestamp()}] Player controller paused');

            // Additional pause for video player controller if available
            try {
              videoPlayerController.pause();
              debugPrint(
                  '[VIDEO][${_getTimestamp()}] Video player controller paused');
            } catch (e) {
              debugPrint(
                  '[VIDEO][${_getTimestamp()}] Error pausing video player controller: $e');
            }
          }
        } catch (e) {
          debugPrint(
              '[VIDEO][${_getTimestamp()}] Error pausing player controller: $e');
        }

        // Don't dispose playerController here - it will be disposed by videoManager
        playerController = null;
      }

      // Now dispose video manager (which will dispose the controller)
      if (videoManager != null) {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] Disposing video manager during cleanup');
        try {
          videoManager?.disposeAllVideo();
        } catch (e) {
          debugPrint(
              '[VIDEO][${_getTimestamp()}] Error disposing video manager: $e');
        }
        videoManager = null;
      }

      debugPrint('[VIDEO][${_getTimestamp()}] VideoWidget._cleanup completed');
    } catch (e) {
      debugPrint('[VIDEO][${_getTimestamp()}] Error during cleanup: $e');
      // Try to clean up safely
      try {
        if (playerController != null) {
          try {
            final videoPlayerController =
                playerController!.videoPlayerController;
            if (videoPlayerController != null &&
                videoPlayerController.value.initialized == true &&
                !videoPlayerController.value.hasError) {
              playerController?.pause();
            }
          } catch (e2) {
            debugPrint(
                '[VIDEO][${_getTimestamp()}] Error pausing player controller in catch: $e2');
          }
        }
      } catch (e2) {
        debugPrint('[VIDEO][${_getTimestamp()}] Error in catch block: $e2');
      }
      try {
        videoManager?.disposeAllVideo();
      } catch (e3) {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] Error disposing video manager in catch: $e3');
      }
      playerController = null;
      videoManager = null;
      debugPrint('[VIDEO][${_getTimestamp()}] VideoWidget._cleanup done');
    }
  }

  void _cleanupAndRefresh() {
    debugPrint('[VIDEO][${_getTimestamp()}] _cleanupAndRefresh called');
    _cleanup(isFullDisposal: false); // Don't mark as disposed during refresh
    playerController = null;
    videoManager = null;
    if (!_isDisposed) {
      _refreshVideo();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
        debugPrint('App paused/inactive - keeping video audio playing');
        break;
      case AppLifecycleState.resumed:
        debugPrint('App resumed');
        _resumedAt = DateTime.now();
        if (playerController != null &&
            playerController!.videoPlayerController?.value.hasError == true) {
          // The player errored while backgrounded (e.g. the stream was cut
          // after the OS suspended playback on screen lock). _refreshVideo
          // builds a brand-new controller that starts at 00:00, so remember
          // where the user was and seek back there once it's ready.
          _rebuildPlayerKeepingPosition();
        }
        break;
      case AppLifecycleState.detached:
        if (playerController?.videoPlayerController?.value.initialized ==
            true) {
          playerController?.pause();
        }
        break;
      default:
        break;
    }
  }

  /// Rebuilds an errored player, restoring the position (the errored
  /// controller often reports 0 — fall back to the last progress event the
  /// manager saw) and resuming playback if the user was playing.
  void _rebuildPlayerKeepingPosition() {
    // The resume check and the exception listener can both fire for the same
    // failure; a second concurrent rebuild would dispose the first player
    // mid-restore and lose the position.
    if (_isRebuilding) return;
    _isRebuilding = true;
    final position = playerController?.videoPlayerController?.value.position;
    final lastKnownMs = videoManager?.currentMillisecond ?? 0;
    if (position != null && position > Duration.zero) {
      _positionToRestore = position;
    } else if (lastKnownMs > 0) {
      _positionToRestore = Duration(milliseconds: lastKnownMs);
    }
    _resumePlaybackAfterRestore = videoManager?.wasPlaying == true;
    _carryHasPlayed = videoManager?.hasPlayed == true;
    _carryPercentCallbackDone =
        videoManager?.callbackByPercentVideoSuccess == true;
    debugPrint(
        '[VIDEO][${_getTimestamp()}] Rebuilding errored player - restore=$_positionToRestore play=$_resumePlaybackAfterRestore');
    _refreshVideo().whenComplete(() {
      _isRebuilding = false;
      // Don't let a restore that never got applied (e.g. the rebuild failed)
      // leak into a later manual retry.
      _clearRestoreState();
    });
  }

  void _clearRestoreState() {
    _positionToRestore = null;
    _resumePlaybackAfterRestore = false;
    _carryHasPlayed = false;
    _carryPercentCallbackDone = false;
  }

  /// Catches a player exception that only surfaces right after the app comes
  /// back (the stream was cut while locked, ExoPlayer reports it on resume).
  void _onPlayerEvent(BetterPlayerEvent event) {
    if (event.betterPlayerEventType != BetterPlayerEventType.exception) return;
    final resumedAt = _resumedAt;
    if (resumedAt == null ||
        DateTime.now().difference(resumedAt) > _resumeErrorWindow) {
      return;
    }
    _resumedAt = null; // handle once per resume
    if (!mounted || _isDisposed) return;
    _rebuildPlayerKeepingPosition();
  }

  bool isYouTubeLink(String? url) => YoutubeVideoExtractor.isYoutubeLink(url);

  Future<void> _refreshVideo() async {
    debugPrint(
        '[VIDEO][${_getTimestamp()}] _refreshVideo called - mounted: $mounted, disposed: $_isDisposed');
    if (!mounted || _isDisposed) {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] _refreshVideo aborted - not mounted or disposed');
      return;
    }

    setState(() {
      isInitializing = true;
      hasError = false;
      errorMessage = null;
    });

    await _initializeVideoWithRetry();
  }

  Future<void> initializeVideo() async {
    if (_isDisposed) {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] initializeVideo aborted - already disposed');
      return;
    }
    _isInitializing = true;
    debugPrint('[VIDEO][${_getTimestamp()}] initializeVideo started');
    await _initializeVideoWithRetry();

    // Check disposal state before completing initialization
    if (_isDisposed) {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] initializeVideo aborted - disposed during initialization');
      return;
    }

    _isInitializing = false;
    debugPrint('[VIDEO][${_getTimestamp()}] initializeVideo completed');
  }

  Future<void> _initializeVideoWithRetry() async {
    debugPrint(
        '[VIDEO][${_getTimestamp()}] _initializeVideoWithRetry started - mounted: $mounted, disposed: $_isDisposed');
    if (!mounted || _isDisposed) {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] _initializeVideoWithRetry aborted - not mounted or disposed');
      return;
    }

    // YouTube links never get here: they play in the official IFrame player
    // (see _buildYoutube). This path is for direct MP4/HLS links only.
    final String? finalUrl = url;

    if (finalUrl == null || finalUrl.isEmpty) {
      debugPrint('[VIDEO][${_getTimestamp()}] No video URL provided');
      if (mounted && !_isDisposed) {
        setState(() {
          isInitializing = false;
          hasError = true;
          errorMessage = 'No video URL provided';
        });
      }
      return;
    }

    // Update the working URL
    url = finalUrl;

    // // Validate URL
    // final isValidUrl = await _validateVideoUrl(finalUrl);
    // if (!isValidUrl) {
    //   if (mounted) {
    //     setState(() {
    //       isInitializing = false;
    //       hasError = true;
    //       errorMessage = 'Invalid video URL or unsupported format';
    //     });
    //   }
    //   return;
    // }

    // Attempt initialization with retry logic
    for (int attempt = 0; attempt <= maxRetries; attempt++) {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] Initialization attempt ${attempt + 1}/${maxRetries + 1} - mounted: $mounted, disposed: $_isDisposed');
      if (!mounted || _isDisposed) {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] Initialization attempt ${attempt + 1} aborted - not mounted or disposed');
        return;
      }

      try {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] Initialization attempt ${attempt + 1}/${maxRetries + 1} for URL: $finalUrl');

        if (_isDisposed) {
          debugPrint(
              '[VIDEO][${_getTimestamp()}] Initialization attempt ${attempt + 1} aborted - disposed before video manager creation');
          return;
        }

        await _createVideoManager();

        if (_isDisposed) {
          debugPrint(
              '[VIDEO][${_getTimestamp()}] Initialization attempt ${attempt + 1} aborted - disposed after video manager creation');
          return;
        }

        // Wait for controller with shorter timeout
        playerController = await _getControllerWithRetry();

        if (playerController == null) {
          throw Exception('Failed to get video controller');
        }

        if (_isDisposed) {
          debugPrint(
              '[VIDEO][${_getTimestamp()}] Initialization attempt ${attempt + 1} aborted - disposed after controller creation');
          // Force pause the controller before returning to prevent audio
          try {
            playerController?.pause();
          } catch (e) {
            debugPrint(
                '[VIDEO][${_getTimestamp()}] Error pausing controller after disposal: $e');
          }
          return;
        }

        // Check video readiness with shorter timeout
        final isReady = await _waitForVideoReady(maxAttempts: 30);

        // Check disposal state after waiting for video ready
        if (_isDisposed) {
          debugPrint(
              '[VIDEO][${_getTimestamp()}] Initialization attempt ${attempt + 1} aborted - disposed after video ready check');
          // Force pause the controller before returning to prevent audio
          try {
            playerController?.pause();
          } catch (e) {
            debugPrint(
                '[VIDEO][${_getTimestamp()}] Error pausing controller after disposal: $e');
          }
          return;
        }

        if (isReady) {
          debugPrint(
              '[VIDEO][${_getTimestamp()}] Video successfully initialized on attempt ${attempt + 1}');
          playerController?.addEventsListener(_onPlayerEvent);
          final restore = _positionToRestore;
          final resumePlayback = _resumePlaybackAfterRestore;
          _positionToRestore = null;
          _resumePlaybackAfterRestore = false;
          if (restore != null) {
            final manager = videoManager;
            final controller = playerController;
            final volume =
                controller?.videoPlayerController?.value.volume ?? 1.0;
            // The play below is only a means to seek; keep it silent and
            // invisible to analytics / keep-alive unless playback resumes.
            manager?.beginRestore();
            try {
              await controller?.setVolume(0);
              // Play BEFORE seeking: on Android, better_player_plus sets up
              // its media notification on a new player's first play and
              // that does exoPlayer.seekTo(0), wiping any earlier seek.
              await controller?.play();
              await controller?.seekTo(restore);
              if (!resumePlayback) {
                await controller?.pause();
              }
            } catch (e) {
              debugPrint(
                  '[VIDEO][${_getTimestamp()}] Error restoring position: $e');
            } finally {
              try {
                await controller?.setVolume(volume);
              } catch (e) {
                debugPrint(
                    '[VIDEO][${_getTimestamp()}] Error restoring volume: $e');
              }
              manager?.endRestore(
                  playing:
                      resumePlayback && controller?.isPlaying() == true);
            }
          }
          if (mounted && !_isDisposed) {
            setState(() {
              isInitializing = false;
              hasError = false;
            });
          }
          return;
        } else {
          // Force pause before throwing exception to prevent audio
          try {
            playerController?.pause();
          } catch (e) {
            debugPrint(
                '[VIDEO][${_getTimestamp()}] Error pausing controller before exception: $e');
          }
          throw Exception('Video metadata failed to load (duration = 0)');
        }
      } catch (e) {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] Attempt ${attempt + 1} failed: $e');

        // Force pause controller before handling error to prevent audio
        try {
          playerController?.pause();
        } catch (e2) {
          debugPrint(
              '[VIDEO][${_getTimestamp()}] Error pausing controller in catch block: $e2');
        }

        if (attempt < maxRetries) {
          // Check disposal state before retry
          if (_isDisposed) {
            debugPrint(
                '[VIDEO][${_getTimestamp()}] Retry aborted - disposed during cleanup');
            return;
          }

          // Clean up failed attempt
          _cleanup(isFullDisposal: false);
          playerController = null;
          videoManager = null;

          // Check disposal state before delay
          if (_isDisposed) {
            debugPrint(
                '[VIDEO][${_getTimestamp()}] Retry aborted - disposed before delay');
            return;
          }

          // Shorter wait before retry
          await Future.delayed(Duration(seconds: 1));

          // Check disposal state after delay
          if (_isDisposed) {
            debugPrint(
                '[VIDEO][${_getTimestamp()}] Retry aborted - disposed after delay');
            return;
          }

          debugPrint('[VIDEO][${_getTimestamp()}] Retrying in 1 second...');
        } else {
          if (mounted && !_isDisposed) {
            setState(() {
              isInitializing = false;
              hasError = true;
              errorMessage =
                  'Video failed to load after ${maxRetries + 1} attempts. This may be due to network issues or incompatible video format.';
            });
          }
        }
      }
    }
  }

  Future<void> _createVideoManager() async {
    debugPrint(
        '[VIDEO][${_getTimestamp()}] _createVideoManager called - mounted: $mounted, disposed: $_isDisposed, isInitializing: $_isInitializing');
    if (!mounted || _isDisposed) {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] _createVideoManager aborted - not mounted or disposed');
      return;
    }

    // Prevent multiple video managers from being created
    if (videoManager != null) {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] Video manager already exists, disposing old one');
      videoManager?.disposeAllVideo();
      videoManager = null;
    }

    // Double check disposal state before creating new manager
    if (_isDisposed) {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] _createVideoManager aborted - disposed during cleanup');
      return;
    }

    videoManager = VideoManager(
      url: url,
      callbackEventListener: widget.callbackEventListener,
      onPlay: widget.onPlay,
      callbackByPercentVideo: widget.callbackByPercentVideo,
      percentCallbackDefault: widget.percentCallbackDefault,
      onCompleted: widget.onComplete,
      // diaB logo thumbnail until the first play (ic_thumbnail), not the
      // "Sống khoẻ cùng Đái tháo đường" artwork (ic_thumbnail1).
      placeHolder: Container(
        color: Colors.black,
        child: Image.asset(
          R.drawable.ic_thumbnail,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        ),
      ),
      onExitFullScreen: () {},
      videoTitle: widget.videoTitle,
      videoArtist: widget.videoArtist,
      videoThumbnail: widget.videoThumbnail,
    );
    if (_positionToRestore != null) {
      videoManager!
        ..hasPlayed = _carryHasPlayed
        ..callbackByPercentVideoSuccess = _carryPercentCallbackDone;
    }

    if (mounted && !_isDisposed) {
      debugPrint('[VIDEO][${_getTimestamp()}] Setting video manager in parent');
      widget.setVideoManager(videoManager!);
    } else {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] Not setting video manager - not mounted or disposed');
    }
  }

  Future<BetterPlayerController?> _getControllerWithRetry() async {
    int attempts = 0;
    while (attempts < 20 && mounted && !_isDisposed) {
      // Check disposal state before each attempt
      if (_isDisposed) {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] _getControllerWithRetry aborted - disposed during retry');
        return null;
      }

      try {
        final controller = await videoManager?.controller;
        if (controller != null) {
          debugPrint(
              '[VIDEO][${_getTimestamp()}] Controller obtained successfully');
          return controller;
        }
      } catch (e) {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] Error getting controller (attempt ${attempts + 1}): $e');
      }

      // Check disposal state before delay
      if (_isDisposed) {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] _getControllerWithRetry aborted - disposed before delay');
        return null;
      }

      await Future.delayed(Duration(milliseconds: 500));
      attempts++;
    }
    return null;
  }

  Future<bool> _waitForVideoReady({int maxAttempts = 30}) async {
    if (playerController == null || _isDisposed) return false;

    int attempts = 0;

    while (attempts < maxAttempts && mounted && !_isDisposed) {
      // Check disposal state before each attempt
      if (_isDisposed) {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] _waitForVideoReady aborted - disposed during check');
        return false;
      }

      try {
        final videoPlayerController = playerController!.videoPlayerController;
        debugPrint(
            '[VIDEO][${_getTimestamp()}] Video player controller: ${videoPlayerController?.value}');
        if (videoPlayerController?.value.hasError == true) {
          debugPrint(
              '[VIDEO][${_getTimestamp()}] Video player has error: ${videoPlayerController?.value.errorDescription}');
          throw Exception(
              'Video player error: ${videoPlayerController?.value.errorDescription}');
        }

        if (videoPlayerController?.value.initialized == true) {
          final duration = videoPlayerController!.value.duration;

          // Check if we have valid duration and size
          if (duration != null && duration.inMilliseconds > 0) {
            debugPrint(
                '[VIDEO][${_getTimestamp()}] Video ready - Duration: ${duration.inSeconds}s');
            return true;
          }

          debugPrint(
              '[VIDEO][${_getTimestamp()}] Video initialized but not ready - Duration: ${duration?.inMilliseconds}ms');

          await playerController?.retryDataSource();
        }
      } catch (e) {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] Error checking video readiness: $e');
        throw e;
      }

      // Check disposal state before delay
      if (_isDisposed) {
        debugPrint(
            '[VIDEO][${_getTimestamp()}] _waitForVideoReady aborted - disposed before delay');
        return false;
      }

      await Future.delayed(Duration(milliseconds: 200));
      attempts++;
    }

    debugPrint(
        '[VIDEO][${_getTimestamp()}] Video not ready after $maxAttempts attempts');
    return false;
  }

  Widget _buildErrorWidget() {
    return Container(
      height: 200,
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              color: Colors.white,
              size: 48,
            ),
            SizedBox(height: 16),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              // errorMessage is technical (English, for the [VIDEO] logs);
              // the user gets the localized message.
              child: Text(
                R.string.video_load_error.tr(),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            GapH(16),
            ElevatedButton(
              onPressed: retryCount < maxRetries
                  ? () {
                      if (mounted && !_isDisposed) {
                        retryCount++;
                        setState(() {
                          hasError = false;
                          isInitializing = true;
                          errorMessage = null;
                        });
                        initializeVideo();
                      }
                    }
                  : null,
              child: Text(R.string.retry.tr()),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_youtubeManager != null) return _buildYoutube();

    if (hasError) {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] VideoWidget.build -> error: $errorMessage');
      return _buildErrorWidget();
    }

    if (isInitializing || playerController == null) {
      debugPrint(
          '[VIDEO][${_getTimestamp()}] VideoWidget.build -> loading... (playerController is ${playerController == null ? 'null' : 'not null'})');
      return Container(
        height: 200,
        color: R.color.backgroundColorNew,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(
                color: R.color.greenGradientBottom,
              ),
            ],
          ),
        ),
      );
    }

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: BetterPlayer(controller: playerController!),
    );
  }
}
