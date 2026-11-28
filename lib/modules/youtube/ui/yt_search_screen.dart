import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:oxyn/common/state/theme_prefs_provider.dart';
import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/modules/youtube/data/innertube_client.dart';
import 'package:oxyn/modules/youtube/data/yt_store.dart';
import 'package:oxyn/modules/youtube/models/yt_models.dart';
import 'package:oxyn/modules/youtube/state/yt_providers.dart';
import 'package:oxyn/modules/youtube/ui/widgets/yt_widgets.dart';

class YtSearchScreen extends ConsumerStatefulWidget {
  const YtSearchScreen({super.key});

  @override
  ConsumerState<YtSearchScreen> createState() => _YtSearchScreenState();
}

class _YtSearchScreenState extends ConsumerState<YtSearchScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();

  YtSearchFilter _filter = YtSearchFilter.all;
  List<Object> _items = const [];
  String? _continuation;
  List<String> _suggestions = const [];
  String _submitted = '';
  String? _error;
  bool _loading = false;
  bool _loadingMore = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _focusNode.addListener(() => setState(() {}));
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >
        _scrollController.position.maxScrollExtent - 500) {
      _loadMore();
    }
  }

  void _onChanged() {
    final text = _controller.text.trim();
    _debounce?.cancel();
    if (text.isEmpty) {
      setState(() {
        _suggestions = const [];
        _submitted = '';
        _items = const [];
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 260), () async {
      final suggestions = await ref.read(ytClientProvider).suggestions(text);
      if (!mounted || _controller.text.trim() != text) return;
      setState(() => _suggestions = suggestions);
    });
    setState(() {});
  }

  Future<void> _submit([String? value]) async {
    final query = (value ?? _controller.text).trim();
    if (query.isEmpty) return;
    _controller.text = query;
    _controller.selection = TextSelection.collapsed(offset: query.length);
    _focusNode.unfocus();
    ref.read(ytLibraryProvider.notifier).addSearch(query);
    setState(() {
      _submitted = query;
      _loading = true;
      _error = null;
      _items = const [];
      _continuation = null;
      _suggestions = const [];
    });
    try {
      final page = await ref
          .read(ytClientProvider)
          .search(query, filter: _filter);
      if (!mounted) return;
      setState(() {
        _items = page.items;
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
        final existing = <String>{};
        for (final item in _items) {
          if (item is YtVideo) existing.add('v${item.id}');
          if (item is YtChannel) existing.add('c${item.id}');
          if (item is YtPlaylist) existing.add('p${item.id}');
        }
        final merged = [..._items];
        for (final item in page.items) {
          final key = item is YtVideo
              ? 'v${item.id}'
              : item is YtChannel
              ? 'c${item.id}'
              : item is YtPlaylist
              ? 'p${item.id}'
              : null;
          if (key != null && existing.add(key)) merged.add(item);
        }
        _items = merged;
        _continuation = page.continuation;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _setFilter(YtSearchFilter filter) {
    setState(() => _filter = filter);
    if (_submitted.isNotEmpty) _submit(_submitted);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final roundness = ref.watch(
      themePrefsProvider.select((p) => p.uiRoundness),
    );
    final history = ref.watch(ytLibraryProvider.select((s) => s.searchHistory));
    final showSuggestions =
        _focusNode.hasFocus &&
        _controller.text.trim().isNotEmpty &&
        _suggestions.isNotEmpty;

    return AppScaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(roundness * 1.6),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        Icon(
                          Icons.search_rounded,
                          size: 21,
                          color: cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            textInputAction: TextInputAction.search,
                            onSubmitted: _submit,
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              isCollapsed: true,
                              hintText: 'Search YouTube',
                              hintStyle: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        if (_controller.text.isNotEmpty)
                          IconButton(
                            onPressed: () {
                              _controller.clear();
                              setState(() {
                                _items = const [];
                                _submitted = '';
                                _suggestions = const [];
                                _error = null;
                              });
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          )
                        else
                          const SizedBox(width: 8),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _submit,
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ],
            ),
          ),
          if (_submitted.isNotEmpty)
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  _filterPill('All', YtSearchFilter.all),
                  _filterPill('Videos', YtSearchFilter.videos),
                  _filterPill('Shorts', YtSearchFilter.shorts),
                  _filterPill('Channels', YtSearchFilter.channels),
                  _filterPill('Playlists', YtSearchFilter.playlists),
                ],
              ),
            ),
          Expanded(
            child: showSuggestions
                ? _SuggestionsList(
                    suggestions: _suggestions,
                    onTap: (value) => _submit(value),
                  )
                : _buildBody(history),
          ),
        ],
      ),
    );
  }

  Widget _filterPill(String label, YtSearchFilter filter) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: _filter == filter,
        showCheckmark: false,
        onSelected: (_) => _setFilter(filter),
      ),
    );
  }

  Widget _buildBody(List<String> history) {
    if (_loading) return const YtVideoGridSkeleton(count: 6);
    if (_error != null) {
      return YtErrorState(
        error: YtException(_error!),
        onRetry: () => _submit(_submitted),
      );
    }
    if (_submitted.isEmpty) {
      return _SearchLanding(history: history);
    }
    if (_items.isEmpty) {
      return const YtEmptyState(
        icon: Icons.search_off_rounded,
        title: 'No results',
        message: 'Try a different search or filter.',
      );
    }
    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.only(bottom: 120, top: 4),
      itemCount: _items.length + (_loadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= _items.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final item = _items[index];
        if (item is YtVideo) {
          return YtVideoTile(
            key: ValueKey('v-${item.id}'),
            video: item,
            onTap: () => context.push('/watch/${item.id}'),
          );
        }
        if (item is YtChannel) {
          return YtChannelTile(
            key: ValueKey('c-${item.id}'),
            channel: item,
            onTap: () => context.push('/channel/${item.id}'),
          );
        }
        if (item is YtPlaylist) {
          return YtPlaylistTile(
            key: ValueKey('p-${item.id}'),
            playlist: item,
            onTap: () => context.push('/playlist/${item.id}'),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}

class _SuggestionsList extends StatelessWidget {
  const _SuggestionsList({required this.suggestions, required this.onTap});

  final List<String> suggestions;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 120),
      itemCount: suggestions.length,
      itemBuilder: (context, index) {
        final value = suggestions[index];
        return ListTile(
          dense: true,
          leading: Icon(Icons.search_rounded, color: cs.onSurfaceVariant),
          title: Text(value),
          trailing: Icon(
            Icons.north_west_rounded,
            size: 16,
            color: cs.onSurfaceVariant,
          ),
          onTap: () => onTap(value),
        );
      },
    );
  }
}

