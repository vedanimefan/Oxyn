import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:share_plus/share_plus.dart';

import 'package:oxyn/modules/youtube/data/yt_store.dart';
import 'package:oxyn/modules/youtube/models/yt_models.dart';
import 'package:oxyn/modules/youtube/state/yt_providers.dart';
import 'package:oxyn/modules/youtube/ui/widgets/yt_widgets.dart';

const _androidUserAgent =
    'com.google.android.youtube/21.03.38 (Linux; U; Android 14) gzip';

class YtShortsScreen extends ConsumerStatefulWidget {
  const YtShortsScreen({super.key});

  @override
  ConsumerState<YtShortsScreen> createState() => _YtShortsScreenState();
}

class _YtShortsScreenState extends ConsumerState<YtShortsScreen> {
  final PageController _pageController = PageController();
  late final Player _player;
  late final VideoController _controller;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  List<YtVideo> _videos = const [];
  int _index = 0;
  bool _opening = false;
  bool _playing = false;
  bool _buffering = false;
  String? _error;
  String _loadedVideoId = '';
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _player = Player(
      configuration: PlayerConfiguration(
        libass: true,
        bufferSize: 24 * 1024 * 1024,
      ),
    );
    _controller = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );
    _subscriptions.add(
      _player.stream.playing.listen((playing) {
        if (mounted) setState(() => _playing = playing);
      }),
    );
    _subscriptions.add(
      _player.stream.buffering.listen((buffering) {
        if (mounted) setState(() => _buffering = buffering);
      }),
    );
    _subscriptions.add(
      _player.stream.position.listen((position) {
        if (mounted) setState(() => _position = position);
      }),
    );
    _subscriptions.add(
      _player.stream.duration.listen((duration) {
        if (mounted) setState(() => _duration = duration);
      }),
    );
    _subscriptions.add(
      _player.stream.completed.listen((completed) {
        if (!mounted || !completed) return;
        if (!ref.read(ytPrefsProvider).shortsAutoplay) return;
        if (_index >= _videos.length - 1) return;
        _pageController.nextPage(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        );
      }),
    );
    _subscriptions.add(
      _player.stream.error.listen((error) {
        if (mounted) setState(() => _error = error);
      }),
    );
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _player.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _syncVideos(List<YtVideo> videos) {
    if (_videos.isNotEmpty || videos.isEmpty) return;
    _videos = videos;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _open(0);
    });
  }

  Future<void> _open(int index) async {
    if (_videos.isEmpty) return;
    final safeIndex = index.clamp(0, _videos.length - 1);
    final video = _videos[safeIndex];
    if (_opening || video.id == _loadedVideoId) return;
    _opening = true;
    setState(() {
      _error = null;
      _index = safeIndex;
      _loadedVideoId = video.id;
    });
    try {
      final playback = await ref.read(ytClientProvider).player(video.id);
      final streams = playback.muxedStreams;
      if (streams.isEmpty) {
        throw Exception('No playable stream for this Short.');
      }
      await _player.open(
        Media(
          streams.first.url,
          httpHeaders: {
            'User-Agent': _androidUserAgent,
            'Origin': 'https://www.youtube.com',
            'Referer': 'https://www.youtube.com/',
          },
        ),
      );
      await _player.setVolume(100);
      ref.read(ytLibraryProvider.notifier).recordWatch(video);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      _opening = false;
      if (mounted) setState(() {});
    }
  }

  void _togglePlay() {
    if (_playing) {
      _player.pause();
    } else {
      _player.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(ytShortsProvider);
    if (async.value != null) _syncVideos(async.value!);
    final library = ref.watch(ytLibraryProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: async.when(
        loading: () =>
            const Center(child: CircularProgressIndicator(color: Colors.white)),
        error: (error, _) => Center(
          child: YtErrorState(
            error: error,
            onRetry: () => ref.invalidate(ytShortsProvider),
          ),
        ),
        data: (videos) {
          if (videos.isEmpty) {
            return const YtEmptyState(
              icon: Icons.smart_display_outlined,
              title: 'No Shorts found',
              message: 'Pull to refresh or try again later.',
            );
          }
          return Stack(
            children: [
              PageView.builder(
                controller: _pageController,
                scrollDirection: Axis.vertical,
                itemCount: videos.length,
                onPageChanged: (index) {
                  setState(() => _index = index);
                  _open(index);
                },
                itemBuilder: (context, index) {
                  final video = videos[index];
                  final active = index == _index;
                  return GestureDetector(
                    onTap: _togglePlay,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (active && _loadedVideoId == video.id)
                          Video(
                            controller: _controller,
                            controls: NoVideoControls,
                            fit: BoxFit.cover,
                          )
                        else
                          Image.network(
                            video.thumbnailUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                const ColoredBox(color: Colors.black),
                          ),
                        if (active && _error != null)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.play_disabled_rounded,
                                    color: Colors.white70,
                                    size: 38,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    _error!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (active && (_buffering || _opening))
                          const Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          ),
                        if (active && !_playing && !_opening)
                          Center(
                            child: Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.4),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 42,
                              ),
                            ),
                          ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black38,
                                Colors.transparent,
                                Colors.transparent,
                                Colors.black87,
                              ],
                              stops: [0, 0.22, 0.62, 1],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 14,
                          right: 90,
                          bottom: 100,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (video.channelName != null)
                                Text(
                                  video.channelName!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              const SizedBox(height: 5),
                              Text(
                                video.title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  height: 1.3,
                                ),
                              ),
                              if (video.viewsText != null) ...[
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.music_note_rounded,
                                      color: Colors.white,
                                      size: 13,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      video.viewsText!,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        Positioned(
                          right: 8,
                          bottom: 96,
                          child: Column(
                            children: [
                              if (video.channelId != null)
                                GestureDetector(
                                  onTap: () => context.push(
                                    '/channel/${video.channelId}',
                                  ),
                                  child: YtAvatar(
                                    url: video.channelAvatar,
                                    name: video.channelName,
                                    size: 42,
                                  ),
                                ),
                              const SizedBox(height: 16),
                              _ShortAction(
                                icon: library.isLiked(video.id)
                                    ? Icons.thumb_up_rounded
                                    : Icons.thumb_up_outlined,
                                label: library.isLiked(video.id)
                                    ? 'Liked'
                                    : 'Like',
                                active: library.isLiked(video.id),
                                onTap: () => ref
                                    .read(ytLibraryProvider.notifier)
                                    .toggleLiked(video),
                              ),
                              const SizedBox(height: 12),
                              _ShortAction(
                                icon: library.isSaved(video.id)
                                    ? Icons.bookmark_rounded
                                    : Icons.bookmark_border_rounded,
                                label: library.isSaved(video.id)
                                    ? 'Saved'
                                    : 'Save',
                                active: library.isSaved(video.id),
                                onTap: () => ref
                                    .read(ytLibraryProvider.notifier)
                                    .toggleWatchLater(video),
                              ),
                              const SizedBox(height: 12),
                              _ShortAction(
                                icon: Icons.share_outlined,
                                label: 'Share',
                                onTap: () => SharePlus.instance.share(
                                  ShareParams(
                                    uri: Uri.parse(video.shareUrl),
                                    subject: video.title,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              _ShortAction(
                                icon: Icons.volume_up_rounded,
                                label: 'Audio',
                                onTap: () => _player.setVolume(
                                  _player.state.volume > 0 ? 0 : 100,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 86,
                          child: IgnorePointer(
                            child: SizedBox(
                              height: 2,
                              child: LinearProgressIndicator(
                                value: _duration.inMilliseconds == 0
                                    ? 0
                                    : (_position.inMilliseconds /
                                              _duration.inMilliseconds)
                                          .clamp(0.0, 1.0),
                                backgroundColor: Colors.white24,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        if (active && index == 0)
                          Positioned(
                            top: MediaQuery.paddingOf(context).top + 6,
                            left: 12,
                            child: Row(
                              children: [
                                IconButton(
                                  onPressed: () => context.go('/home'),
                                  icon: const Icon(
                                    Icons.arrow_back_rounded,
                                    color: Colors.white,
                                  ),
                                ),
                                const Text(
                                  'Shorts',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ShortAction extends StatelessWidget {
  const _ShortAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: active ? 0.9 : 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: active ? Colors.black : Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}
