import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:medical/src/widget/helper/tracking_manager.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// Extracts a direct playable stream URL from a YouTube link.
///
/// Shared by the lesson and exercise video players. Only the Android client
/// is used (YoutubeApiClient.ios returns HLS/m3u8, which the current
/// BetterPlayer setup can't reliably play) and only muxed (video + audio)
/// streams are returned.
///
/// Extraction takes several requests to YouTube, so:
/// - results are cached in memory per video id until shortly before the
///   stream URL's own `expire` (at most [maxCacheEntries] entries, oldest
///   evicted first — a few KB in total, nothing is written to disk);
/// - concurrent requests for the same video share one extraction;
/// - extraction gives up after [extractTimeout] instead of hanging.
///
/// Failures are reported to Crashlytics (non-fatal) with the real exception.
class YoutubeVideoExtractor {
  static final RegExp _youtubeRegex = RegExp(
    r'^(https?:\/\/)?(www\.)?(youtube\.com|youtu\.be)\/',
    caseSensitive: false,
  );

  static const int maxCacheEntries = 30;
  static const Duration extractTimeout = Duration(seconds: 15);

  /// Used when a stream URL has no readable `expire` parameter.
  static const Duration _fallbackLifetime = Duration(hours: 1);

  /// Stop reusing a URL this long before it expires, so playback that
  /// starts from the cache doesn't run into the expiry.
  static const Duration _expirySafetyMargin = Duration(minutes: 10);

  static final LinkedHashMap<String, _CachedStream> _cache = LinkedHashMap();
  static final Map<String, Future<String?>> _inFlight = {};

  static bool isYoutubeLink(String? url) {
    if (url == null || url.isEmpty) return false;
    return _youtubeRegex.hasMatch(url);
  }

  static Future<String?> getMp4Url(String youtubeUrl,
      {String tag = 'VIDEO'}) async {
    final videoId = VideoId.parseVideoId(youtubeUrl);
    if (videoId == null) {
      debugPrint('[$tag] Invalid YouTube URL: $youtubeUrl');
      return null;
    }

    final cached = _cache[videoId];
    if (cached != null) {
      if (cached.isValid(DateTime.now())) {
        debugPrint('[$tag] YouTube stream URL from cache for $videoId');
        return cached.url;
      }
      _cache.remove(videoId);
    }

    final pending = _inFlight[videoId];
    if (pending != null) return pending;

    final future = _extract(videoId, youtubeUrl, tag);
    _inFlight[videoId] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(videoId);
    }
  }

  /// Drops the cached stream for [youtubeUrl], e.g. after the player failed
  /// on it, so the next attempt extracts a fresh URL.
  static void invalidate(String? youtubeUrl) {
    final videoId =
        youtubeUrl == null ? null : VideoId.parseVideoId(youtubeUrl);
    if (videoId != null) _cache.remove(videoId);
  }

  static Future<String?> _extract(
      String videoId, String youtubeUrl, String tag) async {
    final yt = YoutubeExplode();
    final stopwatch = Stopwatch()..start();
    try {
      debugPrint('[$tag] Processing YouTube URL: $youtubeUrl');
      final streamManifest = await yt.videos.streamsClient
          .getManifest(videoId, ytClients: [YoutubeApiClient.android])
          .timeout(extractTimeout);

      final url = selectMuxedUrl(streamManifest.muxed.toList());
      debugPrint(
          '[$tag] YouTube extraction took ${stopwatch.elapsedMilliseconds} ms');
      if (url == null) {
        // Video-only streams used to be the fallback: they play without
        // sound (and at the highest bitrate). Better an error with "Thử lại".
        debugPrint('[$tag] No muxed (video + audio) stream for $videoId '
            '(video-only: ${streamManifest.videoOnly.length}, '
            'audio-only: ${streamManifest.audioOnly.length})');
        await _report(tag, youtubeUrl, 'no muxed stream', null);
        return null;
      }
      _remember(videoId, url);
      return url;
    } catch (e, s) {
      debugPrint('[$tag] Error extracting stream URL after '
          '${stopwatch.elapsedMilliseconds} ms: $e');
      await _report(tag, youtubeUrl, e, s);
      return null;
    } finally {
      yt.close();
    }
  }

  /// The highest-bitrate muxed (video + audio) stream, null when none.
  @visibleForTesting
  static String? selectMuxedUrl(List<MuxedStreamInfo> muxed) {
    if (muxed.isEmpty) return null;
    final best = muxed.reduce(
        (a, b) => b.bitrate.bitsPerSecond > a.bitrate.bitsPerSecond ? b : a);
    debugPrint('[VIDEO] Selected muxed stream: ${best.qualityLabel}, '
        'size: ${best.size}');
    return best.url.toString();
  }

  /// When a stream URL stops being reusable: its `expire` (epoch seconds)
  /// minus a safety margin, or [_fallbackLifetime] from [now].
  @visibleForTesting
  static DateTime reuseUntil(String url, DateTime now) {
    final expire = int.tryParse(Uri.tryParse(url)?.queryParameters['expire'] ?? '');
    if (expire == null) return now.add(_fallbackLifetime);
    return DateTime.fromMillisecondsSinceEpoch(expire * 1000)
        .subtract(_expirySafetyMargin);
  }

  static void _remember(String videoId, String url) {
    _cache.remove(videoId);
    _cache[videoId] = _CachedStream(url, reuseUntil(url, DateTime.now()));
    while (_cache.length > maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  @visibleForTesting
  static void clearCache() {
    _cache.clear();
    _inFlight.clear();
  }

  @visibleForTesting
  static void putCacheForTest(String videoId, String url, DateTime until) =>
      _cache[videoId] = _CachedStream(url, until);

  @visibleForTesting
  static int get cacheSize => _cache.length;

  static Future<void> _report(
      String tag, String youtubeUrl, Object error, StackTrace? stack) async {
    try {
      await TrackingManager.logError(
          '[$tag] YouTube extraction failed for $youtubeUrl: $error');
      await TrackingManager.recordError(error, stack, fatal: false);
    } catch (loggingError) {
      // Never let a logging failure (e.g. Crashlytics not initialized) mask
      // the real extraction failure.
      debugPrint('[$tag] Failed to report extraction failure: $loggingError');
    }
  }
}

class _CachedStream {
  _CachedStream(this.url, this.until);

  final String url;
  final DateTime until;

  bool isValid(DateTime now) => now.isBefore(until);
}
