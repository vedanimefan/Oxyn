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
  });

  final YtVideo video;
  final String path;
  final int sizeBytes;
  final int height;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'video': video.toJson(),
    'path': path,
    'sizeBytes': sizeBytes,
    'height': height,
    'createdAt': createdAt.millisecondsSinceEpoch,
  };

  factory YtDownloadEntry.fromJson(Map<String, dynamic> json) =>
      YtDownloadEntry(
        video: YtVideo.fromJson((json['video'] as Map).cast<String, dynamic>()),
        path: json['path'] as String,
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
  });

  final int received;
  final int total;
  final bool cancelled;
  final String? error;

  double? get fraction => total <= 0 ? null : (received / total).clamp(0, 1);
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
    if (entry == null) return null;
    return File(entry.path).existsSync() ? entry.path : null;
  }

  bool isDownloading(String videoId) => active.containsKey(videoId);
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
            if (File(entry.path).existsSync()) entries.add(entry);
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

  Future<void> start(YtVideo video, YtStreamOption stream) async {
    if (state.isDownloading(video.id) || state.entryFor(video.id) != null) {
      return;
    }
    _cancelled.remove(video.id);
    _setProgress(video.id, const YtDownloadProgress(received: 0, total: 0));

    final client = http.Client();
    File? part;
    try {
      final dir = await _directory();
      final target = File('${dir.path}/${video.id}.mp4');
      part = File('${target.path}.part');
      final request = http.Request('GET', Uri.parse(stream.url));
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
      final sink = part.openWrite();
      var received = 0;
      var wasCancelled = false;
      final total = response.contentLength ?? 0;
      var lastUpdate = DateTime.fromMillisecondsSinceEpoch(0);

      await for (final chunk in response.stream) {
        if (_cancelled.remove(video.id)) {
          wasCancelled = true;
          break;
        }
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastUpdate) > const Duration(milliseconds: 250) ||
            received == total) {
          lastUpdate = now;
          _setProgress(
            video.id,
            YtDownloadProgress(received: received, total: total),
          );
        }
      }
      await sink.flush();
      await sink.close();
      if (wasCancelled) {
        try {
          await part.delete();
        } catch (_) {}
        state = YtDownloadsState(
          completed: state.completed,
          active: {...state.active}..remove(video.id),
        );
        return;
      }
      if (!await part.exists() || received == 0) {
        throw const HttpException('The download was interrupted.');
      }
      await part.rename(target.path);
      final entry = YtDownloadEntry(
        video: video,
        path: target.path,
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
      try {
        await part?.delete();
      } catch (_) {}
      state = YtDownloadsState(
        completed: state.completed,
        active: {
          ...state.active,
          video.id: YtDownloadProgress(
            received: state.active[video.id]?.received ?? 0,
            total: state.active[video.id]?.total ?? 0,
            error: error.toString(),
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
        active: {
          ...state.active,
          videoId: YtDownloadProgress(
            received: progress.received,
            total: progress.total,
            cancelled: true,
          ),
        },
      );
    }
  }

  Future<void> remove(String videoId) async {
    final entry = state.entryFor(videoId);
    if (entry != null) {
      try {
        final file = File(entry.path);
        if (await file.exists()) await file.delete();
      } catch (_) {}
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

final ytDownloadsProvider =
    NotifierProvider<YtDownloadsNotifier, YtDownloadsState>(
      YtDownloadsNotifier.new,
    );
