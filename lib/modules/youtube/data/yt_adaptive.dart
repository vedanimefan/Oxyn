import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../models/yt_models.dart';

/// Video-only and audio-only streams resolved into direct URLs.
///
/// YouTube returns signature-ciphered adaptive formats from InnerTube. The
/// extractor resolves the player script so MPV can play a video-only stream
/// with an external audio track, which unlocks 720p and above.
class YtAdaptiveStreams {
  const YtAdaptiveStreams({required this.video, required this.audio});

  final List<YtStreamOption> video;
  final YtStreamOption? audio;

  bool get isPlayable => video.isNotEmpty && audio != null;
}

class YtAdaptiveExtractor {
  Future<YtAdaptiveStreams> load(String videoId) async {
    final youtube = YoutubeExplode();
    try {
      final manifest = await youtube.videos.streamsClient.getManifest(videoId);
      final video = <YtStreamOption>[];
      for (final stream in manifest.videoOnly) {
        video.add(
          YtStreamOption(
            url: stream.url.toString(),
            itag: stream.tag,
            mimeType: stream.container.name == 'mp4'
                ? 'video/mp4; codecs="${stream.videoCodec}"'
                : 'video/webm; codecs="${stream.videoCodec}"',
            qualityLabel: stream.videoQualityLabel,
            bitrate: stream.bitrate.bitsPerSecond,
            contentLength: stream.size.totalBytes,
          ),
        );
      }
      video.sort((a, b) => b.height.compareTo(a.height));

      final audioStreams = manifest.audioOnly.toList()
        ..sort((a, b) => b.bitrate.compareTo(a.bitrate));
      final audio = audioStreams.isEmpty ? null : audioStreams.first;
      return YtAdaptiveStreams(
        video: video,
        audio: audio == null
            ? null
            : YtStreamOption(
                url: audio.url.toString(),
                itag: audio.tag,
                mimeType: audio.container.name == 'mp4'
                    ? 'audio/mp4; codecs="${audio.audioCodec}"'
                    : 'audio/webm; codecs="${audio.audioCodec}"',
                isAudio: true,
                bitrate: audio.bitrate.bitsPerSecond,
                contentLength: audio.size.totalBytes,
              ),
      );
    } finally {
      youtube.close();
    }
  }
}

final ytAdaptiveExtractorProvider = Provider<YtAdaptiveExtractor>(
  (ref) => YtAdaptiveExtractor(),
);
