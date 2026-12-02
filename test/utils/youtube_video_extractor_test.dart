import 'package:flutter_test/flutter_test.dart';
import 'package:medical/src/utils/youtube_video_extractor.dart';

void main() {
  setUp(YoutubeVideoExtractor.clearCache);

  group('reuseUntil', () {
    final now = DateTime.utc(2026, 12, 2, 10);

    test('stops 10 minutes before the stream URL expire', () {
      final expire = now.add(const Duration(hours: 6));
      final url = 'https://rr1.googlevideo.com/videoplayback?'
          'expire=${expire.millisecondsSinceEpoch ~/ 1000}&itag=18';
      expect(
          YoutubeVideoExtractor.reuseUntil(url, now)
              .isAtSameMomentAs(expire.subtract(const Duration(minutes: 10))),
          isTrue);
    });

    test('without expire, one hour from now', () {
      expect(
          YoutubeVideoExtractor.reuseUntil(
              'https://rr1.googlevideo.com/videoplayback?itag=18', now),
          now.add(const Duration(hours: 1)));
    });
  });

  group('cache', () {
    const link = 'https://youtu.be/spCvAc5HS2U?si=abc';

    test('a valid entry is returned without extracting', () async {
      YoutubeVideoExtractor.putCacheForTest('spCvAc5HS2U',
          'https://cached/stream', DateTime.now().add(const Duration(hours: 1)));
      expect(await YoutubeVideoExtractor.getMp4Url(link),
          'https://cached/stream');
      // Same id through the other link form.
      expect(
          await YoutubeVideoExtractor.getMp4Url(
              'https://www.youtube.com/watch?v=spCvAc5HS2U'),
          'https://cached/stream');
    });

    test('invalidate drops the entry', () {
      YoutubeVideoExtractor.putCacheForTest('spCvAc5HS2U',
          'https://cached/stream', DateTime.now().add(const Duration(hours: 1)));
      YoutubeVideoExtractor.invalidate(link);
      expect(YoutubeVideoExtractor.cacheSize, 0);
    });

    test('non-YouTube links are ignored by invalidate', () {
      YoutubeVideoExtractor.invalidate(
          'https://hcm03.vstorage.vngcloud.vn/v1/x/Video/a.mp4');
      YoutubeVideoExtractor.invalidate(null);
      expect(YoutubeVideoExtractor.cacheSize, 0);
    });
  });

  test('no muxed stream selects nothing (never a silent video-only one)', () {
    expect(YoutubeVideoExtractor.selectMuxedUrl(const []), isNull);
  });
}
