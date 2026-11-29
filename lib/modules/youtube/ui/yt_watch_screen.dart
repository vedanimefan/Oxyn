import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:volume_controller/volume_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:oxyn/common/models/ui_style_enums.dart';
import 'package:oxyn/common/state/theme_prefs_provider.dart';
import 'package:oxyn/core/services/discord_presence.dart';
import 'package:oxyn/modules/youtube/data/yt_adaptive.dart';
import 'package:oxyn/modules/youtube/data/yt_downloads.dart';
import 'package:oxyn/modules/youtube/data/yt_store.dart';
import 'package:oxyn/modules/youtube/models/yt_models.dart';
import 'package:oxyn/modules/youtube/state/yt_providers.dart';
import 'package:oxyn/modules/youtube/ui/widgets/yt_widgets.dart';

const _androidUserAgent =
    'com.google.android.youtube/21.03.38 (Linux; U; Android 14) gzip';

class YtWatchScreen extends ConsumerStatefulWidget {
  const YtWatchScreen({super.key, required this.videoId, this.startAtSeconds});

  final String videoId;
  final int? startAtSeconds;

  @override
  ConsumerState<YtWatchScreen> createState() => _YtWatchScreenState();
}

class _YtWatchScreenState extends ConsumerState<YtWatchScreen> {
  late final Player _player;
  late final VideoController _controller;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  YtStreamOption? _stream;
  YtAdaptiveStreams? _adaptive;
  int? _selectedHeight;
  YtDownloadEntry? _offlineEntry;
  bool _offlineInitialized = false;
  YtCaption? _caption;
  YtWatchBundle? _bundle;
  String? _playerError;
  bool _initializing = false;
  bool _expanded = false;
  bool _autoplayed = false;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _buffering = false;
  double _speed = 1;
  int _lastSaveSeconds = -1;
  int _lastSkippedSegment = -1;
  String? _skipNotice;

  bool _showControls = true;
  Timer? _hideTimer;
  Timer? _sleepTimer;
  DateTime? _sleepAt;
  bool _sleepAtEnd = false;

