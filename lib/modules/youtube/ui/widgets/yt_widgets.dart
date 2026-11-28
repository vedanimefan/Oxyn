import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:skeletonizer/skeletonizer.dart';

import 'package:oxyn/common/state/theme_prefs_provider.dart';
import 'package:oxyn/common/state/ui_prefs_provider.dart';
import 'package:oxyn/common/widgets/smart_image.dart';
import 'package:oxyn/modules/youtube/models/yt_models.dart';

class YtAvatar extends StatelessWidget {
  const YtAvatar({
    super.key,
    this.url,
    this.name,
    this.size = 36,
    this.borderRadius,
  });

  final String? url;
  final String? name;
  final double size;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final initials = (name ?? '').trim();
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.circular(size / 2),
      child: url == null || url!.isEmpty
          ? Container(
              width: size,
              height: size,
              color: cs.primaryContainer,
              alignment: Alignment.center,
              child: Text(
                initials.isEmpty ? '?' : initials.substring(0, 1).toUpperCase(),
                style: TextStyle(
                  color: cs.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                  fontSize: size * 0.4,
                ),
              ),
            )
          : SmartImage(
              imageUrl: url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              memCacheWidth: (size * 3).round(),
            ),
    );
  }
}

class YtDurationBadge extends StatelessWidget {
  const YtDurationBadge({super.key, this.label, this.isLive = false});

  final String? label;
  final bool isLive;

