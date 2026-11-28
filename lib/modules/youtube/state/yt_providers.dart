import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/innertube_client.dart';
import '../data/yt_adaptive.dart';
import '../data/yt_google.dart';
import '../data/yt_store.dart';
import '../models/yt_models.dart';
import 'yt_auth_provider.dart';

final ytClientProvider = Provider<InnerTubeClient>((ref) {
  final prefs = ref.watch(ytPrefsProvider);
  final account = ref.watch(ytAuthProvider).value;
  final auth = ref.watch(ytAuthServiceProvider);
  final client = InnerTubeClient(
    region: prefs.region,
    language: prefs.language,
    accessToken: account == null ? null : auth.accessToken,
  );
  ref.onDispose(client.dispose);
  return client;
});

final ytAdaptiveStreamsProvider = FutureProvider.autoDispose
    .family<YtAdaptiveStreams, String>((ref, videoId) {
      return ref.watch(ytAdaptiveExtractorProvider).load(videoId);
    });

class YtWatchBundle {
  const YtWatchBundle({
    required this.page,
    required this.playback,
    this.segments = const [],
    this.deArrowTitle,
    this.deArrowThumbnail,
    this.likes,
    this.dislikes,
  });

  final YtWatchPage page;
  final YtPlaybackData playback;
  final List<YtSponsorSegment> segments;
  final String? deArrowTitle;
  final String? deArrowThumbnail;
  final int? likes;
  final int? dislikes;

  YtVideo get video {
    final base = page.video;
    if (deArrowTitle == null && deArrowThumbnail == null) return base;
    return base.copyWith(title: deArrowTitle, thumbnail: deArrowThumbnail);
  }
}

final ytWatchProvider = FutureProvider.autoDispose
    .family<YtWatchBundle, String>((ref, videoId) async {
      final client = ref.watch(ytClientProvider);
      final prefs = ref.watch(ytPrefsProvider);

      final watchFuture = client.watch(videoId);
      final segmentsFuture = prefs.sponsorBlock
          ? client.sponsorSegments(videoId)
          : Future.value(const <YtSponsorSegment>[]);
      final deArrowFuture = prefs.deArrow
          ? client.deArrow(videoId)
          : Future.value((title: null as String?, thumbnail: null as String?));
      final rydFuture = prefs.returnDislikes
          ? client.ryd(videoId)
          : Future.value((likes: null as int?, dislikes: null as int?));

      final results = await Future.wait<Object?>([
        watchFuture,
        segmentsFuture,
        deArrowFuture,
        rydFuture,
      ]);
      final watch = results[0] as YtWatchPage;
      final segments = results[1] as List<YtSponsorSegment>;
      final deArrow = results[2] as ({String? title, String? thumbnail});
      final ryd = results[3] as ({int? likes, int? dislikes});

      return YtWatchBundle(
        page: watch,
        playback: watch.playback!,
        segments: segments,
        deArrowTitle: deArrow.title,
        deArrowThumbnail: deArrow.thumbnail,
        likes: ryd.likes,
        dislikes: ryd.dislikes,
      );
    });

final ytSearchProvider = FutureProvider.autoDispose
    .family<YtSearchPage, YtSearchRequest>((ref, request) {
      return ref
          .watch(ytClientProvider)
          .search(request.query, filter: request.filter);
    });

final ytChannelProvider = FutureProvider.autoDispose
    .family<YtChannelPage, String>((ref, channelId) {
      return ref.watch(ytClientProvider).channel(channelId);
    });

final ytShortsProvider = FutureProvider.autoDispose<List<YtVideo>>((ref) {
  return ref.watch(ytClientProvider).shorts();
});

final ytPlaylistProvider = FutureProvider.autoDispose
    .family<YtPlaylistPage, String>((ref, id) {
      return ref.watch(ytClientProvider).playlist(id);
    });

final ytCommentsProvider = FutureProvider.autoDispose
    .family<YtCommentsPage, String>((ref, videoId) {
      return ref.watch(ytClientProvider).comments(videoId);
    });

const _ytTopics = <({String title, String query})>[
  (title: 'Music', query: 'music'),
  (title: 'Gaming', query: 'gaming'),
  (title: 'Movies & trailers', query: 'movie trailer'),
  (title: 'Technology', query: 'technology'),
  (title: 'News', query: 'news'),
  (title: 'Podcasts', query: 'podcast'),
  (title: 'Comedy', query: 'comedy'),
  (title: 'Sports', query: 'sports highlights'),
  (title: 'Learning', query: 'documentary'),
  (title: 'Live now', query: 'live'),
];

final ytTopicSearchesProvider = Provider<List<({String title, String query})>>(
  (ref) => _ytTopics,
);

class YtHomeData {
  const YtHomeData({this.continueWatching = const [], this.rows = const []});

  final List<YtHistoryEntry> continueWatching;
  final List<YtHomeRow> rows;
}

final ytHomeProvider = FutureProvider.autoDispose<YtHomeData>((ref) async {
  final client = ref.watch(ytClientProvider);
  final library = ref.watch(ytLibraryProvider);
  final topics = ref.watch(ytTopicSearchesProvider);
  final account = ref.watch(ytAuthProvider).value;
  final authService = ref.watch(ytAuthServiceProvider);

  final continueWatching = library.history
      .where((entry) => entry.progress > 0.02 && entry.progress < 0.95)
      .take(12)
      .toList();

  if (account != null) {
    final personalizedRows = <YtHomeRow>[];
    try {
      personalizedRows.addAll(await client.personalizedHome());
    } catch (_) {
      // Fall through to the Data API activity feed.
    }
    try {
      final google = YtGoogleClient(accessToken: authService.accessToken);
      final activity = await google.homeVideos();
      if (activity.isNotEmpty) {
        personalizedRows.add(
          YtHomeRow(title: 'From your subscriptions', videos: activity),
        );
      }
    } catch (_) {
      // Keep whatever InnerTube returned.
    }
    if (personalizedRows.isNotEmpty) {
      return YtHomeData(
        continueWatching: continueWatching,
        rows: personalizedRows,
      );
    }
  }

  final rows = <YtHomeRow>[];
  final futures = <Future<YtHomeRow>>[];

  if (library.history.isNotEmpty) {
    final seed = library.history.first.video;
    futures.add(
      client
          .search(seed.title)
          .then(
            (page) => YtHomeRow(
              title: 'Because you watched ${seed.title}',
              videos: page.items
                  .whereType<YtVideo>()
                  .where((video) => video.id != seed.id)
                  .take(12)
                  .toList(),
            ),
          )
          .catchError((_) => const YtHomeRow(title: 'Recommended')),
    );
  }

  for (final topic in topics) {
    futures.add(
      client
          .search(topic.query)
          .then((page) {
            final videos = page.items.whereType<YtVideo>().take(12).toList();
            return YtHomeRow(
              title: topic.title,
              videos: videos,
              query: topic.query,
            );
          })
          .catchError((_) => YtHomeRow(title: topic.title, query: topic.query)),
    );
  }

  final searched = await Future.wait(futures);
  for (final row in searched) {
    if (row.videos.isNotEmpty) rows.add(row);
  }

  return YtHomeData(continueWatching: continueWatching, rows: rows);
});

final ytShortsFeedProvider = FutureProvider.autoDispose<List<YtVideo>>((ref) {
  return ref.watch(ytClientProvider).shorts(query: 'shorts');
});
