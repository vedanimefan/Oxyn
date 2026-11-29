import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/innertube_client.dart';
import '../data/yt_auth.dart';
import '../data/yt_store.dart';
import '../models/yt_models.dart';

final ytAuthServiceProvider = Provider<YtAuthService>((ref) {
  final service = YtAuthService();
  ref.onDispose(service.dispose);
  return service;
});

class YtAuthNotifier extends AsyncNotifier<YtAccount?> {
  YtAuthService get _service => ref.read(ytAuthServiceProvider);

  @override
  Future<YtAccount?> build() => _service.loadAccount();

  /// Completes sign-in from the WebView's YouTube cookie jar or a pasted
  /// Cookie header, verifies it with YouTube, then syncs subscriptions.
  Future<YtAccount> signInWithCookies(String cookies) async {
    state = const AsyncLoading();
    try {
      final account = await _service.signInWithCookies(cookies);
      state = AsyncData(account);
      // Do not keep the sign-in sheet waiting on a guide request. The home
      // feed refreshes immediately and subscriptions land moments later.
      unawaited(_syncAfterSignIn());
      return account;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<void> _syncAfterSignIn() async {
    try {
      await _syncSubscriptions();
    } catch (_) {
      // Sign-in succeeded; subscription sync can be retried from settings.
    }
  }

  Future<void> refresh() async {
    state = AsyncData(await _service.loadAccount());
  }

  Future<void> signOut() async {
    await _service.signOut();
    state = const AsyncData(null);
  }

  Future<int> syncSubscriptions() async {
    final channels = await _syncSubscriptions();
    return channels.length;
  }

  /// Imports subscriptions, liked videos and Watch Later from YouTube. These
  /// are read-only pulls; Oxyn never changes the account's library.
  Future<({int subscriptions, int liked, int watchLater})> syncYouTube() async {
    final subscriptions = await _syncSubscriptions();
    final client = InnerTubeClient(authHeaders: _service.sessionHeaders);
    var liked = 0;
    var watchLater = 0;
    try {
      try {
        final videos = await _playlistVideos(client, 'LL');
        ref.read(ytLibraryProvider.notifier).mergeLiked(videos);
        liked = videos.length;
      } catch (_) {
        // A private or empty liked playlist should not fail the whole sync.
      }
      try {
        final videos = await _playlistVideos(client, 'WL');
        ref.read(ytLibraryProvider.notifier).mergeWatchLater(videos);
        watchLater = videos.length;
      } catch (_) {
        // Watch Later can be unavailable for some accounts.
      }
    } finally {
      client.dispose();
    }
    return (
      subscriptions: subscriptions.length,
      liked: liked,
      watchLater: watchLater,
    );
  }

  Future<List<YtAccountChannel>> accountChannels() async {
    final account = state.value;
    if (account == null) return const [];
    return _service.accountChannels(account);
  }

  /// Selects a brand channel (or the main channel) for all future requests.
  Future<void> switchChannel(YtAccountChannel channel) async {
    final account = state.value;
    if (account == null) {
      throw YtAuthException('Sign in with your YouTube account first.');
    }
    final next = await _service.setActiveChannel(account, channel);
    state = AsyncData(next);
    unawaited(_syncAfterSignIn());
  }

  Future<List<YtChannel>> _syncSubscriptions() async {
    final client = InnerTubeClient(authHeaders: _service.sessionHeaders);
    try {
      final channels = await client.subscriptions();
      ref.read(ytLibraryProvider.notifier).mergeSubscriptions(channels);
      return channels;
    } finally {
      client.dispose();
    }
  }

  Future<List<YtVideo>> _playlistVideos(
    InnerTubeClient client,
    String playlistId,
  ) async {
    final videos = <YtVideo>[];
    final seen = <String>{};
    String? continuation;
    var pages = 0;
    do {
      final page = await client.playlist(
        playlistId,
        continuation: continuation,
      );
      for (final video in page.videos) {
        if (seen.add(video.id)) videos.add(video);
      }
      continuation = page.continuation;
      pages++;
    } while (continuation != null && pages < 10);
    return videos;
  }
}

final ytAuthProvider = AsyncNotifierProvider<YtAuthNotifier, YtAccount?>(
  YtAuthNotifier.new,
);
