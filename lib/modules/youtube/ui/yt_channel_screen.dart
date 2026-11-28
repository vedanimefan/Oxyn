import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:oxyn/common/models/ui_style_enums.dart';
import 'package:oxyn/common/widgets/smart_image.dart';
import 'package:oxyn/modules/youtube/data/yt_store.dart';
import 'package:oxyn/modules/youtube/models/yt_models.dart';
import 'package:oxyn/modules/youtube/state/yt_providers.dart';
import 'package:oxyn/modules/youtube/ui/widgets/yt_widgets.dart';

class YtChannelScreen extends ConsumerWidget {
  const YtChannelScreen({super.key, required this.channelId});

  final String channelId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ytChannelProvider(channelId));
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => SafeArea(
          child: Stack(
            children: [
              YtErrorState(
                error: error,
                onRetry: () => ref.invalidate(ytChannelProvider(channelId)),
              ),
              const Positioned(
                top: 6,
                left: 6,
                child: BackButton(color: Colors.white),
              ),
            ],
          ),
        ),
        data: (page) => _ChannelBody(page: page),
      ),
    );
  }
}

class _ChannelBody extends ConsumerStatefulWidget {
  const _ChannelBody({required this.page});

  final YtChannelPage page;

  @override
  ConsumerState<_ChannelBody> createState() => _ChannelBodyState();
}

class _ChannelBodyState extends ConsumerState<_ChannelBody> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final page = widget.page;
    final subscribed = ref.watch(
      ytLibraryProvider.select((s) => s.isSubscribed(page.channel.id)),
    );

    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          _ChannelHeader(
            page: page,
            subscribed: subscribed,
            onSubscribe: () {
              ref
                  .read(ytLibraryProvider.notifier)
                  .toggleSubscription(page.channel);
            },
          ),
          TabBar(
            tabs: const [
              Tab(text: 'Videos'),
              Tab(text: 'Shorts'),
              Tab(text: 'Playlists'),
            ],
            labelColor: cs.onSurface,
            unselectedLabelColor: cs.onSurfaceVariant,
            indicatorColor: cs.primary,
          ),
          Expanded(
            child: TabBarView(
              children: [
                _ChannelVideos(videos: page.videos),
                _ChannelShorts(shorts: page.shorts),
                _ChannelPlaylists(playlists: page.playlists),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChannelHeader extends StatelessWidget {
  const _ChannelHeader({
    required this.page,
    required this.subscribed,
    required this.onSubscribe,
  });

  final YtChannelPage page;
  final bool subscribed;
  final VoidCallback onSubscribe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final roundness = GlobalUI.uiRoundness;
    return Stack(
      children: [
        if (page.channel.banner != null)
          SizedBox(
            height: 130,
            width: double.infinity,
            child: YtBanner(url: page.channel.banner!),
          )
        else
          SizedBox(
            height: 80,
            width: double.infinity,
            child: ColoredBox(color: cs.surfaceContainerHighest),
          ),
        Positioned(
          top: 6,
          left: 6,
          child: CircleAvatar(
            backgroundColor: Colors.black.withValues(alpha: 0.4),
            child: IconButton(
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              onPressed: () => context.pop(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(
            top: 72,
            left: 16,
            right: 16,
            bottom: 10,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: cs.surface,
                  shape: BoxShape.circle,
                ),
                child: YtAvatar(
                  url: page.channel.avatar,
                  name: page.channel.name,
                  size: 76,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        page.channel.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (page.channel.subscribersText != null)
                        Text(
                          page.channel.subscribersText!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      if (page.channel.description != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            page.channel.description!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: FilledButton.tonal(
                  onPressed: onSubscribe,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(roundness),
                    ),
                  ),
                  child: Text(subscribed ? 'Subscribed' : 'Subscribe'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class YtBanner extends StatelessWidget {
  const YtBanner({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        SmartImage(imageUrl: url, fit: BoxFit.cover, memCacheWidth: 1200),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black26],
            ),
          ),
        ),
      ],
    );
  }
}

class _ChannelVideos extends StatelessWidget {
  const _ChannelVideos({required this.videos});

  final List<YtVideo> videos;

  @override
  Widget build(BuildContext context) {
    if (videos.isEmpty) {
      return const YtEmptyState(
        icon: Icons.videocam_off_outlined,
        title: 'No videos yet',
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / 320).floor().clamp(2, 6);
        final cellWidth =
            (constraints.maxWidth - 24 - (columns - 1) * 10) / columns;
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 120),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 10,
            mainAxisSpacing: 14,
            mainAxisExtent: cellWidth * 9 / 16 + 94,
          ),
          itemCount: videos.length,
          itemBuilder: (context, index) {
            final video = videos[index];
            return YtVideoCard(
              video: video,
              width: 1000,
              onTap: () => context.push('/watch/${video.id}'),
            );
          },
        );
      },
    );
  }
}

class _ChannelShorts extends StatelessWidget {
  const _ChannelShorts({required this.shorts});

  final List<YtVideo> shorts;

  @override
  Widget build(BuildContext context) {
    if (shorts.isEmpty) {
      return const YtEmptyState(
        icon: Icons.smart_display_outlined,
        title: 'No Shorts yet',
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 120),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 200,
        childAspectRatio: 0.62,
        crossAxisSpacing: 8,
        mainAxisSpacing: 10,
      ),
      itemCount: shorts.length,
      itemBuilder: (context, index) {
        final short = shorts[index];
        return GestureDetector(
          onTap: () => context.push('/watch/${short.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(GlobalUI.uiRoundness),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      SmartImage(
                        imageUrl: short.thumbnailUrl,
                        fit: BoxFit.cover,
                        memCacheWidth: 400,
                      ),
                      const Positioned(
                        left: 6,
                        bottom: 6,
                        child: Icon(
                          Icons.smart_display_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                short.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ChannelPlaylists extends StatelessWidget {
  const _ChannelPlaylists({required this.playlists});

  final List<YtPlaylist> playlists;

  @override
  Widget build(BuildContext context) {
    if (playlists.isEmpty) {
      return const YtEmptyState(
        icon: Icons.playlist_play_rounded,
        title: 'No playlists yet',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 120, top: 6),
      itemCount: playlists.length,
      itemBuilder: (context, index) {
        final playlist = playlists[index];
        return YtPlaylistTile(
          playlist: playlist,
          onTap: () => context.push('/playlist/${playlist.id}'),
        );
      },
    );
  }
}
