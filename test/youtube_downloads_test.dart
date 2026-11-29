import 'package:flutter_test/flutter_test.dart';
import 'package:oxyn/modules/youtube/data/yt_downloads.dart';
import 'package:oxyn/modules/youtube/models/yt_models.dart';

void main() {
  const video = YtVideo(id: 'video1', title: 'A test video');
  const stream = YtStreamOption(
    url: 'https://example.test/video1',
    itag: 18,
    mimeType: 'video/mp4; codecs="avc1, mp4a"',
    qualityLabel: '360p',
  );
  const hdVideo = YtStreamOption(
    url: 'https://example.test/video1-1080',
    itag: 137,
    mimeType: 'video/mp4; codecs="avc1"',
    qualityLabel: '1080p',
  );
  const audio = YtStreamOption(
    url: 'https://example.test/audio',
    itag: 140,
    mimeType: 'audio/mp4; codecs="mp4a"',
    isAudio: true,
  );

  group('YtDownloadProgress', () {
    test('keeps retry metadata in progress updates', () {
      const progress = YtDownloadProgress(
        received: 10,
        total: 100,
        video: video,
        stream: hdVideo,
        audioStream: audio,
      );
      final updated = progress.copyWith(received: 50);
      expect(updated.fraction, 0.5);
      expect(updated.video, same(video));
      expect(updated.stream, same(hdVideo));
      expect(updated.audioStream, same(audio));
    });
  });

  test('adaptive download entries round-trip both files', () {
    final entry = YtDownloadEntry(
      video: video,
      path: '/tmp/video1.video.mp4',
      audioPath: '/tmp/video1.audio.m4a',
      sizeBytes: 5000,
      height: 1080,
      createdAt: DateTime(2026, 1, 1),
    );
    final restored = YtDownloadEntry.fromJson(entry.toJson());
    expect(restored.path, '/tmp/video1.video.mp4');
    expect(restored.audioPath, '/tmp/video1.audio.m4a');
    expect(restored.hasSeparateAudio, isTrue);
    expect(restored.height, 1080);
    expect(restored.sizeBytes, 5000);
  });

  group('YtDownloadsState', () {
    test(
      'failed and cancelled downloads are retryable, active ones are not',
      () {
        const state = YtDownloadsState(
          active: {
            'failed': YtDownloadProgress(
              received: 10,
              total: 100,
              error: 'network lost',
              video: video,
              stream: stream,
            ),
            'cancelled': YtDownloadProgress(
              received: 10,
              total: 100,
              cancelled: true,
              video: video,
              stream: stream,
            ),
            'active': YtDownloadProgress(
              received: 10,
              total: 100,
              video: video,
              stream: stream,
            ),
          },
        );
        expect(state.isDownloading('failed'), isFalse);
        expect(state.isDownloading('cancelled'), isFalse);
        expect(state.isDownloading('active'), isTrue);
        expect(state.hasFailures, isTrue);
      },
    );

    test('reports total stored size and finds completed entries', () {
      final state = YtDownloadsState(
        completed: [
          YtDownloadEntry(
            video: video,
            path: '/tmp/video1.mp4',
            sizeBytes: 1200,
            height: 360,
            createdAt: DateTime(2026, 1, 1),
          ),
          YtDownloadEntry(
            video: const YtVideo(id: 'video2', title: 'Another video'),
            path: '/tmp/video2.mp4',
            sizeBytes: 800,
            height: 360,
            createdAt: DateTime(2026, 1, 2),
          ),
        ],
      );
      expect(state.totalBytes, 2000);
      expect(state.entryFor('video2')?.height, 360);
    });
  });
}
