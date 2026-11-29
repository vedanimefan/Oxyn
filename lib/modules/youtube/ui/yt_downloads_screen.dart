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
        .where((entry) => entry.value.error == null && !entry.value.cancelled)
        .toList();
    final failed = state.active.entries
        .where((entry) => entry.value.error != null || entry.value.cancelled)
        .toList();

    if (state.completed.isEmpty && active.isEmpty && failed.isEmpty) {
      return const AppScaffold(
        title: 'Downloads',
        body: YtEmptyState(
          icon: Icons.download_rounded,
          title: 'No downloads yet',
          message:
              'Tap Download on a video to save an HD or 360p copy for offline '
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
            _SectionHeader(
              title: 'Downloading',
              detail: '${active.length} active',
            ),
            for (final entry in active)
              _ActiveDownload(videoId: entry.key, progress: entry.value),
          ],
          if (failed.isNotEmpty) ...[
            _SectionHeader(
              title: 'Needs attention',
              detail: '${failed.length} failed',
              action: TextButton.icon(
                onPressed: () => ref
                    .read(ytDownloadsProvider.notifier)
                    .clearFinishedErrors(),
                icon: const Icon(Icons.clear_all_rounded, size: 18),
                label: const Text('Clear failed'),
              ),
            ),
            for (final entry in failed)
              _ActiveDownload(videoId: entry.key, progress: entry.value),
          ],
          if (state.completed.isNotEmpty) ...[
            _SectionHeader(
              title: 'Available offline',
              detail:
                  '${state.completed.length} '
                  '${state.completed.length == 1 ? 'video' : 'videos'} · '
                  '${_formatBytes(state.totalBytes)}',
              action: TextButton.icon(
                onPressed: () => _clear(context, ref),
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('Clear all'),
              ),
            ),
            for (final entry in state.completed)
              YtVideoTile(
                video: entry.video,
                onTap: () => context.push('/watch/${entry.video.id}'),
                trailing: IconButton(
                  tooltip:
                      'Delete ${entry.height}p · '
                      '${_formatBytes(entry.sizeBytes)} download',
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
              'HD downloads keep YouTube’s video and audio tracks in two '
              'files and play them together offline, so no muxer is needed. '
              'When HD extraction is unavailable, Oxyn falls back to the '
              'single 360p file.',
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
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.detail,
    this.action,
  });

  final String title;
  final String detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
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
    final failed = error != null || cancelled;
    final title = progress.video?.title;
    final quality = progress.stream?.height;
    final percent = progress.fraction == null
        ? null
        : (progress.fraction! * 100).floor();
    final canRetry = progress.video != null && progress.stream != null;

    return ListTile(
      leading: failed
          ? Icon(
              error != null
                  ? Icons.error_outline_rounded
                  : Icons.cancel_outlined,
              color: error != null ? theme.colorScheme.error : null,
            )
          : SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                value: progress.fraction,
              ),
            ),
      title: Text(
        title ??
            (error ?? (cancelled ? 'Download cancelled' : 'Saving video…')),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (failed)
            Text(
              error ?? 'Cancelled',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            )
          else ...[
            const SizedBox(height: 4),
            Text(
              [
                if (percent != null) '$percent%',
                if (quality != null && quality > 0) '${quality}p',
                if (progress.received > 0) _formatBytes(progress.received),
                if (progress.total > 0) 'of ${_formatBytes(progress.total)}',
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: progress.fraction),
          ],
        ],
      ),
      trailing: failed
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Retry download',
                  onPressed: canRetry
                      ? () => ref
                            .read(ytDownloadsProvider.notifier)
                            .retry(videoId)
                      : null,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
                IconButton(
                  tooltip: 'Remove',
                  onPressed: () =>
                      ref.read(ytDownloadsProvider.notifier).remove(videoId),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            )
          : IconButton(
              tooltip: 'Cancel',
              icon: const Icon(Icons.stop_circle_outlined),
              onPressed: () =>
                  ref.read(ytDownloadsProvider.notifier).cancel(videoId),
            ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes >= 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(0)} KB';
}