  @override
  Widget build(BuildContext context) {
    final text = isLive ? 'LIVE' : (label ?? '');
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: isLive
            ? Theme.of(context).colorScheme.error
            : Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class YtThumbnail extends StatefulWidget {
  const YtThumbnail({
    super.key,
    required this.video,
    this.borderRadius,
    this.progress,
    this.height,
  });

  final YtVideo video;
  final BorderRadius? borderRadius;
  final double? progress;
  final double? height;

  @override
  State<YtThumbnail> createState() => _YtThumbnailState();
}

class _YtThumbnailState extends State<YtThumbnail> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius =
        widget.borderRadius ??
        BorderRadius.circular(GlobalUI.uiRoundness * 1.4);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ClipRRect(
        borderRadius: radius,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              SmartImage(
                imageUrl: widget.video.thumbnailUrl,
                fit: BoxFit.cover,
                memCacheWidth: 640,
                placeholder: (_, __) => Container(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                ),
              ),
              Positioned.fill(
                child: AnimatedOpacity(
                  opacity: _hovered ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: Container(
                    color: Colors.black.withValues(alpha: _hovered ? 0.22 : 0),
                    alignment: Alignment.center,
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 6,
                bottom: 6,
                child: YtDurationBadge(
                  label: widget.video.isLive
                      ? null
                      : ytFormatDuration(widget.video.duration),
                  isLive: widget.video.isLive,
                ),
              ),
              if (widget.progress != null && widget.progress! > 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    height: 3,
                    color: Colors.white.withValues(alpha: 0.25),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: widget.progress!.clamp(0.0, 1.0),
                      child: Container(color: cs.primary),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class YtVideoCard extends ConsumerWidget {
  const YtVideoCard({
    super.key,
    required this.video,
    required this.onTap,
    this.width = 268,
    this.progress,
    this.showChannel = true,
    this.forceWide,
  });

  final YtVideo video;
  final VoidCallback onTap;
  final double width;
  final double? progress;
  final bool showChannel;
  final bool? forceWide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final roundness = ref.watch(
      themePrefsProvider.select((p) => p.uiRoundness),
    );
    final cardStyle = ref.watch(uiPrefsProvider.select((p) => p.cardStyle));
    final bool isWide =
        forceWide ??
        ref.watch(
          uiPrefsProvider.select((p) => p.isMediaCardWide(p.cardStyle.name)),
        );
    final radius = BorderRadius.circular(roundness * 1.4);

    Widget meta = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          video.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.25,
            letterSpacing: -0.1,
          ),
        ),
        const SizedBox(height: 5),
        if (showChannel && video.channelName != null)
          Row(
            children: [
              YtAvatar(
                url: video.channelAvatar,
                name: video.channelName,
                size: 20,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  video.channelName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        if (video.viewsText != null || video.publishedText != null)
          Padding(
            padding: EdgeInsets.only(
              top: showChannel ? 2 : 5,
              left: showChannel ? 26 : 0,
            ),
            child: Text(
              [
                if (video.viewsText != null && video.viewsText!.isNotEmpty)
                  video.viewsText!,
                if (video.publishedText != null &&
                    video.publishedText!.isNotEmpty)
                  video.publishedText!,
              ].join(' • '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                fontSize: 11.5,
              ),
            ),
          ),
      ],
    );

    if (isWide && cardStyle != MediaCardStyle.classic) {
      return SizedBox(
        width: width,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: width * 0.44,
                    child: YtThumbnail(
                      video: video,
                      progress: progress,
                      borderRadius: BorderRadius.circular(roundness),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: meta,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: width,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              YtThumbnail(video: video, progress: progress),
              const SizedBox(height: 8),
              meta,
            ],
          ),
        ),
      ),
    );
  }
}

class YtVideoTile extends ConsumerWidget {
  const YtVideoTile({
    super.key,
    required this.video,
    required this.onTap,
    this.trailing,
    this.progress,
    this.dense = false,
  });

  final YtVideo video;
  final VoidCallback onTap;
  final Widget? trailing;
  final double? progress;
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final roundness = ref.watch(
      themePrefsProvider.select((p) => p.uiRoundness),
    );
    final thumbWidth = dense ? 150.0 : 168.0;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(roundness),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: thumbWidth,
                child: YtThumbnail(
                  video: video,
                  progress: progress,
                  borderRadius: BorderRadius.circular(roundness),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      video.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    if (video.channelName != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        video.channelName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (video.viewsText != null ||
                        video.publishedText != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (video.viewsText != null) video.viewsText!,
                          if (video.publishedText != null) video.publishedText!,
                        ].join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 4), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

class YtChannelTile extends StatelessWidget {
  const YtChannelTile({
    super.key,
    required this.channel,
    required this.onTap,
    this.trailing,
  });

  final YtChannel channel;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(GlobalUI.uiRoundness),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              YtAvatar(url: channel.avatar, name: channel.name, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      channel.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (channel.subscribersText != null)
                      Text(
                        channel.subscribersText!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (channel.description != null)
                      Text(
                        channel.description!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

class YtPlaylistTile extends StatelessWidget {
  const YtPlaylistTile({
    super.key,
    required this.playlist,
    required this.onTap,
  });

  final YtPlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final roundness = GlobalUI.uiRoundness;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(roundness),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(roundness),
                child: SizedBox(
                  width: 168,
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        SmartImage(
                          imageUrl: playlist.thumbnail,
                          fit: BoxFit.cover,
                          memCacheWidth: 480,
                        ),
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.78),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.playlist_play_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  playlist.videoCountText ?? 'Playlist',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playlist.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (playlist.channelName != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        playlist.channelName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class YtEmptyState extends StatelessWidget {
  const YtEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

class YtErrorState extends StatelessWidget {
  const YtErrorState({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final message = error is Exception
        ? error.toString().replaceFirst('Exception: ', '')
        : '$error';
    return YtEmptyState(
      icon: Icons.cloud_off_rounded,
      title: 'Could not load YouTube',
      message: message,
      action: onRetry == null
          ? null
          : FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
    );
  }
}

class YtVideoGridSkeleton extends StatelessWidget {
  const YtVideoGridSkeleton({super.key, this.count = 9});

  final int count;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Skeletonizer(
      enabled: true,
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 340,
          mainAxisExtent: 232,
          crossAxisSpacing: 10,
          mainAxisSpacing: 12,
        ),
        itemCount: count,
        itemBuilder: (context, index) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(GlobalUI.uiRoundness),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              height: 12,
              width: 180,
              color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 6),
            Container(
              height: 10,
              width: 120,
              color: cs.surfaceContainerHighest.withValues(alpha: 0.3),
            ),
          ],
        ),
      ),
    );
  }
}

class YtPill extends StatelessWidget {
  const YtPill({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: active ? cs.primaryContainer : cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? cs.onPrimaryContainer : cs.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: active ? cs.onPrimaryContainer : cs.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class YtSectionHeader extends StatelessWidget {
  const YtSectionHeader({
    super.key,
    required this.title,
    this.onMore,
    this.leading,
  });

  final String title;
  final VoidCallback? onMore;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 4),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 17,
                letterSpacing: -0.2,
              ),
            ),
          ),
          if (onMore != null)
            TextButton.icon(
              onPressed: onMore,
              icon: const Icon(Icons.chevron_right_rounded, size: 16),
              label: const Text('View all'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: theme.colorScheme.onSurfaceVariant,
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
