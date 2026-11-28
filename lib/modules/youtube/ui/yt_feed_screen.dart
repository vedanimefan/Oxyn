import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/modules/youtube/data/innertube_client.dart';
import 'package:oxyn/modules/youtube/models/yt_models.dart';
import 'package:oxyn/modules/youtube/state/yt_providers.dart';
import 'package:oxyn/modules/youtube/ui/widgets/yt_widgets.dart';

class YtFeedScreen extends ConsumerStatefulWidget {
  const YtFeedScreen({super.key, required this.query, required this.title});

  final String query;
  final String title;

  @override
  ConsumerState<YtFeedScreen> createState() => _YtFeedScreenState();
}

class _YtFeedScreenState extends ConsumerState<YtFeedScreen> {
  final _scrollController = ScrollController();
  final List<YtVideo> _videos = [];
  String? _continuation;
  String? _error;
  bool _loading = true;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >
        _scrollController.position.maxScrollExtent - 600) {
      _loadMore();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref.read(ytClientProvider).search(widget.query);
      if (!mounted) return;
      setState(() {
        _videos
          ..clear()
          ..addAll(page.items.whereType<YtVideo>());
        _continuation = page.continuation;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _continuation == null) return;
    setState(() => _loadingMore = true);
    try {
      final page = await ref
          .read(ytClientProvider)
          .searchContinuation(_continuation!);
      if (!mounted) return;
      setState(() {
        final existing = _videos.map((video) => video.id).toSet();
        _videos.addAll(
          page.items.whereType<YtVideo>().where(
            (video) => existing.add(video.id),
          ),
        );
        _continuation = page.continuation;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: widget.title,
      body: Builder(
        builder: (context) {
          if (_loading) return const YtVideoGridSkeleton();
          if (_error != null && _videos.isEmpty) {
            return YtErrorState(error: YtException(_error!), onRetry: _load);
          }
          if (_videos.isEmpty) {
            return const YtEmptyState(
              icon: Icons.video_library_outlined,
              title: 'No videos found',
            );
          }
          return RefreshIndicator(
            onRefresh: _load,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final columns = (constraints.maxWidth / 330).floor().clamp(
                  2,
                  6,
                );
                final cellWidth =
                    (constraints.maxWidth - 24 - (columns - 1) * 10) / columns;
                return GridView.builder(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 120),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 14,
                    mainAxisExtent: cellWidth * 9 / 16 + 94,
                  ),
                  itemCount: _videos.length + (_loadingMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index >= _videos.length) {
                      return const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    }
                    final video = _videos[index];
                    return YtVideoCard(
                      key: ValueKey(video.id),
                      video: video,
                      width: 1000,
                      onTap: () => context.push('/watch/${video.id}'),
                    );
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}
