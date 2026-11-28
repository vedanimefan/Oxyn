import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/modules/youtube/data/yt_store.dart';
import 'package:oxyn/modules/youtube/ui/widgets/yt_widgets.dart';

class YtLibraryScreen extends ConsumerWidget {
  const YtLibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 5,
      child: AppScaffold(
        title: 'Library',
        actions: [
          IconButton(
            tooltip: 'Downloads',
            onPressed: () => context.push('/downloads'),
            icon: const Icon(Icons.download_outlined),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
        body: Column(
          children: [
            const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: 'History'),
                Tab(text: 'Watch later'),
                Tab(text: 'Liked'),
                Tab(text: 'Subscriptions'),
                Tab(text: 'Playlists'),
              ],
            ),
            const Expanded(
              child: TabBarView(
                children: [
                  _HistoryTab(),
                  _WatchLaterTab(),
                  _LikedTab(),
                  _SubscriptionsTab(),
                  _PlaylistsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(ytLibraryProvider.select((s) => s.history));
    if (history.isEmpty) {
      return const YtEmptyState(
        icon: Icons.history_rounded,
        title: 'Watch history is empty',
        message:
            'Videos you watch will show up here and appear in Continue watching.',
      );
    }
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: () =>
                  ref.read(ytLibraryProvider.notifier).clearHistory(),
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              label: const Text('Clear history'),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 120),
            itemCount: history.length,
            itemBuilder: (context, index) {
              final entry = history[index];
              return YtVideoTile(
                video: entry.video,
                progress: entry.progress,
                onTap: () => context.push(
                  '/watch/${entry.video.id}?t=${(entry.positionMs / 1000).floor()}',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16),
                  onPressed: () => ref
                      .read(ytLibraryProvider.notifier)
                      .removeHistory(entry.video.id),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _WatchLaterTab extends ConsumerWidget {
  const _WatchLaterTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final videos = ref.watch(ytLibraryProvider.select((s) => s.watchLater));
    if (videos.isEmpty) {
      return const YtEmptyState(
        icon: Icons.bookmark_border_rounded,
        title: 'Nothing saved yet',
        message: 'Tap Save on any video to keep it here for later.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 120, top: 6),
      itemCount: videos.length,
      itemBuilder: (context, index) => YtVideoTile(
        video: videos[index],
        onTap: () => context.push('/watch/${videos[index].id}'),
        trailing: IconButton(
          icon: const Icon(Icons.bookmark_remove_outlined, size: 18),
          onPressed: () => ref
              .read(ytLibraryProvider.notifier)
              .toggleWatchLater(videos[index]),
        ),
      ),
    );
  }
}

class _LikedTab extends ConsumerWidget {
  const _LikedTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final videos = ref.watch(ytLibraryProvider.select((s) => s.liked));
    if (videos.isEmpty) {
      return const YtEmptyState(
        icon: Icons.thumb_up_alt_outlined,
        title: 'No liked videos',
        message: 'Liked videos are stored on this device.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 120, top: 6),
      itemCount: videos.length,
      itemBuilder: (context, index) => YtVideoTile(
        video: videos[index],
        onTap: () => context.push('/watch/${videos[index].id}'),
        trailing: IconButton(
          icon: const Icon(Icons.thumb_down_alt_outlined, size: 18),
          onPressed: () =>
              ref.read(ytLibraryProvider.notifier).toggleLiked(videos[index]),
        ),
      ),
    );
  }
}

class _SubscriptionsTab extends ConsumerWidget {
  const _SubscriptionsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channels = ref.watch(
      ytLibraryProvider.select((s) => s.subscriptions),
    );
    if (channels.isEmpty) {
      return const YtEmptyState(
        icon: Icons.subscriptions_outlined,
        title: 'No subscriptions',
        message: 'Subscribe to channels to keep them here.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 120, top: 6),
      itemCount: channels.length,
      itemBuilder: (context, index) {
        final channel = channels[index];
        return YtChannelTile(
          channel: channel,
          onTap: () => context.push('/channel/${channel.id}'),
          trailing: IconButton(
            tooltip: 'Unsubscribe',
            icon: const Icon(Icons.notifications_off_outlined, size: 18),
            onPressed: () => ref
                .read(ytLibraryProvider.notifier)
                .toggleSubscription(channel),
          ),
        );
      },
    );
  }
}

class _PlaylistsTab extends ConsumerWidget {
  const _PlaylistsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(ytLibraryProvider.select((s) => s.playlists));
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 8, top: 4),
            child: TextButton.icon(
              onPressed: () => _createPlaylist(context, ref),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New playlist'),
            ),
          ),
        ),
        Expanded(
          child: playlists.isEmpty
              ? const YtEmptyState(
                  icon: Icons.playlist_add_rounded,
                  title: 'No playlists',
                  message:
                      'Create a playlist to collect videos on this device.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 120),
                  itemCount: playlists.length,
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    return _LocalPlaylistTile(
                      playlist: playlist,
                      onTap: () =>
                          context.push('/local-playlist/${playlist.id}'),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _createPlaylist(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New playlist'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Playlist name'),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    ref.read(ytLibraryProvider.notifier).createPlaylist(name);
  }
}

class _LocalPlaylistTile extends StatelessWidget {
  const _LocalPlaylistTile({required this.playlist, required this.onTap});

  final YtLocalPlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      onTap: onTap,
      leading: SizedBox(
        width: 92,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: playlist.videos.isEmpty
              ? AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ColoredBox(
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: const Icon(Icons.playlist_play_rounded),
                  ),
                )
              : AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        playlist.videos.first.thumbnailUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => ColoredBox(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: const Icon(Icons.playlist_play_rounded),
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomRight,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          margin: const EdgeInsets.all(4),
                          color: Colors.black87,
                          child: Text(
                            '${playlist.videos.length}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
      title: Text(
        playlist.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text('${playlist.videos.length} videos'),
    );
  }
}
