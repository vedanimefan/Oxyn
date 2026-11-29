import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:oxyn/common/state/storage_provider.dart';
import '../models/yt_models.dart';

class YtHistoryEntry {
  const YtHistoryEntry({
    required this.video,
    required this.updatedAt,
    this.positionMs = 0,
    this.durationMs = 0,
  });

  final YtVideo video;
  final DateTime updatedAt;
  final int positionMs;
  final int durationMs;

  double get progress =>
      durationMs <= 0 ? 0 : (positionMs / durationMs).clamp(0.0, 1.0);

  Map<String, dynamic> toJson() => {
    'video': video.toJson(),
    'updatedAt': updatedAt.millisecondsSinceEpoch,
    'positionMs': positionMs,
    'durationMs': durationMs,
  };

  factory YtHistoryEntry.fromJson(Map<String, dynamic> json) => YtHistoryEntry(
    video: YtVideo.fromJson((json['video'] as Map).cast<String, dynamic>()),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(
      (json['updatedAt'] as num?)?.toInt() ?? 0,
    ),
    positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
    durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
  );
}

class YtLocalPlaylist {
  const YtLocalPlaylist({
    required this.id,
    required this.name,
    this.videos = const [],
  });

  final String id;
  final String name;
  final List<YtVideo> videos;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'videos': videos.map((video) => video.toJson()).toList(),
  };

  factory YtLocalPlaylist.fromJson(Map<String, dynamic> json) =>
      YtLocalPlaylist(
        id: json['id'] as String,
        name: json['name'] as String? ?? 'Playlist',
        videos: ((json['videos'] as List?) ?? const [])
            .whereType<Map>()
            .map((item) => YtVideo.fromJson(item.cast<String, dynamic>()))
            .toList(),
      );

  YtLocalPlaylist copyWith({String? name, List<YtVideo>? videos}) =>
      YtLocalPlaylist(
        id: id,
        name: name ?? this.name,
        videos: videos ?? this.videos,
      );
}

class YtLibraryState {
  const YtLibraryState({
    this.history = const [],
    this.watchLater = const [],
    this.liked = const [],
    this.subscriptions = const [],
    this.playlists = const [],
    this.searchHistory = const [],
  });

  final List<YtHistoryEntry> history;
  final List<YtVideo> watchLater;
  final List<YtVideo> liked;
  final List<YtChannel> subscriptions;
  final List<YtLocalPlaylist> playlists;
  final List<String> searchHistory;

  bool isSubscribed(String channelId) =>
      subscriptions.any((channel) => channel.id == channelId);

  bool isSaved(String videoId) =>
      watchLater.any((video) => video.id == videoId);

  bool isLiked(String videoId) => liked.any((video) => video.id == videoId);

  YtHistoryEntry? historyFor(String videoId) {
    for (final entry in history) {
      if (entry.video.id == videoId) return entry;
    }
    return null;
  }

  YtLibraryState copyWith({
    List<YtHistoryEntry>? history,
    List<YtVideo>? watchLater,
    List<YtVideo>? liked,
    List<YtChannel>? subscriptions,
    List<YtLocalPlaylist>? playlists,
    List<String>? searchHistory,
  }) {
    return YtLibraryState(
      history: history ?? this.history,
      watchLater: watchLater ?? this.watchLater,
      liked: liked ?? this.liked,
      subscriptions: subscriptions ?? this.subscriptions,
      playlists: playlists ?? this.playlists,
      searchHistory: searchHistory ?? this.searchHistory,
    );
  }
}

class YtLibraryNotifier extends Notifier<YtLibraryState> {
  static const _historyKey = 'oxyn_youtube_history';
  static const _watchLaterKey = 'oxyn_youtube_watch_later';
  static const _likedKey = 'oxyn_youtube_liked';
  static const _subscriptionsKey = 'oxyn_youtube_subscriptions';
  static const _playlistsKey = 'oxyn_youtube_playlists';
  static const _searchHistoryKey = 'oxyn_youtube_search_history';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  YtLibraryState build() {
    return YtLibraryState(
      history: _readHistory(),
      watchLater: _readVideos(_watchLaterKey),
      liked: _readVideos(_likedKey),
      subscriptions: _readChannels(),
      playlists: _readPlaylists(),
      searchHistory: _prefs.getStringList(_searchHistoryKey) ?? const [],
    );
  }

