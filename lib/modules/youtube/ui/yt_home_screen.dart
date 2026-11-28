import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:skeletonizer/skeletonizer.dart';

import 'package:oxyn/common/models/ui_style_enums.dart';
import 'package:oxyn/common/state/theme_prefs_provider.dart';
import 'package:oxyn/common/widgets/app_logo.dart';
import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/common/widgets/smart_image.dart';
import 'package:oxyn/modules/youtube/models/yt_models.dart';
import 'package:oxyn/modules/youtube/state/yt_providers.dart';
import 'package:oxyn/modules/youtube/ui/widgets/yt_widgets.dart';

class YtHomeScreen extends ConsumerStatefulWidget {
  const YtHomeScreen({super.key});

  @override
  ConsumerState<YtHomeScreen> createState() => _YtHomeScreenState();
}

class _YtHomeScreenState extends ConsumerState<YtHomeScreen> {
  String? _activeTopic;

  @override
  Widget build(BuildContext context) {
    final home = ref.watch(ytHomeProvider);
    final topics = ref.watch(ytTopicSearchesProvider);
    final cs = Theme.of(context).colorScheme;

    return AppScaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(ytHomeProvider);
          try {
            await ref.read(ytHomeProvider.future);
          } catch (_) {}
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            const SliverToBoxAdapter(child: _Header()),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 42,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: YtPill(
                        icon: Icons.auto_awesome_rounded,
                        label: 'All',
                        active: _activeTopic == null,
                        onTap: () {
                          setState(() => _activeTopic = null);
                          ref.invalidate(ytHomeProvider);
                        },
                      ),
                    ),
                    ...topics.map(
                      (topic) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: YtPill(
                          icon: _topicIcon(topic.title),
                          label: topic.title,
                          active: _activeTopic == topic.title,
                          onTap: () => _openTopic(topic.query, topic.title),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 4)),
            ...home.when(
              loading: () => _loadingSlivers(cs),
              error: (error, _) => [
                SliverToBoxAdapter(
                  child: YtErrorState(
                    error: error,
                    onRetry: () => ref.invalidate(ytHomeProvider),
                  ),
                ),
              ],
              data: (data) => _dataSlivers(data),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      ),
    );
  }

  void _openTopic(String query, String title) {
    context.push(
      Uri(
        path: '/feed',
        queryParameters: {'query': query, 'title': title},
      ).toString(),
    );
  }

  IconData _topicIcon(String title) {
    switch (title) {
      case 'Music':
        return Icons.music_note_rounded;
      case 'Gaming':
        return Icons.sports_esports_rounded;
      case 'Movies & trailers':
        return Icons.movie_rounded;
      case 'Technology':
        return Icons.memory_rounded;
      case 'News':
        return Icons.newspaper_rounded;
      case 'Podcasts':
        return Icons.podcasts_rounded;
      case 'Comedy':
        return Icons.sentiment_very_satisfied_rounded;
      case 'Sports':
        return Icons.sports_soccer_rounded;
      case 'Learning':
        return Icons.school_rounded;
      case 'Live now':
        return Icons.sensors_rounded;
      default:
        return Icons.explore_rounded;
    }
  }

  List<Widget> _loadingSlivers(ColorScheme cs) {
    return [
      const SliverToBoxAdapter(child: SizedBox(height: 12)),
      SliverToBoxAdapter(
        child: Skeletonizer(
          enabled: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var row = 0; row < 2; row++) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Container(
                    width: 140,
                    height: 16,
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                  ),
                ),
                SizedBox(
                  height: 238,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: 5,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, index) => SizedBox(
                      width: 268,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: 16 / 9,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest.withValues(
                                  alpha: 0.4,
                                ),
                                borderRadius: BorderRadius.circular(
                                  GlobalUI.uiRoundness,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            height: 12,
                            width: 210,
                            color: cs.surfaceContainerHighest.withValues(
                              alpha: 0.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 10,
                            width: 130,
                            color: cs.surfaceContainerHighest.withValues(
                              alpha: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _dataSlivers(YtHomeData data) {
    final slivers = <Widget>[];
    final featured = data.rows.isNotEmpty && data.rows.first.videos.isNotEmpty
        ? data.rows.first.videos.first
        : null;

    if (featured != null) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
            child: _FeaturedCard(
              video: featured,
              label: data.rows.first.title,
              onTap: () => _openVideo(featured),
            ),
          ),
        ),
      );
    }

    if (data.continueWatching.isNotEmpty) {
      slivers.add(
        SliverToBoxAdapter(
          child: YtSectionHeader(
            title: 'Continue watching',
            leading: const Icon(Icons.play_circle_outline_rounded, size: 18),
            onMore: () => context.go('/library'),
          ),
        ),
      );
      slivers.add(
        SliverToBoxAdapter(
          child: SizedBox(
            height: 244,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              itemCount: data.continueWatching.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final entry = data.continueWatching[index];
                return YtVideoCard(
                  key: ValueKey('continue-${entry.video.id}'),
                  video: entry.video,
                  width: 268,
                  progress: entry.progress,
                  onTap: () => _openVideo(entry.video, entry.positionMs),
                );
              },
            ),
          ),
        ),
      );
    }

    for (final row in data.rows) {
      if (row.videos.isEmpty) continue;
      slivers.add(
        SliverToBoxAdapter(
          child: YtSectionHeader(
            title: row.title,
            onMore: row.query == null
                ? null
                : () => _openTopic(row.query!, row.title),
          ),
        ),
      );
      slivers.add(
        SliverToBoxAdapter(
          child: SizedBox(
            height: 244,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              itemCount: row.videos.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final video = row.videos[index];
                return YtVideoCard(
                  key: ValueKey('${row.title}-${video.id}'),
                  video: video,
                  width: 268,
                  onTap: () => _openVideo(video),
                );
              },
            ),
          ),
        ),
      );
    }

    if (slivers.isEmpty) {
      slivers.add(
        const SliverToBoxAdapter(
          child: YtEmptyState(
            icon: Icons.explore_off_rounded,
            title: 'Nothing to show yet',
            message:
                'Search for a video or subscribe to channels to build your feed.',
          ),
        ),
      );
    }
    return slivers;
  }

  void _openVideo(YtVideo video, [int startMs = 0]) {
    final query = startMs > 0 ? '?t=${(startMs / 1000).floor()}' : '';
    context.push('/watch/${video.id}$query');
  }
}

