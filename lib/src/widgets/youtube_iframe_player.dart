import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:medical/res/R.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' show VideoId;

/// Plays a YouTube video with YouTube's official embedded player (IFrame
/// Player API) inside a WebView.
///
/// Replaces extracting the raw `googlevideo.com` stream (youtube_explode_dart
/// + BetterPlayer), which YouTube increasingly blocks per video (HTTP 403, no
/// muxed stream). The embedded player is the supported way to play YouTube in
/// an app; the trade-off is no background playback.
///
/// Raw player events are forwarded to the callbacks; a periodic progress tick
/// ([onProgress]) drives completion logic that needs the position.
class YoutubeIframePlayer extends StatefulWidget {
  const YoutubeIframePlayer({
    super.key,
    required this.url,
    this.onReady,
    this.onStateChange,
    this.onProgress,
    this.onError,
    this.onPauseCommandReady,
    this.progressInterval = const Duration(milliseconds: 500),
    this.loadTimeout = const Duration(seconds: 25),
  });

  /// Any YouTube link (watch, youtu.be, embed, shorts) or a bare video id.
  final String url;

  final void Function(Duration duration)? onReady;

  /// `YT.PlayerState` (-1 unstarted, 0 ended, 1 playing, 2 paused,
  /// 3 buffering, 5 cued) with the position/duration at that moment.
  final void Function(int state, Duration position, Duration duration)?
      onStateChange;

  final void Function(Duration position, Duration duration)? onProgress;

  /// Player error code (2, 5, 100, 101, 150, 152, 153...) or one of the
  /// [YoutubeIframePlayer] `error*` codes for failures before the player
  /// exists.
  final void Function(int code)? onError;

  /// Hands out a function that pauses this player.
  final void Function(Future<void> Function() pause)? onPauseCommandReady;

  final Duration progressInterval;

  /// Without a `ready` event by then (no network, script blocked...) the
  /// player reports [errorLoadTimeout].
  final Duration loadTimeout;

  /// The IFrame API script or the page couldn't load.
  static const int errorLoadFailed = -1;

  /// The player never became ready within [loadTimeout].
  static const int errorLoadTimeout = -2;

  /// The link has no recognisable video id.
  static const int errorInvalidUrl = -3;

  /// Origin the player page is served from. YouTube refuses embeds without a
  /// referrer/origin (errors 152/153), so the page gets a real https origin.
  static const String pageOrigin = 'https://diab.com.vn';

  static String? parseVideoId(String url) {
    final trimmed = url.trim();
    if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(trimmed)) return trimmed;
    final fromExplode = VideoId.parseVideoId(trimmed);
    if (fromExplode != null) return fromExplode;
    // youtube.com/shorts/<id>, youtube.com/live/<id>
    final match = RegExp(r'youtube\.com/(?:shorts|live)/([A-Za-z0-9_-]{11})')
        .firstMatch(trimmed);
    return match?.group(1);
  }

  /// Player error codes meaning the video can't ever play in an embed.
  static bool isEmbedBlocked(int code) =>
      code == 101 || code == 150 || code == 152 || code == 153;

  /// The video is removed / private / not found.
  static bool isVideoUnavailable(int code) => code == 100;

  /// YouTube's public thumbnail for [videoId]. `hqdefault` (480x360) exists
  /// for every video, unlike `maxresdefault`.
  static String thumbnailUrl(String videoId) =>
      'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';

  @override
  State<YoutubeIframePlayer> createState() => _YoutubeIframePlayerState();
}

