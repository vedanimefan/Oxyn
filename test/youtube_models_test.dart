import 'package:flutter_test/flutter_test.dart';
import 'package:oxyn/modules/youtube/models/yt_models.dart';

void main() {
  group('ytText', () {
    test('reads simpleText, content, runs and dynamic text', () {
      expect(ytText({'simpleText': 'hello'}), 'hello');
      expect(ytText({'content': 'world'}), 'world');
      expect(
        ytText({
          'runs': [
            {'text': 'one '},
            {'text': 'two'},
          ],
        }),
        'one two',
      );
      expect(
        ytText({
          'dynamicTextViewModel': {
            'text': {'content': 'Marques Brownlee'},
          },
        }),
        'Marques Brownlee',
      );
    });

    test('returns null for unsupported shapes', () {
      expect(ytText(null), isNull);
      expect(ytText(<String, dynamic>{}), isNull);
      expect(ytText(42), isNull);
    });
  });

  group('ytParseDuration', () {
    test('parses minutes, hours and missing values', () {
      expect(ytParseDuration('3:42'), const Duration(seconds: 222));
      expect(ytParseDuration('1:02:03'), const Duration(seconds: 3723));
      expect(ytParseDuration('12:00:00'), const Duration(hours: 12));
      expect(ytParseDuration(null), isNull);
      expect(ytParseDuration('live'), isNull);
    });
  });

  group('YtStreamOption', () {
    test('detects muxed AVC/AAC and WebM streams', () {
      const mp4 = YtStreamOption(
        url: 'https://example.test/18',
        itag: 18,
        mimeType: 'video/mp4; codecs="avc1.42001E, mp4a.40.2"',
        qualityLabel: '360p',
      );
      const webm = YtStreamOption(
        url: 'https://example.test/43',
        itag: 43,
        mimeType: 'video/webm; codecs="vp8.0, vorbis"',
        qualityLabel: '360p',
      );
      expect(mp4.isMuxed, isTrue);
      expect(webm.isMuxed, isTrue);
      expect(mp4.height, 360);
    });

    test('does not mark adaptive or audio-only streams as muxed', () {
      const videoOnly = YtStreamOption(
        url: 'https://example.test/137',
        itag: 137,
        mimeType: 'video/mp4; codecs="avc1.640028"',
        qualityLabel: '1080p',
      );
      const audioOnly = YtStreamOption(
        url: 'https://example.test/140',
        itag: 140,
        mimeType: 'audio/mp4; codecs="mp4a.40.2"',
        isAudio: true,
      );
      expect(videoOnly.isMuxed, isFalse);
      expect(audioOnly.isMuxed, isFalse);
      expect(audioOnly.height, 0);
    });
  });

  test('ytBestThumbnail prefers the largest image', () {
    final url = ytBestThumbnail({
      'thumbnails': [
        {'url': 'https://example.test/small.jpg', 'width': 120},
        {'url': 'https://example.test/large.jpg', 'width': 1280},
      ],
    });
    expect(url, 'https://example.test/large.jpg');
  });

  test('ytCleanCount collapses whitespace without rewriting counts', () {
    expect(ytCleanCount(' 1,234,567\u00a0 views '), '1,234,567 views');
    expect(ytCleanCount('2.1M   subscribers'), '2.1M subscribers');
    expect(ytCleanCount(null), isNull);
  });

  group('ytCaptionForLanguage', () {
    const captions = [
      YtCaption(name: 'English (US)', languageCode: 'en-US', url: 'a'),
      YtCaption(name: 'English (UK)', languageCode: 'en-GB', url: 'b'),
      YtCaption(name: 'Français', languageCode: 'fr', url: 'c'),
    ];

    test('matches exact, regional and base language codes', () {
      expect(ytCaptionForLanguage(captions, 'en-GB')?.url, 'b');
      expect(ytCaptionForLanguage(captions, 'en')?.url, 'a');
      expect(ytCaptionForLanguage(captions, 'fr-CA')?.url, 'c');
    });

    test('returns null when captions are off or unavailable', () {
      expect(ytCaptionForLanguage(captions, ''), isNull);
      expect(ytCaptionForLanguage(captions, 'de'), isNull);
    });
  });
}