class _SearchLanding extends ConsumerWidget {
  const _SearchLanding({required this.history});

  final List<String> history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final topics = ref.watch(ytTopicSearchesProvider);
    if (history.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          Text(
            'Explore',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: topics
                .map(
                  (topic) => ActionChip(
                    avatar: const Icon(Icons.tag_rounded, size: 15),
                    label: Text(topic.title),
                    onPressed: () => context.push(
                      Uri(
                        path: '/feed',
                        queryParameters: {
                          'query': topic.query,
                          'title': topic.title,
                        },
                      ).toString(),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 30),
          YtEmptyState(
            icon: Icons.play_circle_outline_rounded,
            title: 'Search Oxyn',
            message:
                'Find videos, Shorts, channels and playlists from YouTube.',
            action: FilledButton.tonalIcon(
              onPressed: () => context.go('/home'),
              icon: const Icon(Icons.home_outlined),
              label: const Text('Back to home'),
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 120),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Recent searches',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () =>
                  ref.read(ytLibraryProvider.notifier).clearSearchHistory(),
              child: const Text('Clear'),
            ),
          ],
        ),
        ...history.map(
          (query) => ListTile(
            dense: true,
            leading: const Icon(Icons.history_rounded, size: 20),
            title: Text(query),
            trailing: IconButton(
              icon: const Icon(Icons.close_rounded, size: 16),
              onPressed: () =>
                  ref.read(ytLibraryProvider.notifier).removeSearch(query),
            ),
            onTap: () {
              final state = context
                  .findAncestorStateOfType<_YtSearchScreenState>();
              state?._submit(query);
            },
          ),
        ),
      ],
    );
  }
}
