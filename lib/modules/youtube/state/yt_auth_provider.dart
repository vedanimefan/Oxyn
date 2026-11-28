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
}

final ytAuthProvider = AsyncNotifierProvider<YtAuthNotifier, YtAccount?>(
  YtAuthNotifier.new,
);