  @override
  void initState() {
    super.initState();
    _player = Player(
      configuration: PlayerConfiguration(
        libass: true,
        bufferSize: 32 * 1024 * 1024,
      ),
    );
    _controller = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );
    _subscriptions.add(
      _player.stream.position.listen((position) {
        if (!mounted) return;
        _position = position;
        _maybeSkipSegment(position);
        _saveProgress(position);
        setState(() {});
      }),
    );
    _subscriptions.add(
      _player.stream.duration.listen((duration) {
        if (!mounted) return;
        _duration = duration;
        setState(() {});
      }),
    );
    _subscriptions.add(
      _player.stream.playing.listen((playing) {
        if (!mounted) return;
        setState(() => _playing = playing);
        _scheduleHide();
      }),
    );
    _subscriptions.add(
      _player.stream.buffering.listen((buffering) {
        if (!mounted) return;
        setState(() => _buffering = buffering);
      }),
    );
    _subscriptions.add(
      _player.stream.completed.listen((completed) {
        if (!mounted) return;
        if (completed) _onCompleted();
      }),
    );
    _subscriptions.add(
      _player.stream.error.listen((error) {
        if (!mounted) return;
        setState(() => _playerError = error);
      }),
    );
    _scheduleHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _sleepTimer?.cancel();
    _saveProgress(_position, force: true);
    WakelockPlus.disable();
    DiscordPresenceService.instance.clear();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _player.dispose();
    if (_expanded) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (!_playing) return;
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showControls = false);
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHide();
  }

  Future<void> _initialize(YtWatchBundle bundle) async {
    if (_initializing || _stream != null) return;
    _bundle = bundle;
    _initializing = true;
    final start = _initialStart();
    final offline = ref.read(ytDownloadsProvider).entryFor(widget.videoId);
    if (offline != null && offline.filesExist) {
      await _openOfflineEntry(offline, start);
      WakelockPlus.enable();
      if (!mounted) return;
      setState(() {});
      return;
    }
    final adaptive = await _loadAdaptiveStreams();
    _adaptive = adaptive;

    var opened = false;
    if (adaptive?.isPlayable == true) {
      final video = _pickAdaptive(adaptive!, _targetHeight());
      if (video != null) {
        _selectedHeight = video.height;
        opened = await _openAdaptive(video, adaptive.audio!, start);
        if (!opened) _selectedHeight = null;
      }
    }

    if (!opened) {
      final muxed = bundle.playback.muxedStreams;
      if (muxed.isEmpty) {
        _initializing = false;
        if (!mounted) return;
        setState(() {
          _playerError =
              'No playable stream was returned for this video. It may be '
              'age-restricted, region-locked or require a YouTube sign-in.';
        });
        return;
      }
      final stream = _pickMuxed(muxed, _targetHeight());
      _stream = stream;
      _selectedHeight = stream.height;
      await _player.open(
        Media(stream.url, httpHeaders: _streamHeaders),
        play: false,
      );
      if (start > Duration.zero) await _player.seek(start);
      await _player.setRate(_speed);
      await _player.play();
    }

    await _applyPreferredCaption(bundle);
    WakelockPlus.enable();
    if (!mounted) return;
    setState(() {});
    if (ref.read(ytPrefsProvider).discordPresence) {
      unawaited(
        DiscordPresenceService.instance.startWatching(
          title: bundle.video.title,
          state: bundle.video.channelName ?? 'Oxyn',
        ),
      );
    }
  }

  Future<void> _applyPreferredCaption(YtWatchBundle bundle) async {
    final preferred = ref.read(ytPrefsProvider).captionLanguage;
    if (preferred.trim().isEmpty || bundle.page.captions.isEmpty) return;
    final caption = ytCaptionForLanguage(bundle.page.captions, preferred);
    if (caption == null) return;
    try {
      await _player.setSubtitleTrack(
        SubtitleTrack.uri(caption.url, language: caption.languageCode),
      );
      _caption = caption;
    } catch (_) {
      _caption = null;
    }
  }

  Future<void> _setCaption(YtCaption? caption) async {
    try {
      if (caption == null) {
        await _player.setSubtitleTrack(SubtitleTrack.no());
      } else {
        await _player.setSubtitleTrack(
          SubtitleTrack.uri(caption.url, language: caption.languageCode),
        );
      }
    } catch (_) {
      return;
    }
    if (!mounted) return;
    setState(() => _caption = caption);
    ref
        .read(ytPrefsProvider.notifier)
        .setCaptionLanguage(caption?.languageCode ?? '');
  }

  void _toggleCaptions() {
    final captions = _bundle?.page.captions ?? const <YtCaption>[];
    if (captions.isEmpty) return;
    if (_caption != null) {
      unawaited(_setCaption(null));
      return;
    }
    final preferred = ytCaptionForLanguage(
      captions,
      ref.read(ytPrefsProvider).captionLanguage,
    );
    final caption =
        preferred ??
        captions.firstWhere(
          (item) => !item.isAutoGenerated,
          orElse: () => captions.first,
        );
    unawaited(_setCaption(caption));
  }

  Map<String, String> get _streamHeaders => {
    'User-Agent': _androidUserAgent,
    'Origin': 'https://www.youtube.com',
    'Referer': 'https://www.youtube.com/',
  };

  int _targetHeight() {
    final height = ref.read(ytPrefsProvider).qualityHeight;
    return height > 0 ? height : 720;
  }

  Future<YtAdaptiveStreams?> _loadAdaptiveStreams() async {
    try {
      return await ref
          .read(ytAdaptiveExtractorProvider)
          .load(widget.videoId)
          .timeout(const Duration(seconds: 25));
    } catch (_) {
      return null;
    }
  }

  YtStreamOption? _pickAdaptive(YtAdaptiveStreams streams, int target) {
    final candidates = streams.video
        .where((stream) => stream.height == target)
        .toList();
    if (candidates.isEmpty) {
      for (final stream in streams.video) {
        if (stream.height <= target) {
          candidates.add(stream);
          break;
        }
      }
    }
    if (candidates.isEmpty && streams.video.isNotEmpty) {
      candidates.add(streams.video.first);
    }
    if (candidates.isEmpty) return null;
    return candidates.firstWhere(
      (stream) => stream.mimeType.contains('avc1'),
      orElse: () => candidates.first,
    );
  }

  YtStreamOption _pickMuxed(List<YtStreamOption> muxed, int target) {
    return muxed.reduce(
      (a, b) => (a.height - target).abs() < (b.height - target).abs() ? a : b,
    );
  }

  Future<bool> _openAdaptive(
    YtStreamOption video,
    YtStreamOption audio,
    Duration start, {
    bool play = true,
  }) async {
    try {
      await _player.open(
        Media(video.url, httpHeaders: _streamHeaders),
        play: false,
      );
      await _player.setAudioTrack(
        AudioTrack.uri(audio.url, title: 'Original audio', language: 'und'),
      );
      if (start > Duration.zero) await _player.seek(start);
      await _player.setRate(_speed);
      if (play) await _player.play();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _openOfflineEntry(YtDownloadEntry entry, Duration start) async {
    await _player.open(Media(entry.path), play: false);
    final audioPath = entry.audioPath;
    if (audioPath != null) {
      try {
        await _player.setAudioTrack(
          AudioTrack.uri(
            Uri.file(audioPath).toString(),
            title: 'Original audio',
            language: 'und',
          ),
        );
      } catch (_) {
        // A missing audio track should not prevent the video from opening.
      }
    }
    if (start > Duration.zero) await _player.seek(start);
    await _player.setRate(_speed);
    await _player.play();
  }

  Duration _initialStart() {
    final prefs = ref.read(ytPrefsProvider);
    if (!prefs.resumePlayback) {
      return widget.startAtSeconds != null
          ? Duration(seconds: widget.startAtSeconds!)
          : Duration.zero;
    }
    final history = ref.read(ytLibraryProvider).historyFor(widget.videoId);
    if (history != null && history.positionMs > 5000) {
      return Duration(milliseconds: history.positionMs);
    }
    return widget.startAtSeconds != null
        ? Duration(seconds: widget.startAtSeconds!)
        : Duration.zero;
  }

  Future<void> _initializeOffline(YtDownloadEntry entry) async {
    if (_offlineInitialized) return;
    _offlineInitialized = true;
    _offlineEntry = entry;
    final start = _initialStart();
    await _openOfflineEntry(entry, start);
    WakelockPlus.enable();
    if (!mounted) return;
    setState(() {});
    if (ref.read(ytPrefsProvider).discordPresence) {
      unawaited(
        DiscordPresenceService.instance.startWatching(
          title: entry.video.title,
          state: entry.video.channelName ?? 'Oxyn',
        ),
      );
    }
  }

  Widget _buildOffline(YtDownloadEntry entry) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _initializeOffline(entry);
    });
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Offline video')),
      body: ListView(
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Video(controller: _controller),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.video.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${entry.height}p${entry.hasSeparateAudio ? ' · adaptive audio' : ''} '
                  '• ${entry.video.channelName ?? 'YouTube'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Playing from your offline downloads. Resume position and '
                  'watch history still apply.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _saveProgress(Duration position, {bool force = false}) {
    final video = _bundle?.video ?? _offlineEntry?.video;
    if (video == null) return;
    final seconds = position.inSeconds;
    if (!force && seconds == _lastSaveSeconds) return;
    if (!force && seconds % 5 != 0) return;
    _lastSaveSeconds = seconds;
    ref
        .read(ytLibraryProvider.notifier)
        .recordWatch(
          video,
          positionMs: position.inMilliseconds,
          durationMs: _duration.inMilliseconds,
        );
  }

  void _maybeSkipSegment(Duration position) {
    final prefs = ref.read(ytPrefsProvider);
    if (!prefs.sponsorBlock || _bundle == null) return;
    final segments = _bundle!.segments
        .where((segment) => prefs.sponsorCategories.contains(segment.category))
        .toList();
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      if (position >= segment.start &&
          position < segment.end &&
          i != _lastSkippedSegment) {
        _lastSkippedSegment = i;
        _player.seek(segment.end);
        if (mounted) {
          setState(
            () => _skipNotice = 'Skipped ${_segmentLabel(segment.category)}',
          );
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) setState(() => _skipNotice = null);
          });
        }
        return;
      }
    }
  }

  String _segmentLabel(String category) {
    switch (category) {
      case 'selfpromo':
        return 'sponsor';
      case 'interaction':
        return 'interaction reminder';
      case 'intro':
        return 'intro';
      case 'outro':
        return 'outro';
      case 'preview':
        return 'preview';
      case 'music_offtopic':
        return 'non-music section';
      case 'filler':
        return 'filler';
      default:
        return 'sponsor';
    }
  }

  void _onCompleted() {
    if (_sleepAtEnd) {
      _sleepAtEnd = false;
      _player.pause();
      if (mounted) setState(() {});
      return;
    }
    if (_autoplayed) return;
    final prefs = ref.read(ytPrefsProvider);
    final related = _bundle?.page.related ?? const <YtVideo>[];
    if (!prefs.autoplayNext || related.isEmpty) return;
    _autoplayed = true;
    context.pushReplacement('/watch/${related.first.id}');
  }

  String get _sleepLabel {
    if (_sleepAtEnd) return 'At end of video';
    final at = _sleepAt;
    if (at == null) return 'Off';
    final minutes = (at.difference(DateTime.now()).inSeconds / 60).ceil();
    return 'Off in ${minutes.clamp(1, 999)} min';
  }

  void _setSleepTimer(Duration? duration, {bool atEnd = false}) {
    _sleepTimer?.cancel();
    if (atEnd) {
      setState(() {
        _sleepAt = null;
        _sleepAtEnd = true;
      });
      return;
    }
    if (duration == null) {
      setState(() {
        _sleepAt = null;
        _sleepAtEnd = false;
      });
      return;
    }
    final deadline = DateTime.now().add(duration);
    _sleepTimer = Timer(duration, () {
      _player.pause();
      if (!mounted) return;
      setState(() {
        _sleepAt = null;
        _sleepAtEnd = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Sleep timer ended')));
    });
    setState(() {
      _sleepAt = deadline;
      _sleepAtEnd = false;
    });
  }

  Future<void> _showSleepTimerSheet() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(
            title: Text(
              'Sleep timer',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          for (final entry in const {
            'off': 'Off',
            '15': '15 minutes',
            '30': '30 minutes',
            '45': '45 minutes',
            '60': '60 minutes',
            'end': 'At end of video',
          }.entries)
            ListTile(
              title: Text(entry.value),
              trailing:
                  (entry.key == 'end' && _sleepAtEnd) ||
                      (entry.key == 'off' && _sleepAt == null && !_sleepAtEnd)
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(context, entry.key),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'end') {
      _setSleepTimer(null, atEnd: true);
    } else if (choice == 'off') {
      _setSleepTimer(null);
    } else {
      _setSleepTimer(Duration(minutes: int.parse(choice)));
    }
  }

  Future<void> _download(YtWatchBundle data, YtDownloadsState downloads) async {
    final video = data.video;
    if (downloads.isDownloading(video.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This video is already downloading')),
      );
      return;
    }
    if (downloads.entryFor(video.id) != null) {
      context.push('/downloads');
      return;
    }

    final downloadHeight = ref.read(ytPrefsProvider).downloadHeight;
    final targetHeight = downloadHeight > 0
        ? downloadHeight
        : (_selectedHeight ?? _targetHeight());
    var adaptive = _adaptive;
    if (adaptive == null && downloadHeight != 360) {
      adaptive = await _loadAdaptiveStreams();
      if (!mounted) return;
    }

    YtStreamOption? videoStream;
    YtStreamOption? audioStream;
    if (downloadHeight != 360 && adaptive?.isPlayable == true) {
      videoStream = _pickAdaptive(adaptive!, targetHeight);
      audioStream = adaptive.audio;
    }

    if (videoStream == null) {
      final muxed = data.playback.muxedStreams;
      if (muxed.isNotEmpty) {
        videoStream = _pickMuxed(muxed, targetHeight);
        audioStream = null;
      }
    }

    if (videoStream == null && adaptive?.isPlayable == true) {
      videoStream = _pickAdaptive(adaptive!, targetHeight);
      audioStream = adaptive.audio;
    }

    if (videoStream == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No downloadable stream was returned.')),
      );
      return;
    }

    final resolved = videoStream;
    unawaited(
      ref
          .read(ytDownloadsProvider.notifier)
          .start(video, resolved, audioStream: audioStream),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Downloading ${resolved.height}p'
          '${audioStream != null ? ' with adaptive audio' : ''} in the '
          'background. Track progress in Downloads.',
        ),
      ),
    );
  }

  Future<void> _changeQuality(int height) async {
    final position = _position;
    final playing = _playing;
    final adaptive = _adaptive;
    _selectedHeight = height;
    setState(() {});

    if (adaptive?.isPlayable == true) {
      final video = _pickAdaptive(adaptive!, height);
      if (video != null) {
        final opened = await _openAdaptive(
          video,
          adaptive.audio!,
          position,
          play: playing,
        );
        if (opened) return;
      }
    }

    final muxed = _bundle?.playback.muxedStreams ?? const [];
    if (muxed.isEmpty) return;
    final stream = _pickMuxed(muxed, height);
    _stream = stream;
    await _player.open(
      Media(stream.url, httpHeaders: _streamHeaders),
      play: false,
    );
    if (position > Duration.zero) await _player.seek(position);
    await _player.setRate(_speed);
    if (playing) {
      await _player.play();
    } else {
      await _player.pause();
    }
    if (mounted) setState(() {});
  }

  List<int> get _availableHeights {
    final heights = <int>{};
    for (final stream in _adaptive?.video ?? const <YtStreamOption>[]) {
      heights.add(stream.height);
    }
    for (final stream
        in _bundle?.playback.muxedStreams ?? const <YtStreamOption>[]) {
      heights.add(stream.height);
    }
    final sorted = heights.where((height) => height > 0).toList()
      ..sort((a, b) => b.compareTo(a));
    return sorted;
  }

  void _togglePlay() {
    if (_playing) {
      _player.pause();
    } else {
      _player.play();
    }
  }

  void _seekBy(int seconds) {
    final target = _position + Duration(seconds: seconds);
    _player.seek(
      target < Duration.zero
          ? Duration.zero
          : (target > _duration && _duration > Duration.zero
                ? _duration
                : target),
    );
  }

  Future<void> _setFullscreen(bool value) async {
    setState(() => _expanded = value);
    if (value) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(
      ytDownloadsProvider.select((state) => state.entryFor(widget.videoId)),
    );
    if (offline != null && offline.filesExist) return _buildOffline(offline);

    final async = ref.watch(ytWatchProvider(widget.videoId));
    final bundle = async.value;
    if (bundle != null && _stream == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _initialize(bundle);
      });
    }
    if (_expanded) return _buildFullscreen(async);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 1000;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: YtErrorState(
            error: error,
            onRetry: () {
              ref.invalidate(ytWatchProvider(widget.videoId));
              if (mounted) {
                setState(() {
                  _stream = null;
                  _playerError = null;
                  _initializing = false;
                });
              }
            },
          ),
        ),
        data: (data) {
          final content = <Widget>[
            _buildPlayerArea(data),
            _buildInfo(data, isWide),
            if (!isWide) _RelatedSection(data: data, dense: false),
          ];
          final panel = isWide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 24),
                        children: content,
                      ),
                    ),
                    SizedBox(
                      width: 390,
                      child: _RelatedSection(data: data, dense: true),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 120),
                  children: content,
                );
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(ytWatchProvider(widget.videoId));
              await ref.read(ytWatchProvider(widget.videoId).future);
            },
            child: panel,
          );
        },
      ),
    );
  }

  Widget _buildFullscreen(AsyncValue<YtWatchBundle> async) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: _YtGestureLayer(
        onTap: _toggleControls,
        onSeekBy: _seekBy,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: Video(
                controller: _controller,
                controls: NoVideoControls,
                fit: BoxFit.contain,
              ),
            ),
            if (_playerError != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _playerError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              ),
            if (_showControls || !_playing)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => _setFullscreen(false),
                        icon: const Icon(
                          Icons.fullscreen_exit_rounded,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          async.value?.video.title ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_showControls || !_playing)
              Align(
                alignment: Alignment.bottomCenter,
                child: _PlayerBar(
                  position: _position,
                  duration: _duration,
                  playing: _playing,
                  speed: _speed,
                  buffering: _buffering,
                  onPlayPause: _togglePlay,
                  onSeek: (value) => _player.seek(value),
                  onBack: () => _seekBy(-10),
                  onForward: () => _seekBy(10),
                  onFullscreen: () => _setFullscreen(false),
                  expanded: true,
                  onSettings: () => _showSettingsSheet(),
                  hasCaptions: async.value?.page.captions.isNotEmpty ?? false,
                  captionsOn: _caption != null,
                  onCaptions: _toggleCaptions,
                ),
              ),
            if (_skipNotice != null)
              Positioned(
                left: 16,
                bottom: 92,
                child: _SkipNotice(label: _skipNotice!),
              ),
            if (_buffering)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerArea(YtWatchBundle data) {
    return Container(
      color: Colors.black,
      child: _YtGestureLayer(
        onTap: _toggleControls,
        onSeekBy: _seekBy,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_stream != null)
                Video(
                  controller: _controller,
                  controls: NoVideoControls,
                  fit: BoxFit.contain,
                )
              else
                Center(
                  child: _playerError == null
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.play_disabled_rounded,
                                color: Colors.white70,
                                size: 40,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _playerError!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12.5,
                                ),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                onPressed: () => launchUrl(
                                  Uri.parse(
                                    'https://www.youtube.com/watch?v=${data.video.id}',
                                  ),
                                  mode: LaunchMode.externalApplication,
                                ),
                                child: const Text('Open on YouTube'),
                              ),
                            ],
                          ),
                        ),
                ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedOpacity(
                  opacity: _showControls || !_playing ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(4, 4, 8, 20),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black54, Colors.transparent],
                      ),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => context.pop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: Colors.white,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            data.video.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        if (_sleepAt != null || _sleepAtEnd)
                          const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(
                              Icons.bedtime_rounded,
                              color: Colors.white70,
                              size: 17,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_skipNotice != null)
                Positioned(
                  left: 12,
                  bottom: 76,
                  child: _SkipNotice(label: _skipNotice!),
                ),
              if (_playing && _showControls)
                const Center(
                  child: IgnorePointer(
                    child: Icon(
                      Icons.pause_circle_outline_rounded,
                      color: Colors.white70,
                      size: 56,
                    ),
                  ),
                ),
              if (_buffering)
                const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AnimatedOpacity(
                  opacity: _showControls || !_playing ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: _PlayerBar(
                    position: _position,
                    duration: _duration,
                    playing: _playing,
                    speed: _speed,
                    buffering: _buffering,
                    onPlayPause: _togglePlay,
                    onSeek: (value) => _player.seek(value),
                    onBack: () => _seekBy(-10),
                    onForward: () => _seekBy(10),
                    onFullscreen: () => _setFullscreen(true),
                    expanded: false,
                    onSettings: _showSettingsSheet,
                    hasCaptions: data.page.captions.isNotEmpty,
                    captionsOn: _caption != null,
                    onCaptions: _toggleCaptions,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfo(YtWatchBundle data, bool isWide) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final roundness = ref.watch(
      themePrefsProvider.select((p) => p.uiRoundness),
    );
    final video = data.video;
    final library = ref.watch(ytLibraryProvider);
    final downloads = ref.watch(ytDownloadsProvider);
    final offline = downloads.entryFor(video.id);
    final liked = library.isLiked(video.id);
    final saved = library.isSaved(video.id);
    final channel = data.page.channel;
    final subscribed = channel != null && library.isSubscribed(channel.id);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            video.title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              if (video.viewsText != null && video.viewsText!.isNotEmpty)
                Text(
                  video.viewsText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              if (video.viewsText != null && video.publishedText != null)
                Text(
                  '  •  ',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              if (video.publishedText != null)
                Text(
                  video.publishedText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              YtPill(
                icon: liked ? Icons.thumb_up_rounded : Icons.thumb_up_outlined,
                label: data.likes != null ? ytFormatCount(data.likes) : 'Like',
                active: liked,
                onTap: () {
                  ref.read(ytLibraryProvider.notifier).toggleLiked(video);
                  setState(() {});
                },
              ),
              if (data.dislikes != null)
                YtPill(
                  icon: Icons.thumb_down_outlined,
                  label: ytFormatCount(data.dislikes),
                  onTap: null,
                ),
              YtPill(
                icon: saved
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                label: saved ? 'Saved' : 'Save',
                active: saved,
                onTap: () {
                  ref.read(ytLibraryProvider.notifier).toggleWatchLater(video);
                  setState(() {});
                },
              ),
              YtPill(
                icon: offline != null
                    ? Icons.download_done_rounded
                    : downloads.isDownloading(video.id)
                    ? Icons.downloading_rounded
                    : Icons.download_outlined,
                label: offline != null
                    ? 'Offline'
                    : downloads.isDownloading(video.id)
                    ? 'Saving…'
                    : 'Download',
                active: offline != null,
                onTap: () => _download(data, downloads),
              ),
              YtPill(
                icon: Icons.share_outlined,
                label: 'Share',
                onTap: () => SharePlus.instance.share(
                  ShareParams(
                    uri: Uri.parse(video.shareUrl),
                    subject: video.title,
                  ),
                ),
              ),
              YtPill(
                icon: Icons.playlist_add_rounded,
                label: 'Playlist',
                onTap: () => _showPlaylistSheet(video),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (channel != null && channel.name.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(roundness * 1.4),
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: channel.id.isEmpty
                        ? null
                        : () => context.push('/channel/${channel.id}'),
                    child: YtAvatar(
                      url: channel.avatar,
                      name: channel.name,
                      size: 44,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: channel.id.isEmpty
                              ? null
                              : () => context.push('/channel/${channel.id}'),
                          child: Text(
                            channel.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (channel.subscribersText != null)
                          Text(
                            channel.subscribersText!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (channel.id.isNotEmpty)
                    FilledButton.tonal(
                      onPressed: () {
                        ref
                            .read(ytLibraryProvider.notifier)
                            .toggleSubscription(channel);
                        setState(() {});
                      },
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(roundness),
                        ),
                      ),
                      child: Text(subscribed ? 'Subscribed' : 'Subscribe'),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          if (data.page.chapters.isNotEmpty)
            _ChaptersList(
              chapters: data.page.chapters,
              onSeek: (start) => _player.seek(start),
            ),
          if (data.page.description != null &&
              data.page.description!.trim().isNotEmpty)
            _DescriptionBox(
              description: data.page.description!,
              onSeekTimestamp: (seconds) =>
                  _player.seek(Duration(seconds: seconds)),
            ),
          if (ref.watch(ytPrefsProvider.select((p) => p.showComments)))
            _CommentsSection(videoId: widget.videoId),
          if (isWide) const SizedBox(height: 12),
        ],
      ),
    );
  }

  void _showPlaylistSheet(YtVideo video) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        return Consumer(
          builder: (context, ref, _) {
            final playlists = ref.watch(ytLibraryProvider).playlists;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: const Text(
                      'Save to playlist',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.add_rounded),
                    title: const Text('New playlist'),
                    onTap: () {
                      final playlist = ref
                          .read(ytLibraryProvider.notifier)
                          .createPlaylist(video.title, video: video);
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Created "${playlist.name}"')),
                      );
                    },
                  ),
                  ...playlists.map(
                    (playlist) => CheckboxListTile(
                      value: playlist.videos.any((item) => item.id == video.id),
                      title: Text(playlist.name),
                      subtitle: Text('${playlist.videos.length} videos'),
                      onChanged: (checked) {
                        if (checked == true) {
                          ref
                              .read(ytLibraryProvider.notifier)
                              .addToPlaylist(playlist.id, video);
                        } else {
                          ref
                              .read(ytLibraryProvider.notifier)
                              .removeFromPlaylist(playlist.id, video.id);
                        }
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showSettingsSheet() {
    final bundle = _bundle;
    final theme = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        return Consumer(
          builder: (context, ref, _) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Playback settings',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Quality',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final height in _availableHeights)
                        ChoiceChip(
                          label: Text('${height}p'),
                          selected: _selectedHeight == height,
                          onSelected: (_) {
                            Navigator.pop(context);
                            _changeQuality(height);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Speed',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final speed in const [
                        0.25,
                        0.5,
                        0.75,
                        1.0,
                        1.25,
                        1.5,
                        1.75,
                        2.0,
                      ])
                        ChoiceChip(
                          label: Text('${speed}x'),
                          selected: _speed == speed,
                          onSelected: (_) {
                            Navigator.pop(context);
                            setState(() => _speed = speed);
                            _player.setRate(speed);
                          },
                        ),
                    ],
                  ),
                  if (bundle != null && bundle.page.captions.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Captions',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Off'),
                          selected: _caption == null,
                          onSelected: (_) {
                            Navigator.pop(context);
                            unawaited(_setCaption(null));
                          },
                        ),
                        for (final caption in bundle.page.captions)
                          ChoiceChip(
                            label: Text(
                              caption.isAutoGenerated
                                  ? '${caption.name} (auto)'
                                  : caption.name,
                            ),
                            selected: _caption?.url == caption.url,
                            onSelected: (_) {
                              Navigator.pop(context);
                              unawaited(_setCaption(caption));
                            },
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('SponsorBlock'),
                    subtitle: const Text(
                      'Skip sponsors and intros automatically',
                    ),
                    value: ref.watch(
                      ytPrefsProvider.select((p) => p.sponsorBlock),
                    ),
                    onChanged: (_) =>
                        ref.read(ytPrefsProvider.notifier).toggleSponsorBlock(),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Autoplay next'),
                    value: ref.watch(
                      ytPrefsProvider.select((p) => p.autoplayNext),
                    ),
                    onChanged: (_) =>
                        ref.read(ytPrefsProvider.notifier).toggleAutoplayNext(),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.bedtime_outlined),
                    title: const Text('Sleep timer'),
                    subtitle: Text(_sleepLabel),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.pop(context);
                      _showSleepTimerSheet();
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

enum _YtDragTarget { brightness, volume }

/// Gesture surface for the player: tap for controls, double-tap either side
/// to seek, and vertical swipe on either side for brightness or volume.
class _YtGestureLayer extends StatefulWidget {
  const _YtGestureLayer({
    required this.child,
    required this.onTap,
    required this.onSeekBy,
  });

  final Widget child;
  final VoidCallback onTap;
  final ValueChanged<int> onSeekBy;

  @override
  State<_YtGestureLayer> createState() => _YtGestureLayerState();
}

class _YtGestureLayerState extends State<_YtGestureLayer> {
  double _brightness = 1;
  double _volume = 1;
  bool _dragging = false;
  _YtDragTarget _dragTarget = _YtDragTarget.volume;
  int _doubleTapSeconds = 10;
  int? _seekNotice;
  Timer? _noticeTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLevels());
  }

  Future<void> _loadLevels() async {
    try {
      VolumeController.instance.showSystemUI = false;
      final brightness = await ScreenBrightness.instance.application;
      final volume = await VolumeController.instance.getVolume();
      if (!mounted) return;
      setState(() {
        _brightness = brightness.clamp(0.0, 1.0);
        _volume = volume.clamp(0.0, 1.0);
      });
    } catch (_) {
      // Desktop and unsupported devices simply keep the default levels.
    }
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    if (Platform.isAndroid || Platform.isIOS) {
      unawaited(_resetBrightness());
    }
    super.dispose();
  }

  Future<void> _resetBrightness() async {
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } catch (_) {}
  }

  void _showSeek(int seconds) {
    widget.onSeekBy(seconds);
    unawaited(HapticFeedback.selectionClick());
    _noticeTimer?.cancel();
    setState(() {
      _seekNotice = seconds;
      _doubleTapSeconds = seconds;
    });
    _noticeTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _seekNotice = null);
    });
  }

  void _startDrag(DragStartDetails details, double width) {
    final target = details.localPosition.dx < width / 2
        ? _YtDragTarget.brightness
        : _YtDragTarget.volume;
    setState(() {
      _dragTarget = target;
      _dragging = true;
    });
  }

  void _updateDrag(DragUpdateDetails details, double height) {
    if (!_dragging) return;
    final delta = -details.delta.dy / (height * 0.8);
    final isVolume = _dragTarget == _YtDragTarget.volume;
    final next = isVolume
        ? (_volume + delta).clamp(0.0, 1.0)
        : (_brightness + delta).clamp(0.0, 1.0);
    setState(() {
      if (isVolume) {
        _volume = next;
      } else {
        _brightness = next;
      }
    });
    unawaited(_applyLevel(isVolume, next));
  }

  Future<void> _applyLevel(bool isVolume, double value) async {
    try {
      if (isVolume) {
        await VolumeController.instance.setVolume(value);
      } else {
        await ScreenBrightness.instance.setApplicationScreenBrightness(value);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onDoubleTapDown: (details) {
            _doubleTapSeconds =
                details.localPosition.dx < constraints.maxWidth / 2 ? -10 : 10;
          },
          onDoubleTap: () => _showSeek(_doubleTapSeconds),
          onVerticalDragStart: (details) =>
              _startDrag(details, constraints.maxWidth),
          onVerticalDragUpdate: (details) =>
              _updateDrag(details, constraints.maxHeight),
          onVerticalDragEnd: (_) {
            if (mounted) setState(() => _dragging = false);
          },
          onVerticalDragCancel: () {
            if (mounted) setState(() => _dragging = false);
          },
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              widget.child,
              Positioned.fill(
                child: IgnorePointer(
                  child: Stack(
                    children: [
                      if (_dragging)
                        Align(
                          alignment: _dragTarget == _YtDragTarget.volume
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 36),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${((_dragTarget == _YtDragTarget.volume ? _volume : _brightness) * 100).round()}%',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  width: 46,
                                  height: 150,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(23),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  alignment: Alignment.bottomCenter,
                                  child: FractionallySizedBox(
                                    heightFactor:
                                        _dragTarget == _YtDragTarget.volume
                                        ? _volume
                                        : _brightness,
                                    child: ColoredBox(color: cs.primary),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Icon(
                                  _dragTarget == _YtDragTarget.volume
                                      ? (_volume <= 0
                                            ? Icons.volume_off_rounded
                                            : _volume < 0.5
                                            ? Icons.volume_down_rounded
                                            : Icons.volume_up_rounded)
                                      : Icons.light_mode_rounded,
                                  color: Colors.white,
                                  size: 26,
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_seekNotice != null)
                        Align(
                          alignment: _seekNotice! < 0
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _seekNotice! < 0
                                        ? Icons.fast_rewind_rounded
                                        : Icons.fast_forward_rounded,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${_seekNotice! > 0 ? '+' : ''}${_seekNotice}s',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SkipNotice extends StatelessWidget {
  const _SkipNotice({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.fast_forward_rounded, color: Colors.white, size: 16),
          const SizedBox(width: 6),
          Text(
            'Skipped $label',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _PlayerBar extends StatelessWidget {
  const _PlayerBar({
    required this.position,
    required this.duration,
    required this.playing,
    required this.speed,
    required this.buffering,
    required this.onPlayPause,
    required this.onSeek,
    required this.onBack,
    required this.onForward,
    required this.onFullscreen,
    required this.expanded,
    required this.onSettings,
    required this.hasCaptions,
    required this.captionsOn,
    required this.onCaptions,
  });

  final Duration position;
  final Duration duration;
  final bool playing;
  final double speed;
  final bool buffering;
  final VoidCallback onPlayPause;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onFullscreen;
  final bool expanded;
  final VoidCallback onSettings;
  final bool hasCaptions;
  final bool captionsOn;
  final VoidCallback onCaptions;

  @override
  Widget build(BuildContext context) {
    final max = duration.inMilliseconds > 0
        ? duration.inMilliseconds.toDouble()
        : 1.0;
    final value = position.inMilliseconds.clamp(0, max.toInt()).toDouble();
    final buttonStyle = IconButton.styleFrom(
      minimumSize: const Size(36, 36),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
    return Container(
      padding: EdgeInsets.fromLTRB(4, 12, 8, expanded ? 14 : 4),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2.5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white24,
              thumbColor: Colors.white,
            ),
            child: Slider(
              value: value.clamp(0, max),
              max: max,
              onChanged: (v) => onSeek(Duration(milliseconds: v.round())),
            ),
          ),
          Row(
            children: [
              IconButton(
                onPressed: onPlayPause,
                style: buttonStyle,
                icon: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                ),
              ),
              IconButton(
                onPressed: onBack,
                style: buttonStyle,
                icon: const Icon(
                  Icons.replay_10_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              IconButton(
                onPressed: onForward,
                style: buttonStyle,
                icon: const Icon(
                  Icons.forward_10_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 2, right: 4),
                  child: Text(
                    '${ytFormatDuration(position)} / ${ytFormatDuration(duration)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              if (speed != 1)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    '${speed}x',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (hasCaptions)
                IconButton(
                  onPressed: onCaptions,
                  tooltip: captionsOn ? 'Captions on' : 'Captions off',
                  style: buttonStyle,
                  icon: Icon(
                    Icons.closed_caption_rounded,
                    color: captionsOn ? Colors.white : Colors.white54,
                    size: 21,
                  ),
                ),
              IconButton(
                onPressed: onSettings,
                style: buttonStyle,
                icon: const Icon(
                  Icons.tune_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              IconButton(
                onPressed: onFullscreen,
                style: buttonStyle,
                icon: Icon(
                  expanded
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChaptersList extends StatelessWidget {
  const _ChaptersList({required this.chapters, required this.onSeek});

  final List<YtChapter> chapters;
  final ValueChanged<Duration> onSeek;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Chapters',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: chapters
                .map(
                  (chapter) => ActionChip(
                    avatar: const Icon(Icons.play_arrow_rounded, size: 14),
                    label: Text(
                      '${ytFormatDuration(chapter.start)}  ${chapter.title}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    onPressed: () => onSeek(chapter.start),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _DescriptionBox extends StatefulWidget {
  const _DescriptionBox({
    required this.description,
    required this.onSeekTimestamp,
  });

  final String description;
  final ValueChanged<int> onSeekTimestamp;

  @override
  State<_DescriptionBox> createState() => _DescriptionBoxState();
}

class _DescriptionBoxState extends State<_DescriptionBox> {
  bool _expanded = false;

  void _openTimestamp(String value) {
    final match = RegExp(r'(\d{1,2}:)?\d{1,2}:\d{2}').firstMatch(value);
    if (match == null) return;
    final parts = match.group(0)!.split(':').map(int.parse).toList();
    var seconds = 0;
    for (final part in parts) {
      seconds = seconds * 60 + part;
    }
    widget.onSeekTimestamp(seconds);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(GlobalUI.uiRoundness * 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Description',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Text(
              widget.description,
              maxLines: _expanded ? null : 3,
              overflow: _expanded ? null : TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                height: 1.45,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(_expanded ? 'Show less' : 'Show more'),
              ),
              TextButton(
                onPressed: () => widget.onSeekTimestamp(0),
                child: const Text('From the beginning'),
              ),
            ],
          ),
          if (_expanded)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: RegExp(r'(\d{1,2}:)?\d{1,2}:\d{2}')
                  .allMatches(widget.description)
                  .take(20)
                  .map(
                    (match) => ActionChip(
                      label: Text(
                        match.group(0)!,
                        style: const TextStyle(fontSize: 11),
                      ),
                      onPressed: () => _openTimestamp(match.group(0)!),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }
}

class _RelatedSection extends StatelessWidget {
  const _RelatedSection({required this.data, required this.dense});

  final YtWatchBundle data;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(dense ? 10 : 14, 10, 10, 2),
          child: Row(
            children: [
              Text(
                'Up next',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '${data.page.related.length} videos',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (dense)
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 120),
              itemCount: data.page.related.length,
              itemBuilder: (context, index) => YtVideoTile(
                dense: true,
                video: data.page.related[index],
                onTap: () =>
                    context.push('/watch/${data.page.related[index].id}'),
              ),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: data.page.related.length,
            itemBuilder: (context, index) => YtVideoTile(
              video: data.page.related[index],
              onTap: () =>
                  context.push('/watch/${data.page.related[index].id}'),
            ),
          ),
      ],
    );
  }
}

class _CommentsSection extends ConsumerStatefulWidget {
  const _CommentsSection({required this.videoId});

  final String videoId;

  @override
  ConsumerState<_CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends ConsumerState<_CommentsSection> {
  final List<YtComment> _comments = [];
  String? _continuation;
  bool _loadedOnce = false;
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(ytCommentsProvider(widget.videoId));
    final theme = Theme.of(context);
    final page = async.value;
    if (page != null && !_loadedOnce) {
      _loadedOnce = true;
      _comments.addAll(page.comments);
      _continuation = page.continuation;
    }
    final total = page?.totalText
        ?.replaceFirst(RegExp(r'\s*comments?\s*$', caseSensitive: false), '')
        .trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(GlobalUI.uiRoundness * 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Comments',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (total != null && total.isNotEmpty)
                Text(
                  ' · $total',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(width: 8),
              if (async.isLoading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (async.hasError)
            Text(
              'Comments are unavailable right now.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else if (_comments.isEmpty && !async.isLoading)
            Text(
              'No comments yet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            ..._comments
                .take(30)
                .map((comment) => _CommentTile(comment: comment)),
          if (_continuation != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _loading ? null : _loadMore,
                child: Text(_loading ? 'Loading…' : 'Show more comments'),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _loadMore() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final page = await ref
          .read(ytClientProvider)
          .comments(widget.videoId, continuation: _continuation);
      if (!mounted) return;
      setState(() {
        final existing = _comments.map((comment) => comment.id).toSet();
        _comments.addAll(
          page.comments.where((comment) => existing.add(comment.id)),
        );
        _continuation = page.continuation;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load more comments')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

class _CommentTile extends StatefulWidget {
  const _CommentTile({required this.comment});

  final YtComment comment;

  @override
  State<_CommentTile> createState() => _CommentTileState();
}

class _CommentTileState extends State<_CommentTile> {
  bool _expanded = false;

  YtComment get comment => widget.comment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      fontSize: 11,
      color: theme.colorScheme.onSurfaceVariant,
    );
    final isLong = comment.text.length > 360;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          YtAvatar(url: comment.authorAvatar, name: comment.author, size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        comment.author,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (comment.publishedText != null) ...[
                      const SizedBox(width: 6),
                      Text(comment.publishedText!, style: muted),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  comment.text,
                  maxLines: _expanded ? null : 6,
                  overflow: _expanded ? null : TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
                ),
                if (isLong)
                  TextButton(
                    onPressed: () => setState(() => _expanded = !_expanded),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(_expanded ? 'Show less' : 'Read more'),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (comment.likeCount != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.thumb_up_outlined,
                              size: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(comment.likeCount!, style: muted),
                          ],
                        ),
                      if (comment.replyCount != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text('${comment.replyCount} replies', style: muted),
                          ],
                        ),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(
                            ClipboardData(
                              text: '${comment.author}: ${comment.text}',
                            ),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Comment copied')),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(
                            'Copy',
                            style: muted?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
