import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/modules/youtube/data/yt_store.dart';
import 'package:oxyn/modules/youtube/models/yt_models.dart';
import 'package:oxyn/modules/youtube/state/yt_providers.dart';
import 'package:oxyn/modules/youtube/ui/widgets/yt_widgets.dart';

class YtPlaylistScreen extends ConsumerStatefulWidget {
  const YtPlaylistScreen({super.key, required this.id, this.isLocal = false});

  final String id;
  final bool isLocal;

  @override
  ConsumerState<YtPlaylistScreen> createState() => _YtPlaylistScreenState();
}

class _YtPlaylistScreenState extends ConsumerState<YtPlaylistScreen> {
  YtPlaylistPage? _page;
  String? _continuation;
  bool _loadingMore = false;

  @override
  Widget build(BuildContext context) {
    if (widget.isLocal) return _buildLocal(context);
    final async = ref.watch(ytPlaylistProvider(widget.id));
    if (_page == null && async.value != null) {
      _page = async.value;
      _continuation = async.value?.continuation;
    }
    return AppScaffold(
      title: async.value?.title ?? 'Playlist',
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => YtErrorState(
          error: error,
          onRetry: () => ref.invalidate(ytPlaylistProvider(widget.id)),
        ),
        data: (page) {
          final videos = _page?.videos ?? page.videos;
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 120),
            itemCount: videos.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return _PlaylistHeader(
                  title: page.title,
                  subtitle: [
                    if (page.channelName != null) page.channelName!,
                    if (page.videoCountText != null) page.videoCountText!,
                  ].join(' • '),
                  thumbnail: page.thumbnail,
                  onPlayAll: videos.isEmpty
                      ? null
                      : () => context.push('/watch/${videos.first.id}'),
                );
              }
              if (index == videos.length + 1) {
                if (_continuation == null) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.all(12),
                  child: Center(
                    child: TextButton(
                      onPressed: _loadingMore ? null : _loadMore,
                      child: Text(_loadingMore ? 'Loading…' : 'Load more'),
                    ),
                  ),
                );
              }
              final video = videos[index - 1];
              return YtVideoTile(
                video: video,
                onTap: () => context.push('/watch/${video.id}'),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final page = await ref
          .read(ytClientProvider)
          .playlist(widget.id, continuation: _continuation);
      if (!mounted) return;
      final current = _page;
      if (current == null) return;
      final existing = current.videos.map((video) => video.id).toSet();
      setState(() {
        _page = YtPlaylistPage(
          id: current.id,
          title: current.title,
          videos: [
            ...current.videos,
            ...page.videos.where((video) => existing.add(video.id)),
          ],
          continuation: page.continuation,
        );
        _continuation = page.continuation;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load more videos')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Widget _buildLocal(BuildContext context) {
    final playlist = ref.watch(
      ytLibraryProvider.select(
        (state) =>
            state.playlists.where((item) => item.id == widget.id).firstOrNull,
      ),
    );
    if (playlist == null) {
      return AppScaffold(
        title: 'Playlist',
        body: const YtEmptyState(
          icon: Icons.playlist_remove_rounded,
          title: 'Playlist not found',
        ),
      );
    }
    return AppScaffold(
      title: playlist.name,
      actions: [
        PopupMenuButton<String>(
          onSelected: (value) async {
            if (value == 'rename') {
              await _renamePlaylist(playlist);
            } else if (value == 'delete') {
              await _deletePlaylist(playlist);
            }
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'rename', child: Text('Rename')),
            PopupMenuItem(value: 'delete', child: Text('Delete playlist')),
          ],
        ),
      ],
      body: playlist.videos.isEmpty
          ? const YtEmptyState(
              icon: Icons.playlist_add_rounded,
              title: 'This playlist is empty',
              message: 'Use Save → Playlist on a video to add it here.',
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 120),
              itemCount: playlist.videos.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return _PlaylistHeader(
                    title: playlist.name,
                    subtitle: '${playlist.videos.length} videos',
                    thumbnail: playlist.videos.first.thumbnailUrl,
                    onPlayAll: () =>
                        context.push('/watch/${playlist.videos.first.id}'),
                  );
                }
                final video = playlist.videos[index - 1];
                return YtVideoTile(
                  video: video,
                  onTap: () => context.push('/watch/${video.id}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () => ref
                        .read(ytLibraryProvider.notifier)
                        .removeFromPlaylist(playlist.id, video.id),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _renamePlaylist(YtLocalPlaylist playlist) async {
    final controller = TextEditingController(text: playlist.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename playlist'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name == null) return;
    ref.read(ytLibraryProvider.notifier).renamePlaylist(playlist.id, name);
  }

  Future<void> _deletePlaylist(YtLocalPlaylist playlist) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete playlist?'),
        content: Text('"${playlist.name}" will be removed from this device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    ref.read(ytLibraryProvider.notifier).deletePlaylist(playlist.id);
    if (mounted) context.pop();
  }
}

class _PlaylistHeader extends StatelessWidget {
  const _PlaylistHeader({
    required this.title,
    required this.subtitle,
    this.thumbnail,
    this.onPlayAll,
  });

  final String title;
  final String subtitle;
  final String? thumbnail;
  final VoidCallback? onPlayAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 132,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: thumbnail == null
                    ? ColoredBox(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Icon(Icons.playlist_play_rounded),
                      )
                    : Image.network(thumbnail!, fit: BoxFit.cover),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: onPlayAll,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Play all'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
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
