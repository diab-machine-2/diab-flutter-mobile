import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/widget/my_plan_screens/lesson_tab/lesson_detail/models/video_manager.dart';
import 'package:medical/src/widget/my_plan_screens/lesson_tab/lesson_detail/models/youtube_video_manager.dart';
import 'package:medical/src/widget/my_plan_screens/my_plan/models/completion_status.dart';
import 'package:medical/src/widgets/youtube_iframe_player.dart';

const _playing = YoutubePlayerState.playing;
const _paused = YoutubePlayerState.paused;
const _ended = YoutubePlayerState.ended;

Duration _s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late int plays;
  late int percents;
  late int completes;
  late List<CustomPlayerEventType> events;
  late YoutubeVideoManager manager;

  setUp(() {
    PlaybackKeepAlive.debugReset();
    plays = 0;
    percents = 0;
    completes = 0;
    events = [];
    manager = YoutubeVideoManager(
      onPlay: () => plays++,
      onCompleted: () => completes++,
      callbackByPercentVideo: () => percents++,
      callbackEventListener: (type, _) => events.add(type),
      percentCallbackDefault: 0.5,
    );
  });

  /// Plays from [from] to [to] seconds in 0.5 s ticks of a [total] s video.
  void playThrough(num from, num to, {num total = 100}) {
    for (var t = from; t <= to; t += 0.5) {
      manager.onProgress(_s(t), _s(total));
    }
  }

  group('lesson completion flow', () {
    test('onPlay fires once, on the first play only', () {
      manager.onStateChange(_playing, position: _s(0), duration: _s(100));
      manager.onStateChange(_paused, position: _s(5), duration: _s(100));
      manager.onStateChange(_playing, position: _s(5), duration: _s(100));
      expect(plays, 1);
    });

    test('percentage callback fires once at 50%', () {
      manager.onStateChange(_playing, position: _s(0), duration: _s(100));
      playThrough(0, 49.5);
      expect(percents, 0);
      playThrough(50, 80);
      expect(percents, 1);
    });

    test('ended fires onCompleted + videoCompleted once', () {
      manager.onStateChange(_playing, position: _s(0), duration: _s(100));
      playThrough(0, 100);
      manager.onStateChange(_ended, position: _s(100), duration: _s(100));
      manager.onStateChange(_ended, position: _s(100), duration: _s(100));
      expect(completes, 1);
      expect(percents, 1);
      expect(events.where((e) => e == CustomPlayerEventType.videoCompleted),
          hasLength(1));
    });

    test('jumping straight to the end still passes the 50% milestone', () {
      manager.onStateChange(_playing, position: _s(0), duration: _s(100));
      manager.onStateChange(_ended, position: _s(100), duration: _s(100));
      expect(completes, 1);
      expect(percents, 1);
    });

    test('no 50% callback before the duration is known', () {
      manager.onProgress(_s(10), Duration.zero);
      expect(percents, 0);
    });
  });

  group('tracking events', () {
    test('pause is reported, not repeated for the same state', () {
      manager.onStateChange(_playing, position: _s(0), duration: _s(100));
      manager.onStateChange(_paused, position: _s(3), duration: _s(100));
      manager.onStateChange(_paused, position: _s(3), duration: _s(100));
      expect(events, [CustomPlayerEventType.videoPause]);
    });

    test('seeking forward / backward is reported', () {
      manager.onStateChange(_playing, position: _s(0), duration: _s(100));
      playThrough(0, 10);
      manager.onProgress(_s(40), _s(100)); // forward jump
      playThrough(40.5, 42);
      manager.onProgress(_s(20), _s(100)); // back jump
      expect(events, [
        CustomPlayerEventType.videoFoward,
        CustomPlayerEventType.videoPrevious,
      ]);
    });

    test('a player that opens mid-video is not a seek', () {
      // First tick already far from 0 (e.g. a start offset): baseline only.
      manager.onProgress(_s(60), _s(100));
      playThrough(60.5, 70);
      expect(events, isEmpty);
      manager.onProgress(_s(90), _s(100)); // a real seek after the baseline
      expect(events, [CustomPlayerEventType.videoFoward]);
    });

    test('normal playback and pauses report no seek', () {
      manager.onStateChange(_playing, position: _s(0), duration: _s(100));
      playThrough(0, 30);
      manager.onProgress(_s(30), _s(100)); // paused: same position
      expect(events, isEmpty);
    });

    test('replay after the end is reported and allowed', () {
      manager.onStateChange(_playing, position: _s(0), duration: _s(100));
      manager.onStateChange(_ended, position: _s(100), duration: _s(100));
      manager.onStateChange(_playing, position: _s(0), duration: _s(100));
      expect(events.last, CustomPlayerEventType.videoReplay);
      expect(plays, 1);
      expect(completes, 1);
    });

    test('listener receives the video duration', () {
      Duration? got;
      final m = YoutubeVideoManager(callbackEventListener: (_, d) => got = d);
      m.onStateChange(_playing, position: _s(0), duration: _s(321));
      m.onStateChange(_paused, position: _s(10), duration: _s(321));
      expect(got, _s(321));
    });
  });

  group('pause / dispose', () {
    test('pause goes to the player command', () async {
      var paused = 0;
      manager.pauseCommand = () async => paused++;
      await manager.pause();
      expect(paused, 1);
    });

    test('pause before the player exists is a no-op', () async {
      await manager.pause();
    });

    test('dispose pauses, then ignores later events', () async {
      var paused = 0;
      manager.pauseCommand = () async => paused++;
      manager.disposeAllVideo();
      manager.disposeAllVideo();
      expect(paused, 1);
      manager.onStateChange(_playing, position: _s(0), duration: _s(100));
      playThrough(0, 60);
      manager.onStateChange(_ended, position: _s(100), duration: _s(100));
      await manager.pause();
      expect(plays, 0);
      expect(percents, 0);
      expect(completes, 0);
      expect(paused, 1);
    });
  });

  group('YoutubeIframePlayer helpers', () {
    test('parses the supported link shapes', () {
      const id = 'bq1mcfOgU70';
      for (final url in [
        'https://www.youtube.com/watch?v=$id',
        'https://youtube.com/watch?v=$id&t=10s',
        'https://youtu.be/$id',
        'https://www.youtube.com/embed/$id',
        'https://www.youtube.com/shorts/$id',
        'https://m.youtube.com/watch?v=$id',
        id,
      ]) {
        expect(YoutubeIframePlayer.parseVideoId(url), id, reason: url);
      }
      expect(YoutubeIframePlayer.parseVideoId('https://example.com/a.mp4'),
          isNull);
    });

    test('classifies player error codes', () {
      for (final c in [101, 150, 152, 153]) {
        expect(YoutubeIframePlayer.isEmbedBlocked(c), isTrue, reason: '$c');
      }
      expect(YoutubeIframePlayer.isEmbedBlocked(5), isFalse);
      expect(YoutubeIframePlayer.isVideoUnavailable(100), isTrue);
      expect(YoutubeIframePlayer.isVideoUnavailable(150), isFalse);
    });

    test('poster uses the always-available hqdefault thumbnail', () {
      expect(YoutubeIframePlayer.thumbnailUrl('bq1mcfOgU70'),
          'https://i.ytimg.com/vi/bq1mcfOgU70/hqdefault.jpg');
    });
  });
}
