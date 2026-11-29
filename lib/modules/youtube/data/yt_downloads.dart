import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:oxyn/common/state/storage_provider.dart';
import '../models/yt_models.dart';

const _downloadUserAgent =
    'com.google.android.youtube/21.03.38 (Linux; U; Android 14) gzip';

class YtDownloadEntry {
  const YtDownloadEntry({
    required this.video,
    required this.path,
    required this.sizeBytes,
    required this.height,
    required this.createdAt,
    this.audioPath,
  });

  final YtVideo video;

  /// Video track. For HD downloads this is a video-only file paired with
  /// [audioPath]; for 360p fallback it is the complete muxed file.
  final String path;
  final String? audioPath;
  final int sizeBytes;
  final int height;
  final DateTime createdAt;

  bool get hasSeparateAudio => audioPath != null;

  bool get filesExist {
    if (!File(path).existsSync()) return false;
    final audio = audioPath;
    return audio == null || File(audio).existsSync();
  }

  Map<String, dynamic> toJson() => {
    'video': video.toJson(),
    'path': path,
    'audioPath': audioPath,
    'sizeBytes': sizeBytes,
    'height': height,
    'createdAt': createdAt.millisecondsSinceEpoch,
  };

  factory YtDownloadEntry.fromJson(Map<String, dynamic> json) =>
      YtDownloadEntry(
        video: YtVideo.fromJson((json['video'] as Map).cast<String, dynamic>()),
        path: json['path'] as String,
        audioPath: json['audioPath'] as String?,
        sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
        height: (json['height'] as num?)?.toInt() ?? 360,
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          (json['createdAt'] as num?)?.toInt() ?? 0,
        ),
      );
}

class YtDownloadProgress {
  const YtDownloadProgress({
    required this.received,
    required this.total,
    this.cancelled = false,
    this.error,
    this.video,
    this.stream,
    this.audioStream,
  });

  final int received;
  final int total;
  final bool cancelled;
  final String? error;

  /// Kept in memory so a failed download can be retried without asking the
  /// watch screen to resolve the stream again.
  final YtVideo? video;
  final YtStreamOption? stream;
  final YtStreamOption? audioStream;

  double? get fraction => total <= 0 ? null : (received / total).clamp(0, 1);

  YtDownloadProgress copyWith({
    int? received,
    int? total,
    bool? cancelled,
    String? error,
  }) => YtDownloadProgress(
    received: received ?? this.received,
    total: total ?? this.total,
    cancelled: cancelled ?? this.cancelled,
    error: error ?? this.error,
    video: video,
    stream: stream,
    audioStream: audioStream,
  );
}

class YtDownloadsState {
  const YtDownloadsState({this.completed = const [], this.active = const {}});

  final List<YtDownloadEntry> completed;
  final Map<String, YtDownloadProgress> active;

  YtDownloadEntry? entryFor(String videoId) {
    for (final entry in completed) {
      if (entry.video.id == videoId) return entry;
    }
    return null;
  }

  String? pathFor(String videoId) {
    final entry = entryFor(videoId);
    if (entry == null || !entry.filesExist) return null;
    return entry.path;
  }

  bool isDownloading(String videoId) {
    final progress = active[videoId];
    return progress != null && progress.error == null && !progress.cancelled;
  }

  bool get hasFailures => active.values.any(
    (progress) => progress.error != null || progress.cancelled,
  );

  int get totalBytes =>
      completed.fold(0, (total, entry) => total + entry.sizeBytes);
}