class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
      child: Row(
        children: [
          const AppLogo(size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Oxyn',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    height: 1.0,
                  ),
                ),
                Text(
                  'YouTube, made yours',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontSize: 11.5,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Search',
            onPressed: () => context.go('/search'),
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class _FeaturedCard extends ConsumerWidget {
  const _FeaturedCard({
    required this.video,
    required this.label,
    required this.onTap,
  });

  final YtVideo video;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final roundness = ref.watch(
      themePrefsProvider.select((p) => p.uiRoundness),
    );
    final radius = BorderRadius.circular(roundness * 1.8);
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = (constraints.maxWidth * 0.46).clamp(200.0, 420.0);
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: ClipRRect(
              borderRadius: radius,
              child: SizedBox(
                height: height,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SmartImage(
                      imageUrl: video.thumbnailUrl,
                      fit: BoxFit.cover,
                      memCacheWidth: 1280,
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.35),
                            Colors.black.withValues(alpha: 0.88),
                          ],
                          stops: const [0.2, 0.62, 1.0],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              label.toUpperCase(),
                              style: TextStyle(
                                color: cs.onPrimary,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            video.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              height: 1.18,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              if (video.channelName != null)
                                Text(
                                  video.channelName!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              if (video.viewsText != null) ...[
                                const Text(
                                  '  •  ',
                                  style: TextStyle(color: Colors.white70),
                                ),
                                Text(
                                  video.viewsText!,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      right: 18,
                      bottom: 16,
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