class _YoutubeIframePlayerState extends State<YoutubeIframePlayer>
    with WidgetsBindingObserver {
  InAppWebViewController? _controller;
  Timer? _loadTimer;
  bool _ready = false;
  bool _errored = false;

  /// Covers the WebView with the video thumbnail until the player is ready,
  /// so the user doesn't stare at a black box while the IFrame API loads.
  bool _showPoster = true;
  Timer? _posterTimer;

  /// Fade-out of the poster; short delay after `onReady` lets the embedded
  /// player paint its own thumbnail first, so there is no black flash.
  static const Duration _posterHideDelay = Duration(milliseconds: 200);
  static const Duration _posterFade = Duration(milliseconds: 250);
  bool _isFullscreen = false;
  late final String? _videoId = YoutubeIframePlayer.parseVideoId(widget.url);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_videoId == null) {
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _reportError(YoutubeIframePlayer.errorInvalidUrl));
    } else {
      _loadTimer = Timer(widget.loadTimeout, () {
        if (!_ready) _reportError(YoutubeIframePlayer.errorLoadTimeout);
      });
    }
    widget.onPauseCommandReady?.call(pause);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loadTimer?.cancel();
    _posterTimer?.cancel();
    // Best effort: stop the sound right away even if the WebView is torn
    // down a frame later.
    _run('player && player.pauseVideo && player.pauseVideo();');
    if (_isFullscreen) _restorePortrait();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // YouTube doesn't allow background playback: pause when the app leaves
    // the foreground (screen lock, home). The position is kept by the
    // player, the user resumes with play.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      pause();
    }
  }

  Future<void> pause() =>
      _run('player && player.pauseVideo && player.pauseVideo();');

  Future<void> _run(String js) async {
    final controller = _controller;
    if (controller == null || !_ready) return;
    try {
      await controller.evaluateJavascript(source: js);
    } catch (e) {
      debugPrint('[YT] evaluateJavascript failed: $e');
    }
  }

  void _reportError(int code) {
    if (_errored || !mounted) return;
    _errored = true;
    _loadTimer?.cancel();
    debugPrint('[YT] player error $code for ${widget.url}');
    widget.onError?.call(code);
  }

  static Duration _seconds(dynamic value) {
    final s = value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
    return Duration(milliseconds: (s * 1000).round());
  }

  Map<String, dynamic> _args(List<dynamic> args) {
    if (args.isEmpty) return const {};
    final first = args.first;
    if (first is Map) return Map<String, dynamic>.from(first);
    return const {};
  }

  void _registerHandlers(InAppWebViewController controller) {
    controller.addJavaScriptHandler(
      handlerName: 'ytReady',
      callback: (args) {
        final data = _args(args);
        _ready = true;
        _loadTimer?.cancel();
        _posterTimer?.cancel();
        _posterTimer = Timer(_posterHideDelay, () {
          if (mounted) setState(() => _showPoster = false);
        });
        widget.onReady?.call(_seconds(data['d']));
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'ytState',
      callback: (args) {
        final data = _args(args);
        final state = (data['s'] as num?)?.toInt() ?? -1;
        widget.onStateChange
            ?.call(state, _seconds(data['t']), _seconds(data['d']));
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'ytProgress',
      callback: (args) {
        final data = _args(args);
        widget.onProgress?.call(_seconds(data['t']), _seconds(data['d']));
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'ytError',
      callback: (args) {
        final data = _args(args);
        _reportError((data['c'] as num?)?.toInt() ??
            YoutubeIframePlayer.errorLoadFailed);
      },
    );
  }

  String _html(String videoId) {
    final id = jsonEncode(videoId);
    final origin = jsonEncode(YoutubeIframePlayer.pageOrigin);
    final interval = widget.progressInterval.inMilliseconds;
    return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>
  html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #000; overflow: hidden; }
  #player { position: absolute; top: 0; left: 0; width: 100%; height: 100%; }
</style>
</head>
<body>
<div id="player"></div>
<script>
  var player = null;
  var bridgeReady = false;
  var pending = [];
  function send(name, data) {
    if (bridgeReady && window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
      window.flutter_inappwebview.callHandler(name, data);
    } else {
      pending.push([name, data]);
    }
  }
  window.addEventListener('flutterInAppWebViewPlatformReady', function () {
    bridgeReady = true;
    var queued = pending; pending = [];
    queued.forEach(function (m) { window.flutter_inappwebview.callHandler(m[0], m[1]); });
  });
  if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) { bridgeReady = true; }
  function times() {
    try { return { t: player.getCurrentTime() || 0, d: player.getDuration() || 0 }; }
    catch (e) { return { t: 0, d: 0 }; }
  }
  function onYouTubeIframeAPIReady() {
    player = new YT.Player('player', {
      videoId: $id,
      host: 'https://www.youtube.com',
      playerVars: {
        playsinline: 1, rel: 0, modestbranding: 1, fs: 1,
        enablejsapi: 1, origin: $origin, widget_referrer: $origin
      },
      events: {
        onReady: function () {
          send('ytReady', { d: times().d });
          setInterval(function () {
            if (player && player.getCurrentTime) { send('ytProgress', times()); }
          }, $interval);
        },
        onStateChange: function (e) {
          var x = times();
          send('ytState', { s: e.data, t: x.t, d: x.d });
        },
        onError: function (e) { send('ytError', { c: e.data }); }
      }
    });
  }
</script>
<script src="https://www.youtube.com/iframe_api" onerror="send('ytError', { c: -1 })"></script>
</body>
</html>
''';
  }

  Future<void> _enterFullscreen() async {
    _isFullscreen = true;
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  Future<void> _restorePortrait() async {
    _isFullscreen = false;
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual,
        overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom]);
  }

  bool _isPlayerPage(WebUri? uri) {
    if (uri == null) return true;
    final s = uri.toString();
    return s == 'about:blank' ||
        s.startsWith(YoutubeIframePlayer.pageOrigin) ||
        s.startsWith('data:');
  }

  @override
  Widget build(BuildContext context) {
    final videoId = _videoId;
    if (videoId == null) return ColoredBox(color: R.color.black);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: R.color.black, child: _buildWebView(videoId)),
        // Blocks taps on the not-yet-ready player while visible.
        IgnorePointer(
          ignoring: !_showPoster,
          child: AnimatedOpacity(
            opacity: _showPoster ? 1 : 0,
            duration: _posterFade,
            child: _buildPoster(videoId),
          ),
        ),
      ],
    );
  }

  Widget _buildPoster(String videoId) {
    return Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(
          imageUrl: YoutubeIframePlayer.thumbnailUrl(videoId),
          fit: BoxFit.cover,
          fadeInDuration: const Duration(milliseconds: 150),
          placeholder: (_, __) => ColoredBox(color: R.color.black),
          errorWidget: (_, __, ___) => ColoredBox(color: R.color.black),
        ),
        ColoredBox(color: R.color.black26),
        // Dark disc keeps the spinner visible on light thumbnails too.
        Center(
          child: Container(
            width: 52,
            height: 52,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: R.color.black54,
              shape: BoxShape.circle,
            ),
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: R.color.white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWebView(String videoId) {
    return InAppWebView(
      initialData: InAppWebViewInitialData(
        data: _html(videoId),
        baseUrl: WebUri('${YoutubeIframePlayer.pageOrigin}/'),
        historyUrl: WebUri('${YoutubeIframePlayer.pageOrigin}/'),
      ),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        domStorageEnabled: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        allowsPictureInPictureMediaPlayback: false,
        useHybridComposition: true,
        useShouldOverrideUrlLoading: true,
        supportZoom: false,
        disableContextMenu: true,
        transparentBackground: true,
        iframeAllowFullscreen: true,
        supportMultipleWindows: false,
      ),
      onWebViewCreated: (controller) {
        _controller = controller;
        _registerHandlers(controller);
      },
      shouldOverrideUrlLoading: (controller, action) async {
        // The player iframe itself loads from youtube.com; only top-level
        // navigations away from the player page (YouTube logo, title,
        // "watch on YouTube") leave the app.
        if (!action.isForMainFrame || _isPlayerPage(action.request.url)) {
          return NavigationActionPolicy.ALLOW;
        }
        final target = action.request.url;
        if (target != null) {
          launchUrl(Uri.parse(target.toString()),
              mode: LaunchMode.externalApplication);
        }
        return NavigationActionPolicy.CANCEL;
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame == true) {
          _reportError(YoutubeIframePlayer.errorLoadFailed);
        }
      },
      onEnterFullscreen: (_) => _enterFullscreen(),
      onExitFullscreen: (_) => _restorePortrait(),
    );
  }
}
