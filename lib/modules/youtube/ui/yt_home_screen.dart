import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:skeletonizer/skeletonizer.dart';

import 'package:oxyn/common/models/ui_style_enums.dart';
import 'package:oxyn/common/state/theme_prefs_provider.dart';
import 'package:oxyn/common/widgets/app_logo.dart';
import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/common/widgets/smart_image.dart';
import 'package:oxyn/modules/youtube/data/yt_auth.dart';
import 'package:oxyn/modules/youtube/models/yt_models.dart';
import 'package:oxyn/modules/youtube/state/yt_auth_provider.dart';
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

  static const _manageAccount = '__manage_account__';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final account = ref.watch(ytAuthProvider).value;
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
          if (account != null) ...[
            const SizedBox(width: 2),
            _AccountButton(
              account: account,
              onTap: () => _openAccountSheet(context, ref, account),
            ),
          ],
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Future<void> _openAccountSheet(
    BuildContext context,
    WidgetRef ref,
    YtAccount account,
  ) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AccountSheet(account: account),
    );
    if (!context.mounted || selected == null) return;
    if (selected == _manageAccount) {
      context.push('/settings/account');
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Switched to $selected')));
  }
}

class _AccountButton extends StatelessWidget {
  const _AccountButton({required this.account, required this.onTap});

  final YtAccount account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'YouTube account: ${account.displayName}',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: _ChannelAvatar(
            name: account.displayName,
            picture: account.displayPicture,
            radius: 17,
          ),
        ),
      ),
    );
  }
}

class _AccountSheet extends ConsumerStatefulWidget {
  const _AccountSheet({required this.account});

  final YtAccount account;

  @override
  ConsumerState<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends ConsumerState<_AccountSheet> {
  late Future<List<YtAccountChannel>> _channels;
  String? _switchingPageId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _channels = _loadChannels();
  }

  Future<List<YtAccountChannel>> _loadChannels() async {
    final channels = await ref.read(ytAuthProvider.notifier).accountChannels();
    if (channels.isNotEmpty) return channels;
    return [
      YtAccountChannel(
        pageId: '',
        name: widget.account.name,
        picture: widget.account.picture,
      ),
    ];
  }

  Future<void> _select(YtAccountChannel channel) async {
    if (_switchingPageId != null) return;
    if (channel.pageId == widget.account.pageId) return;
    setState(() {
      _switchingPageId = channel.pageId;
      _error = null;
    });
    try {
      await ref.read(ytAuthProvider.notifier).switchChannel(channel);
      if (mounted) Navigator.pop(context, channel.name);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _switchingPageId = null;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _ChannelAvatar(
                name: widget.account.displayName,
                picture: widget.account.displayPicture,
                radius: 24,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.account.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (widget.account.email.isNotEmpty)
                      Text(
                        widget.account.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: cs.outlineVariant.withValues(alpha: 0.4)),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
            child: Text(
              'Switch channel',
              style: theme.textTheme.labelLarge?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: FutureBuilder<List<YtAccountChannel>>(
              future: _channels,
              builder: (context, snapshot) {
                final channels = snapshot.data;
                if (snapshot.connectionState == ConnectionState.waiting &&
                    channels == null) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 22),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    ),
                  );
                }
                final items = channels?.isNotEmpty == true
                    ? channels!
                    : [
                        YtAccountChannel(
                          pageId: '',
                          name: widget.account.name,
                          picture: widget.account.picture,
                        ),
                      ];
                return ListView.builder(
                  shrinkWrap: true,
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final channel = items[index];
                    final active = channel.pageId == widget.account.pageId;
                    final busy = _switchingPageId == channel.pageId;
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: _ChannelAvatar(
                        name: channel.name,
                        picture: channel.picture,
                        radius: 20,
                      ),
                      title: Text(
                        channel.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        channel.handle?.trim().isNotEmpty == true
                            ? channel.handle!
                            : channel.isMain
                            ? 'Main channel'
                            : 'Brand channel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : active
                          ? Icon(Icons.check_circle_rounded, color: cs.primary)
                          : null,
                      enabled: _switchingPageId == null,
                      onTap: active ? null : () => _select(channel),
                    );
                  },
                );
              },
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
              ),
            ),
          Divider(color: cs.outlineVariant.withValues(alpha: 0.4)),
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: const Icon(Icons.manage_accounts_outlined),
            title: const Text('Manage YouTube account'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.pop(context, _Header._manageAccount),
          ),
        ],
      ),
    );
  }
}

class _ChannelAvatar extends StatelessWidget {
  const _ChannelAvatar({
    required this.name,
    required this.picture,
    required this.radius,
  });

  final String name;
  final String? picture;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final initial = name.trim().isEmpty
        ? '?'
        : String.fromCharCode(name.trim().runes.first).toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: cs.primaryContainer,
      foregroundColor: cs.onPrimaryContainer,
      foregroundImage: picture?.trim().isNotEmpty == true
          ? NetworkImage(picture!)
          : null,
      onForegroundImageError: (_, __) {},
      child: Text(
        initial,
        style: TextStyle(fontSize: radius * 0.85, fontWeight: FontWeight.w700),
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
