import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/yt_auth.dart';
import '../data/yt_google.dart';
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

  bool get configured => _service.configured;

  Future<YtDeviceCode> beginDeviceSignIn() => _service.begin();

  Future<YtAccount> completeDeviceSignIn(YtDeviceCode code) async {
    state = const AsyncLoading();
    try {
      final account = await _service.poll(code);
      state = AsyncData(account);
      try {
        await _syncSubscriptions();
      } catch (_) {
        // Sign-in succeeded; subscription sync can be retried from settings.
      }
      return account;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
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
    final google = YtGoogleClient(accessToken: _service.accessToken);
    final channels = await google.subscriptions();
    ref.read(ytLibraryProvider.notifier).mergeSubscriptions(channels);
    return channels;
  }
}

final ytAuthProvider = AsyncNotifierProvider<YtAuthNotifier, YtAccount?>(
  YtAuthNotifier.new,
);