class YtDownloadsNotifier extends Notifier<YtDownloadsState> {
  static const _key = 'oxyn_youtube_downloads';
  final Set<String> _cancelled = <String>{};

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  YtDownloadsState build() {
    final raw = _prefs.getString(_key);
    final entries = <YtDownloadEntry>[];
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded.whereType<Map>()) {
            final entry = YtDownloadEntry.fromJson(
              item.cast<String, dynamic>(),
            );
            if (entry.filesExist) entries.add(entry);
          }
        }
      } catch (_) {}
    }
    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return YtDownloadsState(completed: entries);
  }

  Future<Directory> _directory() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/Oxyn/downloads');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Downloads one muxed stream, or separate video and audio tracks for HD.
  /// HD files stay split on disk and are joined by the player at playback time.
  Future<void> start(
    YtVideo video,
    YtStreamOption stream, {
    YtStreamOption? audioStream,
  }) async {
    if (state.isDownloading(video.id) || state.entryFor(video.id) != null) {
      return;
    }
    _cancelled.remove(video.id);
    _setProgress(
      video.id,
      YtDownloadProgress(
        received: 0,
        total: 0,
        video: video,
        stream: stream,
        audioStream: audioStream,
      ),
    );

    final client = http.Client();
    final sources = <_DownloadSource>[];
    try {
      final dir = await _directory();
      final splitAudio = audioStream != null;
      final videoTarget = File(
        splitAudio
            ? '${dir.path}/${video.id}.video${_extension(stream)}'
            : '${dir.path}/${video.id}.mp4',
      );
      sources.add(_DownloadSource(stream, videoTarget));
      if (audioStream != null) {
        sources.add(
          _DownloadSource(
            audioStream,
            File('${dir.path}/${video.id}.audio${_extension(audioStream)}'),
          ),
        );
      }

      var total = sources.fold<int>(
        0,
        (sum, source) => sum + (source.stream.contentLength ?? 0),
      );
      if (total > 0) {
        _setProgress(video.id, state.active[video.id]!.copyWith(total: total));
      }

      var received = 0;
      var wasCancelled = false;
      var lastUpdate = DateTime.fromMillisecondsSinceEpoch(0);

      for (final source in sources) {
        final request = http.Request('GET', Uri.parse(source.stream.url));
        request.headers.addAll({
          'User-Agent': _downloadUserAgent,
          'Origin': 'https://www.youtube.com',
          'Referer': 'https://www.youtube.com/',
          'Range': 'bytes=0-',
        });
        final response = await client.send(request);
        if (response.statusCode != 200 && response.statusCode != 206) {
          throw HttpException('Download failed (${response.statusCode})');
        }
        final length = response.contentLength ?? 0;
        final known = source.stream.contentLength ?? 0;
        if (length > 0) {
          total += known > 0 ? length - known : length;
          total = total < received + length ? received + length : total;
        }

        final sink = source.part.openWrite();
        var sourceBytes = 0;
        try {
          await for (final chunk in response.stream) {
            if (_cancelled.remove(video.id)) {
              wasCancelled = true;
              break;
            }
            sink.add(chunk);
            received += chunk.length;
            sourceBytes += chunk.length;
            final now = DateTime.now();
            if (now.difference(lastUpdate) >
                    const Duration(milliseconds: 250) ||
                received == total) {
              lastUpdate = now;
              final current =
                  state.active[video.id] ??
                  YtDownloadProgress(
                    received: 0,
                    total: 0,
                    video: video,
                    stream: stream,
                    audioStream: audioStream,
                  );
              _setProgress(
                video.id,
                current.copyWith(received: received, total: total),
              );
            }
          }
        } finally {
          await sink.flush();
          await sink.close();
        }
        if (wasCancelled) break;
        if (sourceBytes == 0) {
          throw const HttpException('The download was interrupted.');
        }
      }

      if (wasCancelled) {
        for (final source in sources) {
          await _deleteQuietly(source.part);
        }
        state = YtDownloadsState(
          completed: state.completed,
          active: {...state.active}..remove(video.id),
        );
        return;
      }

      for (final source in sources) {
        if (!await source.part.exists()) {
          throw const HttpException('The download was interrupted.');
        }
        await source.part.rename(source.target.path);
      }
      final entry = YtDownloadEntry(
        video: video,
        path: videoTarget.path,
        audioPath: splitAudio ? sources.last.target.path : null,
        sizeBytes: received,
        height: stream.height,
        createdAt: DateTime.now(),
      );
      state = YtDownloadsState(
        completed: [entry, ...state.completed],
        active: {...state.active}..remove(video.id),
      );
      _save();
    } catch (error) {
      for (final source in sources) {
        await _deleteQuietly(source.part);
        await _deleteQuietly(source.target);
      }
      state = YtDownloadsState(
        completed: state.completed,
        active: {
          ...state.active,
          video.id:
              state.active[video.id]?.copyWith(error: error.toString()) ??
              YtDownloadProgress(
                received: 0,
                total: 0,
                error: error.toString(),
                video: video,
                stream: stream,
                audioStream: audioStream,
              ),
        },
      );
    } finally {
      client.close();
    }
  }

  void cancel(String videoId) {
    _cancelled.add(videoId);
    final progress = state.active[videoId];
    if (progress != null) {
      state = YtDownloadsState(
        completed: state.completed,
        active: {...state.active, videoId: progress.copyWith(cancelled: true)},
      );
    }
  }

  Future<void> remove(String videoId) async {
    final entry = state.entryFor(videoId);
    if (entry != null) {
      await _deleteQuietly(File(entry.path));
      final audio = entry.audioPath;
      if (audio != null) await _deleteQuietly(File(audio));
      await _deleteQuietly(File('${entry.path}.part'));
      if (audio != null) await _deleteQuietly(File('$audio.part'));
    }
    state = YtDownloadsState(
      completed: state.completed
          .where((item) => item.video.id != videoId)
          .toList(),
      active: {...state.active}..remove(videoId),
    );
    _save();
  }

  void clearFinishedErrors() {
    state = YtDownloadsState(
      completed: state.completed,
      active: Map.fromEntries(
        state.active.entries.where(
          (entry) => entry.value.error == null && !entry.value.cancelled,
        ),
      ),
    );
  }

  /// Restarts a failed or cancelled download using the stream it kept.
  Future<void> retry(String videoId) async {
    final progress = state.active[videoId];
    final video = progress?.video;
    final stream = progress?.stream;
    if (video == null || stream == null) return;
    await remove(videoId);
    await start(video, stream, audioStream: progress?.audioStream);
  }

  void _setProgress(String videoId, YtDownloadProgress progress) {
    state = YtDownloadsState(
      completed: state.completed,
      active: {...state.active, videoId: progress},
    );
  }

  void _save() {
    _prefs.setString(
      _key,
      jsonEncode(state.completed.map((entry) => entry.toJson()).toList()),
    );
  }
}

class _DownloadSource {
  _DownloadSource(this.stream, this.target)
    : part = File('${target.path}.part');

  final YtStreamOption stream;
  final File target;
  final File part;
}

String _extension(YtStreamOption stream) {
  if (stream.mimeType.contains('webm')) return '.webm';
  return stream.isAudio ? '.m4a' : '.mp4';
}

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {}
}

final ytDownloadsProvider =
    NotifierProvider<YtDownloadsNotifier, YtDownloadsState>(
      YtDownloadsNotifier.new,
    );