  List<YtHistoryEntry> _readHistory() {
    final raw = _prefs.getString(_historyKey);
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => YtHistoryEntry.fromJson(item.cast<String, dynamic>()))
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    } catch (_) {
      return const [];
    }
  }

  List<YtVideo> _readVideos(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => YtVideo.fromJson(item.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  List<YtChannel> _readChannels() {
    final raw = _prefs.getString(_subscriptionsKey);
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => YtChannel.fromJson(item.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  List<YtLocalPlaylist> _readPlaylists() {
    final raw = _prefs.getString(_playlistsKey);
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => YtLocalPlaylist.fromJson(item.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void _saveHistory() {
    _prefs.setString(
      _historyKey,
      jsonEncode(state.history.map((entry) => entry.toJson()).toList()),
    );
  }

  void _saveVideos(String key, List<YtVideo> videos) {
    _prefs.setString(
      key,
      jsonEncode(videos.map((video) => video.toJson()).toList()),
    );
  }

  void _saveSubscriptions() {
    _prefs.setString(
      _subscriptionsKey,
      jsonEncode(
        state.subscriptions.map((channel) => channel.toJson()).toList(),
      ),
    );
  }

  void _savePlaylists() {
    _prefs.setString(
      _playlistsKey,
      jsonEncode(state.playlists.map((playlist) => playlist.toJson()).toList()),
    );
  }

  void recordWatch(YtVideo video, {int positionMs = 0, int durationMs = 0}) {
    final entry = YtHistoryEntry(
      video: video,
      updatedAt: DateTime.now(),
      positionMs: positionMs,
      durationMs: durationMs,
    );
    final history = [
      entry,
      ...state.history.where((item) => item.video.id != video.id),
    ].take(500).toList();
    state = state.copyWith(history: history);
    _saveHistory();
  }

  void updatePosition(String videoId, int positionMs, int durationMs) {
    final index = state.history.indexWhere(
      (entry) => entry.video.id == videoId,
    );
    if (index < 0) return;
    final existing = state.history[index];
    final updated = YtHistoryEntry(
      video: existing.video,
      updatedAt: DateTime.now(),
      positionMs: positionMs,
      durationMs: durationMs,
    );
    final history = [...state.history];
    history[index] = updated;
    history.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    state = state.copyWith(history: history);
    _saveHistory();
  }

  void removeHistory(String videoId) {
    state = state.copyWith(
      history: state.history
          .where((entry) => entry.video.id != videoId)
          .toList(),
    );
    _saveHistory();
  }

  void clearHistory() {
    state = state.copyWith(history: const []);
    _saveHistory();
  }

  void toggleWatchLater(YtVideo video) {
    final exists = state.watchLater.any((item) => item.id == video.id);
    final videos = exists
        ? state.watchLater.where((item) => item.id != video.id).toList()
        : [video, ...state.watchLater];
    state = state.copyWith(watchLater: videos);
    _saveVideos(_watchLaterKey, videos);
  }

  void toggleLiked(YtVideo video) {
    final exists = state.liked.any((item) => item.id == video.id);
    final videos = exists
        ? state.liked.where((item) => item.id != video.id).toList()
        : [video, ...state.liked];
    state = state.copyWith(liked: videos);
    _saveVideos(_likedKey, videos);
  }

  /// Adds videos imported from YouTube without dropping local saves.
  void mergeLiked(List<YtVideo> videos) {
    final merged = <String, YtVideo>{
      for (final video in state.liked) video.id: video,
      for (final video in videos) video.id: video,
    }.values.toList();
    state = state.copyWith(liked: merged);
    _saveVideos(_likedKey, merged);
  }

  void mergeWatchLater(List<YtVideo> videos) {
    final merged = <String, YtVideo>{
      for (final video in state.watchLater) video.id: video,
      for (final video in videos) video.id: video,
    }.values.toList();
    state = state.copyWith(watchLater: merged);
    _saveVideos(_watchLaterKey, merged);
  }

  /// Adds channels synced from the signed-in Google account without dropping
  /// channels the user follows locally.
  void mergeSubscriptions(List<YtChannel> channels) {
    final merged = <String, YtChannel>{
      for (final channel in state.subscriptions) channel.id: channel,
      for (final channel in channels) channel.id: channel,
    }.values.toList();
    state = state.copyWith(subscriptions: merged);
    _saveSubscriptions();
  }

  void toggleSubscription(YtChannel channel) {
    final exists = state.isSubscribed(channel.id);
    final channels = exists
        ? state.subscriptions.where((item) => item.id != channel.id).toList()
        : [channel, ...state.subscriptions];
    state = state.copyWith(subscriptions: channels);
    _saveSubscriptions();
  }

  void addSearch(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final entries = [
      trimmed,
      ...state.searchHistory.where(
        (item) => item.toLowerCase() != trimmed.toLowerCase(),
      ),
    ].take(20).toList();
    state = state.copyWith(searchHistory: entries);
    _prefs.setStringList(_searchHistoryKey, entries);
  }

  void removeSearch(String query) {
    final entries = state.searchHistory.where((item) => item != query).toList();
    state = state.copyWith(searchHistory: entries);
    _prefs.setStringList(_searchHistoryKey, entries);
  }

  void clearSearchHistory() {
    state = state.copyWith(searchHistory: const []);
    _prefs.remove(_searchHistoryKey);
  }

  YtLocalPlaylist createPlaylist(String name, {YtVideo? video}) {
    final playlist = YtLocalPlaylist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim().isEmpty ? 'New playlist' : name.trim(),
      videos: video == null ? const [] : [video],
    );
    state = state.copyWith(playlists: [playlist, ...state.playlists]);
    _savePlaylists();
    return playlist;
  }

  void addToPlaylist(String playlistId, YtVideo video) {
    final playlists = state.playlists.map((playlist) {
      if (playlist.id != playlistId) return playlist;
      if (playlist.videos.any((item) => item.id == video.id)) return playlist;
      return playlist.copyWith(videos: [...playlist.videos, video]);
    }).toList();
    state = state.copyWith(playlists: playlists);
    _savePlaylists();
  }

  void removeFromPlaylist(String playlistId, String videoId) {
    final playlists = state.playlists.map((playlist) {
      if (playlist.id != playlistId) return playlist;
      return playlist.copyWith(
        videos: playlist.videos.where((item) => item.id != videoId).toList(),
      );
    }).toList();
    state = state.copyWith(playlists: playlists);
    _savePlaylists();
  }

  void renamePlaylist(String playlistId, String name) {
    if (name.trim().isEmpty) return;
    final playlists = state.playlists
        .map(
          (playlist) => playlist.id == playlistId
              ? playlist.copyWith(name: name.trim())
              : playlist,
        )
        .toList();
    state = state.copyWith(playlists: playlists);
    _savePlaylists();
  }

  void deletePlaylist(String playlistId) {
    state = state.copyWith(
      playlists: state.playlists
          .where((item) => item.id != playlistId)
          .toList(),
    );
    _savePlaylists();
  }

  Map<String, dynamic> exportData() => {
    'app': 'Oxyn',
    'version': 1,
    'exportedAt': DateTime.now().toIso8601String(),
    'history': state.history.map((entry) => entry.toJson()).toList(),
    'watchLater': state.watchLater.map((video) => video.toJson()).toList(),
    'liked': state.liked.map((video) => video.toJson()).toList(),
    'subscriptions': state.subscriptions
        .map((channel) => channel.toJson())
        .toList(),
    'playlists': state.playlists.map((playlist) => playlist.toJson()).toList(),
    'searchHistory': state.searchHistory,
  };

  Future<void> importData(Map<String, dynamic> data) async {
    if ((data['app'] as String?) != 'Oxyn') {
      throw const FormatException('This file was not exported by Oxyn.');
    }
    final history = ((data['history'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => YtHistoryEntry.fromJson(item.cast<String, dynamic>()))
        .toList();
    final watchLater = ((data['watchLater'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => YtVideo.fromJson(item.cast<String, dynamic>()))
        .toList();
    final liked = ((data['liked'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => YtVideo.fromJson(item.cast<String, dynamic>()))
        .toList();
    final subscriptions = ((data['subscriptions'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => YtChannel.fromJson(item.cast<String, dynamic>()))
        .toList();
    final playlists = ((data['playlists'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => YtLocalPlaylist.fromJson(item.cast<String, dynamic>()))
        .toList();
    state = YtLibraryState(
      history: history,
      watchLater: watchLater,
      liked: liked,
      subscriptions: subscriptions,
      playlists: playlists,
      searchHistory: ((data['searchHistory'] as List?) ?? const [])
          .whereType<String>()
          .toList(),
    );
    _saveHistory();
    _saveVideos(_watchLaterKey, watchLater);
    _saveVideos(_likedKey, liked);
    _saveSubscriptions();
    _savePlaylists();
    _prefs.setStringList(_searchHistoryKey, state.searchHistory);
  }
}

final ytLibraryProvider = NotifierProvider<YtLibraryNotifier, YtLibraryState>(
  YtLibraryNotifier.new,
);

class YtPrefs {
  const YtPrefs({
    this.qualityHeight = 0,
    this.sponsorBlock = true,
    this.sponsorCategories = const {
      'sponsor',
      'selfpromo',
      'interaction',
      'intro',
      'outro',
      'preview',
      'music_offtopic',
      'filler',
    },
    this.deArrow = false,
    this.returnDislikes = true,
    this.autoplayNext = true,
    this.resumePlayback = true,
    this.region = 'US',
    this.language = 'en',
    this.shortsAutoplay = true,
    this.showComments = true,
    this.discordPresence = true,
    this.captionLanguage = '',
    this.downloadHeight = 0,
  });

  final int qualityHeight;
  final bool sponsorBlock;
  final Set<String> sponsorCategories;
  final bool deArrow;
  final bool returnDislikes;
  final bool autoplayNext;
  final bool resumePlayback;
  final String region;
  final String language;
  final bool shortsAutoplay;
  final bool showComments;
  final bool discordPresence;

  /// Empty keeps captions off. Otherwise Oxyn enables this caption language
  /// automatically on the next video when it is available.
  final String captionLanguage;

  /// Zero means automatic. 360 uses the single muxed file; larger values
  /// download adaptive video and audio for offline HD.
  final int downloadHeight;

  YtPrefs copyWith({
    int? qualityHeight,
    bool? sponsorBlock,
    Set<String>? sponsorCategories,
    bool? deArrow,
    bool? returnDislikes,
    bool? autoplayNext,
    bool? resumePlayback,
    String? region,
    String? language,
    bool? shortsAutoplay,
    bool? showComments,
    bool? discordPresence,
    String? captionLanguage,
    int? downloadHeight,
  }) {
    return YtPrefs(
      qualityHeight: qualityHeight ?? this.qualityHeight,
      sponsorBlock: sponsorBlock ?? this.sponsorBlock,
      sponsorCategories: sponsorCategories ?? this.sponsorCategories,
      deArrow: deArrow ?? this.deArrow,
      returnDislikes: returnDislikes ?? this.returnDislikes,
      autoplayNext: autoplayNext ?? this.autoplayNext,
      resumePlayback: resumePlayback ?? this.resumePlayback,
      region: region ?? this.region,
      language: language ?? this.language,
      shortsAutoplay: shortsAutoplay ?? this.shortsAutoplay,
      showComments: showComments ?? this.showComments,
      discordPresence: discordPresence ?? this.discordPresence,
      captionLanguage: captionLanguage ?? this.captionLanguage,
      downloadHeight: downloadHeight ?? this.downloadHeight,
    );
  }
}

class YtPrefsNotifier extends Notifier<YtPrefs> {
  static const _key = 'oxyn_youtube_prefs';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  YtPrefs build() {
    final raw = _prefs.getString(_key);
    if (raw == null) return const YtPrefs();
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return const YtPrefs();
      return YtPrefs(
        qualityHeight: (json['qualityHeight'] as num?)?.toInt() ?? 0,
        sponsorBlock: json['sponsorBlock'] != false,
        sponsorCategories: ((json['sponsorCategories'] as List?) ?? const [])
            .whereType<String>()
            .toSet(),
        deArrow: json['deArrow'] == true,
        returnDislikes: json['returnDislikes'] != false,
        autoplayNext: json['autoplayNext'] != false,
        resumePlayback: json['resumePlayback'] != false,
        region: json['region'] as String? ?? 'US',
        language: json['language'] as String? ?? 'en',
        shortsAutoplay: json['shortsAutoplay'] != false,
        showComments: json['showComments'] != false,
        discordPresence: json['discordPresence'] != false,
        captionLanguage: json['captionLanguage'] as String? ?? '',
        downloadHeight: (json['downloadHeight'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return const YtPrefs();
    }
  }

  void _update(YtPrefs prefs) {
    state = prefs;
    _prefs.setString(
      _key,
      jsonEncode({
        'qualityHeight': prefs.qualityHeight,
        'sponsorBlock': prefs.sponsorBlock,
        'sponsorCategories': prefs.sponsorCategories.toList(),
        'deArrow': prefs.deArrow,
        'returnDislikes': prefs.returnDislikes,
        'autoplayNext': prefs.autoplayNext,
        'resumePlayback': prefs.resumePlayback,
        'region': prefs.region,
        'language': prefs.language,
        'shortsAutoplay': prefs.shortsAutoplay,
        'showComments': prefs.showComments,
        'discordPresence': prefs.discordPresence,
        'captionLanguage': prefs.captionLanguage,
        'downloadHeight': prefs.downloadHeight,
      }),
    );
  }

  void setQualityHeight(int height) =>
      _update(state.copyWith(qualityHeight: height));

  void toggleSponsorBlock() =>
      _update(state.copyWith(sponsorBlock: !state.sponsorBlock));

  void setSponsorCategory(String category, bool enabled) {
    final categories = {...state.sponsorCategories};
    if (enabled) {
      categories.add(category);
    } else {
      categories.remove(category);
    }
    _update(state.copyWith(sponsorCategories: categories));
  }

  void toggleDeArrow() => _update(state.copyWith(deArrow: !state.deArrow));

  void toggleReturnDislikes() =>
      _update(state.copyWith(returnDislikes: !state.returnDislikes));

  void toggleAutoplayNext() =>
      _update(state.copyWith(autoplayNext: !state.autoplayNext));

  void toggleResumePlayback() =>
      _update(state.copyWith(resumePlayback: !state.resumePlayback));

  void setRegion(String region) => _update(state.copyWith(region: region));

  void setLanguage(String language) =>
      _update(state.copyWith(language: language));

  void toggleShortsAutoplay() =>
      _update(state.copyWith(shortsAutoplay: !state.shortsAutoplay));

  void toggleShowComments() =>
      _update(state.copyWith(showComments: !state.showComments));

  void toggleDiscordPresence() =>
      _update(state.copyWith(discordPresence: !state.discordPresence));

  void setCaptionLanguage(String language) =>
      _update(state.copyWith(captionLanguage: language));

  void setDownloadHeight(int height) =>
      _update(state.copyWith(downloadHeight: height));
}

final ytPrefsProvider = NotifierProvider<YtPrefsNotifier, YtPrefs>(
  YtPrefsNotifier.new,
);
