import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/modules/youtube/data/yt_downloads.dart';
import 'package:oxyn/modules/youtube/ui/widgets/yt_widgets.dart';

class YtDownloadsScreen extends ConsumerWidget {
  const YtDownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(ytDownloadsProvider);
    final theme = Theme.of(context);
    final active = state.active.entries
        .where((entry) => entry.value.error == null)
        .toList();

    if (state.completed.isEmpty && active.isEmpty) {
      return const AppScaffold(
        title: 'Downloads',
        body: YtEmptyState(
          icon: Icons.download_rounded,
          title: 'No downloads yet',
          message:
              'Tap Download on a video to save a 360p copy for offline '
              'playback.',
        ),
      );
    }

    return AppScaffold(
      title: 'Downloads',
      body: ListView(
        padding: const EdgeInsets.only(bottom: 120, top: 8),
        children: [
          if (active.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                'Downloading',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final entry in active)
              _ActiveDownload(videoId: entry.key, progress: entry.value),
          ],
          if (state.completed.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Available offline',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _clear(context, ref),
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text('Clear all'),
                  ),
                ],
              ),
            ),
            for (final entry in state.completed)
              YtVideoTile(
                video: entry.video,
                onTap: () => context.push('/watch/${entry.video.id}'),
                trailing: IconButton(
                  tooltip: 'Delete ${_bytes(entry.sizeBytes)} download',
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  onPressed: () => ref
                      .read(ytDownloadsProvider.notifier)
                      .remove(entry.video.id),
                ),
              ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Text(
              'Offline files use the 360p muxed stream. YouTube serves higher '
              'qualities as separate video and audio tracks, which need '
              'muxing before they can be stored as one file.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all downloads?'),
        content: const Text('Offline files will be removed from this device.'),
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
    for (final entry in ref.read(ytDownloadsProvider).completed) {
      await ref.read(ytDownloadsProvider.notifier).remove(entry.video.id);
    }
  }

  static String _bytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
}

class _ActiveDownload extends ConsumerWidget {
  const _ActiveDownload({required this.videoId, required this.progress});

  final String videoId;
  final YtDownloadProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final error = progress.error;
    final cancelled = progress.cancelled;
    return ListTile(
      leading: Icon(
        error != null
            ? Icons.error_outline_rounded
            : cancelled
            ? Icons.cancel_outlined
            : Icons.downloading_rounded,
        color: error != null ? theme.colorScheme.error : null,
      ),
      title: Text(
        error ?? (cancelled ? 'Download cancelled' : 'Saving video…'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (error == null && !cancelled) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(value: progress.fraction),
          ],
        ],
      ),
      trailing: IconButton(
        tooltip: error != null || cancelled ? 'Remove' : 'Cancel',
        icon: Icon(
          error != null || cancelled
              ? Icons.close_rounded
              : Icons.stop_circle_outlined,
        ),
        onPressed: () {
          if (error != null || cancelled) {
            ref.read(ytDownloadsProvider.notifier).remove(videoId);
          } else {
            ref.read(ytDownloadsProvider.notifier).cancel(videoId);
          }
        },
      ),
    );
  }
}
