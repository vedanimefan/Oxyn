import 'package:flutter/foundation.dart';

String? ytText(dynamic node) {
  if (node == null) return null;
  if (node is String) return node;
  if (node is Map) {
    if (node['simpleText'] is String) return node['simpleText'] as String;
    if (node['content'] is String) return node['content'] as String;
    if (node['dynamicTextViewModel'] is Map) {
      return ytText((node['dynamicTextViewModel'] as Map)['text']);
    }
    if (node['text'] is Map) return ytText(node['text']);
    final runs = node['runs'];
    if (runs is List) {
      final text = runs
          .map((run) => run is Map ? (run['text'] ?? '') : '')
          .join();
      return text.isEmpty ? null : text;
    }
    if (node['text'] is String) return node['text'] as String;
  }
  return null;
}

String? ytBestThumbnail(dynamic thumbnail) {
  if (thumbnail is! Map) return null;
  final sources = thumbnail['thumbnails'] ?? thumbnail['sources'];
  if (sources is! List || sources.isEmpty) return null;
  Map? best;
  var bestWidth = -1;
  for (final source in sources) {
    if (source is! Map) continue;
    final url = source['url'];
    if (url is! String || url.isEmpty) continue;
    final width = (source['width'] as num?)?.toInt() ?? 0;
    if (width >= bestWidth) {
      bestWidth = width;
      best = source;
    }
  }
  return best?['url'] as String?;
}

int? ytInteger(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    final match = RegExp(r'[\d]+').firstMatch(value.replaceAll(',', ''));
    return match == null ? null : int.tryParse(match.group(0)!);
  }
  return null;
}

String? ytCleanCount(String? text) {
  if (text == null) return null;
  return text.replaceAll('\u00a0', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

Duration? ytParseDuration(String? text) {
  if (text == null) return null;
  final parts = text
      .split(':')
      .map((part) => int.tryParse(part.trim()))
      .toList();
  if (parts.isEmpty || parts.any((part) => part == null)) return null;
  final values = parts.cast<int>();
  var seconds = 0;
  for (final value in values) {
    seconds = seconds * 60 + value;
  }
  return Duration(seconds: seconds);
}

String ytFormatDuration(Duration? duration) {
  if (duration == null) return '';
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  final seconds = duration.inSeconds.remainder(60);
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

String ytFormatCount(int? value) {
  if (value == null) return '';
  if (value >= 1000000000) {
    return '${(value / 1000000000).toStringAsFixed(value >= 10000000000 ? 0 : 1)}B';
  }
  if (value >= 1000000) {
    return '${(value / 1000000).toStringAsFixed(value >= 10000000 ? 0 : 1)}M';
  }
  if (value >= 1000) {
    return '${(value / 1000).toStringAsFixed(value >= 10000 ? 0 : 1)}K';
  }
  return '$value';
}

String ytThumbnailFor(String videoId, {String quality = 'hq720'}) {
  return 'https://i.ytimg.com/vi/$videoId/$quality.jpg';
}

@immutable
class YtVideo {
  const YtVideo({
    required this.id,
    required this.title,
    this.thumbnail,
    this.channelId,
    this.channelName,
    this.channelAvatar,
    this.duration,
    this.viewsText,
    this.publishedText,
    this.description,
    this.isLive = false,
    this.isShort = false,
    this.viewCount,
  });

  final String id;
  final String title;
  final String? thumbnail;
  final String? channelId;
  final String? channelName;
  final String? channelAvatar;
  final Duration? duration;
  final String? viewsText;
  final String? publishedText;
  final String? description;
  final bool isLive;
  final bool isShort;
  final int? viewCount;

  String get thumbnailUrl =>
      thumbnail ?? ytThumbnailFor(id, quality: isShort ? 'frame0' : 'hq720');

  String get shareUrl => 'https://youtu.be/$id';

  YtVideo copyWith({
    String? title,
    String? thumbnail,
    String? channelId,
    String? channelName,
    String? channelAvatar,
    Duration? duration,
    String? viewsText,
    String? publishedText,
    String? description,
    bool? isLive,
    bool? isShort,
    int? viewCount,
  }) {
    return YtVideo(
      id: id,
      title: title ?? this.title,
      thumbnail: thumbnail ?? this.thumbnail,
      channelId: channelId ?? this.channelId,
      channelName: channelName ?? this.channelName,
      channelAvatar: channelAvatar ?? this.channelAvatar,
      duration: duration ?? this.duration,
      viewsText: viewsText ?? this.viewsText,
      publishedText: publishedText ?? this.publishedText,
      description: description ?? this.description,
      isLive: isLive ?? this.isLive,
      isShort: isShort ?? this.isShort,
      viewCount: viewCount ?? this.viewCount,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    if (thumbnail != null) 'thumbnail': thumbnail,
    if (channelId != null) 'channelId': channelId,
    if (channelName != null) 'channelName': channelName,
    if (channelAvatar != null) 'channelAvatar': channelAvatar,
    if (duration != null) 'duration': duration!.inSeconds,
    if (viewsText != null) 'viewsText': viewsText,
    if (publishedText != null) 'publishedText': publishedText,
    if (description != null) 'description': description,
    if (isLive) 'isLive': isLive,
    if (isShort) 'isShort': isShort,
    if (viewCount != null) 'viewCount': viewCount,
  };

  factory YtVideo.fromJson(Map<String, dynamic> json) => YtVideo(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    thumbnail: json['thumbnail'] as String?,
    channelId: json['channelId'] as String?,
    channelName: json['channelName'] as String?,
    channelAvatar: json['channelAvatar'] as String?,
    duration: json['duration'] is int
        ? Duration(seconds: json['duration'] as int)
        : null,
    viewsText: json['viewsText'] as String?,
    publishedText: json['publishedText'] as String?,
    description: json['description'] as String?,
    isLive: json['isLive'] == true,
    isShort: json['isShort'] == true,
    viewCount: (json['viewCount'] as num?)?.toInt(),
  );

  static YtVideo? fromVideoRenderer(Map renderer) {
    final id = renderer['videoId'];
    if (id is! String) return null;
    final title = ytText(renderer['title']);
    if (title == null) return null;
    final owner = renderer['ownerText'] ?? renderer['longBylineText'];
    final channelRuns = owner is Map ? owner['runs'] : null;
    Map? channelRun;
    if (channelRuns is List && channelRuns.isNotEmpty) {
      channelRun = channelRuns.first is Map ? channelRuns.first as Map : null;
    }
    final published = ytCleanCount(
      ytText(renderer['publishedTimeText']) ??
          ytText(renderer['publishedTimeTextSimple']),
    );
    final viewText = ytCleanCount(
      ytText(renderer['viewCountText']) ??
          ytText(renderer['shortViewCountText']),
    );
    final badges = (renderer['badges'] as List?) ?? const [];
    final isLive = badges.any((badge) {
      final metadata = badge is Map ? badge['metadataBadgeRenderer'] : null;
      return metadata is Map &&
          (metadata['style'] == 'BADGE_STYLE_TYPE_LIVE_NOW' ||
              (metadata['label']?.toString().toUpperCase().contains('LIVE') ??
                  false));
    });
    final thumbnail = ytBestThumbnail(renderer['thumbnail']);
    return YtVideo(
      id: id,
      title: title,
      thumbnail: thumbnail,
      channelId:
          (channelRun?['navigationEndpoint'] as Map?)?['browseEndpoint'] is Map
          ? ((channelRun?['navigationEndpoint'] as Map)['browseEndpoint']
                    as Map)['browseId']
                as String?
          : null,
      channelName: channelRun?['text'] as String?,
      duration: isLive
          ? null
          : ytParseDuration(
              ytText(renderer['lengthText']) ??
                  ytText(
                    renderer['thumbnailOverlays'] is List
                        ? _lengthFromOverlays(
                            renderer['thumbnailOverlays'] as List,
                          )
                        : null,
                  ),
            ),
      viewsText: viewText,
      publishedText: published,
      description: ytText(
        (renderer['detailedMetadataSnippets'] as List?)?.isNotEmpty == true
            ? ((renderer['detailedMetadataSnippets'] as List).first
                  as Map)['snippetText']
            : null,
      ),
      isLive: isLive,
      isShort:
          renderer['navigationEndpoint'] is Map &&
          ((renderer['navigationEndpoint'] as Map)['reelWatchEndpoint'] !=
              null),
    );
  }

  static String? _lengthFromOverlays(List overlays) {
    for (final overlay in overlays) {
      if (overlay is! Map) continue;
      final renderer = overlay['thumbnailOverlayTimeStatusRenderer'];
      if (renderer is Map) return ytText(renderer['text']);
    }
    return null;
  }

  static YtVideo? fromCompactVideoRenderer(Map renderer) {
    return fromVideoRenderer(renderer);
  }

  static YtVideo? fromLockup(Map lockup, {bool isShort = false}) {
    final id = lockup['contentId'];
    if (id is! String) return null;
    final contentType = lockup['contentType']?.toString() ?? '';
    if (contentType.contains('PLAYLIST') ||
        contentType.contains('CHANNEL') ||
        contentType.contains('ALBUM')) {
      return null;
    }
    final contentImage = lockup['contentImage'];
    final thumbnail = contentImage is Map
        ? ytBestThumbnail(
            contentImage['thumbnailViewModel'] is Map
                ? (contentImage['thumbnailViewModel'] as Map)['image']
                : contentImage,
          )
        : null;
    String? durationText;
    dynamic overlayBadges;
    if (contentImage is Map && contentImage['thumbnailViewModel'] is Map) {
      final overlays =
          (contentImage['thumbnailViewModel'] as Map)['overlays'] as List?;
      overlayBadges = overlays;
      if (overlays != null) {
        for (final overlay in overlays) {
          if (overlay is! Map) continue;
          final bottom = overlay['thumbnailBottomOverlayViewModel'];
          if (bottom is Map && bottom['badges'] is List) {
            for (final badge in bottom['badges'] as List) {
              final view = badge is Map
                  ? badge['thumbnailBadgeViewModel']
                  : null;
              if (view is Map && view['text'] is String) {
                durationText = view['text'] as String;
                break;
              }
            }
          }
          if (durationText != null) break;
        }
      }
    }
    final metadata = lockup['metadata'];
    final lockupMetadata = metadata is Map
        ? metadata['lockupMetadataViewModel']
        : null;
    final title = ytText(
      lockupMetadata is Map ? lockupMetadata['title'] : null,
    );
    if (title == null || title.isEmpty) return null;

    String? channelName;
    String? channelId;
    String? avatar;
    String? views;
    String? published;
    if (lockupMetadata is Map) {
      final avatarModel = lockupMetadata['image'];
      if (avatarModel is Map) {
        avatar = ytBestThumbnail(
          avatarModel['decoratedAvatarViewModel'] is Map
              ? ((avatarModel['decoratedAvatarViewModel'] as Map)['avatar']
                        is Map
                    ? ((avatarModel['decoratedAvatarViewModel']
                              as Map)['avatar']
                          as Map)['avatarViewModel']
                    : null)
              : null,
        );
        final command = avatarModel['decoratedAvatarViewModel'];
        if (command is Map) {
          final a11y = command['a11yLabel']?.toString();
          if (a11y != null && a11y.startsWith('Go to channel ')) {
            channelName = a11y.substring('Go to channel '.length).trim();
          }
          final context = command['rendererContext'] as Map?;
          final onTap = context?['commandContext'] is Map
              ? (context!['commandContext'] as Map)['onTap']
              : null;
          if (onTap is Map) {
            channelId = _browseIdFromCommand(onTap);
          }
        }
      }
      final metadataModel = lockupMetadata['metadata'];
      if (metadataModel is Map) {
        final rows =
            (metadataModel['contentMetadataViewModel']
                as Map?)?['metadataRows'];
        if (rows is List) {
          final values = <String>[];
          for (final row in rows) {
            if (row is! Map) continue;
            final parts = row['metadataParts'];
            if (parts is! List) continue;
            for (final part in parts) {
              if (part is! Map) continue;
              final text = ytCleanCount(ytText(part['text']));
              if (text != null && text.isNotEmpty) values.add(text);
            }
          }
          if (values.isNotEmpty) {
            channelName ??= values.first;
            views = values.length > 1 ? values[1] : null;
            published = values.length > 2 ? values[2] : null;
            final viewMatch = values.firstWhere(
              (value) =>
                  value.contains('view') ||
                  value.contains(' watching') ||
                  value.contains('Waiting'),
              orElse: () => '',
            );
            if (viewMatch.isNotEmpty) views = viewMatch;
          }
        }
      }
    }

    if (channelName == null && overlayBadges is List) {
      // Lockups used in some shelves only expose the channel through the avatar.
      channelName = null;
    }

    return YtVideo(
      id: id,
      title: title,
      thumbnail: thumbnail,
      channelId: channelId,
      channelName: channelName,
      channelAvatar: avatar,
      duration: (durationText != null && durationText.contains(':'))
          ? ytParseDuration(durationText)
          : null,
      viewsText: views,
      publishedText: published,
      isShort: isShort,
    );
  }

  static YtVideo? fromShortsLockup(Map lockup) {
    final entityId = lockup['entityId']?.toString();
    final onTap = lockup['onTap'];
    Map? reel;
    if (onTap is Map && onTap['innertubeCommand'] is Map) {
      reel = (onTap['innertubeCommand'] as Map)['reelWatchEndpoint'] as Map?;
    }
    final id =
        (reel?['videoId'] as String?) ??
        (entityId != null && entityId.contains('-')
            ? entityId.split('-').last
            : null);
    if (id == null || id.isEmpty) return null;
    final overlay = lockup['overlayMetadata'];
    final title = ytText(overlay is Map ? overlay['primaryText'] : null);
    if (title == null || title.isEmpty) return null;
    final views = ytCleanCount(
      ytText(overlay is Map ? overlay['secondaryText'] : null),
    );
    return YtVideo(
      id: id,
      title: title,
      thumbnail: ytBestThumbnail(reel?['thumbnail']),
      viewsText: views,
      isShort: true,
    );
  }
}

String? _browseIdFromCommand(Map command) {
  final endpoint = command['browseEndpoint'];
  if (endpoint is Map && endpoint['browseId'] is String) {
    return endpoint['browseId'] as String;
  }
  final metadata = command['commandMetadata'];
  if (metadata is Map && metadata['webCommandMetadata'] is Map) {
    final url = (metadata['webCommandMetadata'] as Map)['url'];
    if (url is String && url.startsWith('/channel/')) {
      return url.substring('/channel/'.length);
    }
  }
  return null;
}

@immutable
class YtChannel {
  const YtChannel({
    required this.id,
    required this.name,
    this.avatar,
    this.banner,
    this.subscribersText,
    this.videoCountText,
    this.description,
    this.verified = false,
  });

  final String id;
  final String name;
  final String? avatar;
  final String? banner;
  final String? subscribersText;
  final String? videoCountText;
  final String? description;
  final bool verified;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (avatar != null) 'avatar': avatar,
    if (banner != null) 'banner': banner,
    if (subscribersText != null) 'subscribersText': subscribersText,
    if (videoCountText != null) 'videoCountText': videoCountText,
    if (description != null) 'description': description,
    if (verified) 'verified': verified,
  };

  factory YtChannel.fromJson(Map<String, dynamic> json) => YtChannel(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    avatar: json['avatar'] as String?,
    banner: json['banner'] as String?,
    subscribersText: json['subscribersText'] as String?,
    videoCountText: json['videoCountText'] as String?,
    description: json['description'] as String?,
    verified: json['verified'] == true,
  );

  static YtChannel? fromChannelRenderer(Map renderer) {
    final id = renderer['channelId'];
    final title = ytText(renderer['title']);
    if (id is! String || title == null) return null;
    final subscribers = ytCleanCount(ytText(renderer['videoCountText']));
    final description = ytText(renderer['descriptionSnippet']);
    return YtChannel(
      id: id,
      name: title,
      avatar: ytBestThumbnail(renderer['thumbnail']),
      subscribersText: subscribers,
      description: description,
      verified:
          renderer['ownerBadges'] is List &&
          (renderer['ownerBadges'] as List).isNotEmpty,
    );
  }
}

@immutable
class YtPlaylistPage {
  const YtPlaylistPage({
    required this.id,
    required this.title,
    this.channelName,
    this.thumbnail,
    this.videoCountText,
    this.videos = const [],
    this.continuation,
  });

  final String id;
  final String title;
  final String? channelName;
  final String? thumbnail;
  final String? videoCountText;
  final List<YtVideo> videos;
  final String? continuation;
}

@immutable
class YtPlaylist {
  const YtPlaylist({
    required this.id,
    required this.title,
    this.thumbnail,
    this.channelName,
    this.videoCountText,
  });

  final String id;
  final String title;
  final String? thumbnail;
  final String? channelName;
  final String? videoCountText;

  static YtPlaylist? fromPlaylistRenderer(Map renderer) {
    final id = renderer['playlistId'];
    final title = ytText(renderer['title']);
    if (id is! String || title == null) return null;
    return YtPlaylist(
      id: id,
      title: title,
      thumbnail: ytBestThumbnail(renderer['thumbnails']),
      channelName: ytText(renderer['shortBylineText']),
      videoCountText:
          ytText(renderer['videoCountText']) ??
          ytText(renderer['videoCountShortText']),
    );
  }

  static YtPlaylist? fromLockup(Map lockup) {
    final id = lockup['contentId'];
    if (id is! String) return null;
    final contentType = lockup['contentType']?.toString() ?? '';
    if (!contentType.contains('PLAYLIST') && !contentType.contains('ALBUM')) {
      return null;
    }
    final metadata = lockup['metadata'];
    final lockupMetadata = metadata is Map
        ? metadata['lockupMetadataViewModel']
        : null;
    final title = ytText(
      lockupMetadata is Map ? lockupMetadata['title'] : null,
    );
    if (title == null) return null;
    String? count;
    final metadataModel = lockupMetadata is Map
        ? lockupMetadata['metadata']
        : null;
    final metadataView = metadataModel is Map
        ? metadataModel['contentMetadataViewModel']
        : null;
    final rows = metadataView is Map ? metadataView['metadataRows'] : null;
    if (rows is List) {
      final values = <String>[];
      for (final row in rows) {
        if (row is! Map) continue;
        for (final part in (row['metadataParts'] as List? ?? const [])) {
          if (part is! Map) continue;
          final text = ytText(part['text']);
          if (text != null) values.add(text);
        }
      }
      if (values.isNotEmpty) count = values.first;
    }
    final contentImage = lockup['contentImage'];
    return YtPlaylist(
      id: id,
      title: title,
      thumbnail: contentImage is Map
          ? ytBestThumbnail(
              contentImage['thumbnailViewModel'] is Map
                  ? (contentImage['thumbnailViewModel'] as Map)['image']
                  : contentImage,
            )
          : null,
      videoCountText: count,
    );
  }
}

@immutable
class YtSearchPage {
  const YtSearchPage({this.items = const [], this.continuation});

  final List<Object> items;
  final String? continuation;
}

enum YtSearchFilter { all, videos, channels, playlists, shorts }

@immutable
class YtSearchRequest {
  const YtSearchRequest(this.query, [this.filter = YtSearchFilter.all]);

  final String query;
  final YtSearchFilter filter;

  @override
  bool operator ==(Object other) =>
      other is YtSearchRequest &&
      other.query == query &&
      other.filter == filter;

  @override
  int get hashCode => Object.hash(query, filter);
}

@immutable
class YtChannelPage {
  const YtChannelPage({
    required this.channel,
    this.videos = const [],
    this.shorts = const [],
    this.playlists = const [],
    this.continuation,
  });

  final YtChannel channel;
  final List<YtVideo> videos;
  final List<YtVideo> shorts;
  final List<YtPlaylist> playlists;
  final String? continuation;

  YtChannelPage copyWith({
    List<YtVideo>? videos,
    List<YtVideo>? shorts,
    List<YtPlaylist>? playlists,
    String? continuation,
  }) {
    return YtChannelPage(
      channel: channel,
      videos: videos ?? this.videos,
      shorts: shorts ?? this.shorts,
      playlists: playlists ?? this.playlists,
      continuation: continuation ?? this.continuation,
    );
  }
}

@immutable
class YtChapter {
  const YtChapter({required this.title, required this.start});

  final String title;
  final Duration start;
}

@immutable
class YtCaption {
  const YtCaption({
    required this.name,
    required this.languageCode,
    required this.url,
    this.isAutoGenerated = false,
  });

  final String name;
  final String languageCode;
  final String url;
  final bool isAutoGenerated;
}

/// Picks the best caption track for a remembered language preference.
/// Prefers an exact code, then a regional variant, then the base language.
YtCaption? ytCaptionForLanguage(List<YtCaption> captions, String language) {
  final wanted = language.trim().toLowerCase();
  if (wanted.isEmpty) return null;
  for (final caption in captions) {
    if (caption.languageCode.toLowerCase() == wanted) return caption;
  }
  for (final caption in captions) {
    if (caption.languageCode.toLowerCase().startsWith('$wanted-')) {
      return caption;
    }
  }
  final base = wanted.split('-').first;
  for (final caption in captions) {
    if (caption.languageCode.toLowerCase().split('-').first == base) {
      return caption;
    }
  }
  return null;
}

@immutable
class YtComment {
  const YtComment({
    required this.id,
    required this.author,
    required this.text,
    this.authorAvatar,
    this.publishedText,
    this.likeCount,
    this.replyCount,
  });

  final String id;
  final String author;
  final String text;
  final String? authorAvatar;
  final String? publishedText;
  final String? likeCount;
  final String? replyCount;
}

@immutable
class YtWatchPage {
  const YtWatchPage({
    required this.video,
    this.playback,
    this.channel,
    this.related = const [],
    this.chapters = const [],
    this.captions = const [],
    this.likeCount,
    this.dislikeCount,
    this.viewCount,
    this.publishedText,
    this.description,
    this.comments = const [],
    this.commentsContinuation,
  });

  final YtVideo video;
  final YtPlaybackData? playback;
  final YtChannel? channel;
  final List<YtVideo> related;
  final List<YtChapter> chapters;
  final List<YtCaption> captions;
  final int? likeCount;
  final int? dislikeCount;
  final int? viewCount;
  final String? publishedText;
  final String? description;
  final List<YtComment> comments;
  final String? commentsContinuation;

  YtWatchPage copyWith({
    YtVideo? video,
    YtPlaybackData? playback,
    YtChannel? channel,
    List<YtVideo>? related,
    List<YtChapter>? chapters,
    List<YtCaption>? captions,
    int? likeCount,
    int? dislikeCount,
    int? viewCount,
    String? publishedText,
    String? description,
    List<YtComment>? comments,
    String? commentsContinuation,
  }) {
    return YtWatchPage(
      video: video ?? this.video,
      playback: playback ?? this.playback,
      channel: channel ?? this.channel,
      related: related ?? this.related,
      chapters: chapters ?? this.chapters,
      captions: captions ?? this.captions,
      likeCount: likeCount ?? this.likeCount,
      dislikeCount: dislikeCount ?? this.dislikeCount,
      viewCount: viewCount ?? this.viewCount,
      publishedText: publishedText ?? this.publishedText,
      description: description ?? this.description,
      comments: comments ?? this.comments,
      commentsContinuation: commentsContinuation ?? this.commentsContinuation,
    );
  }
}

@immutable
class YtStreamOption {
  const YtStreamOption({
    required this.url,
    required this.itag,
    required this.mimeType,
    this.qualityLabel,
    this.isAudio = false,
    this.bitrate,
    this.contentLength,
  });

  final String url;
  final int itag;
  final String mimeType;
  final String? qualityLabel;
  final bool isAudio;
  final int? bitrate;
  final int? contentLength;

  bool get isMuxed =>
      !isAudio &&
      mimeType.startsWith('video') &&
      (mimeType.contains('mp4a') ||
          mimeType.contains('opus') ||
          mimeType.contains('vorbis') ||
          mimeType.contains('ac-3') ||
          mimeType.contains('ec-3') ||
          mimeType.contains('audio'));

  int get height {
    final label = qualityLabel ?? '';
    final match = RegExp(r'(\d+)p').firstMatch(label);
    return match == null
        ? (isAudio ? 0 : 360)
        : int.tryParse(match.group(1)!) ?? 0;
  }
}

@immutable
class YtPlaybackData {
  const YtPlaybackData({
    required this.videoId,
    required this.streams,
    this.title,
    this.author,
    this.channelId,
    this.lengthSeconds,
    this.viewCount,
    this.shortDescription,
    this.isLive = false,
    this.captions = const [],
    this.chapters = const [],
  });

  final String videoId;
  final List<YtStreamOption> streams;
  final String? title;
  final String? author;
  final String? channelId;
  final int? lengthSeconds;
  final int? viewCount;
  final String? shortDescription;
  final bool isLive;
  final List<YtCaption> captions;
  final List<YtChapter> chapters;

  List<YtStreamOption> get muxedStreams {
    final muxed = streams.where((stream) => stream.isMuxed).toList()
      ..sort((a, b) => b.height.compareTo(a.height));
    return muxed;
  }
}

@immutable
class YtSponsorSegment {
  const YtSponsorSegment({
    required this.start,
    required this.end,
    required this.category,
  });

  final Duration start;
  final Duration end;
  final String category;
}

@immutable
class YtHomeRow {
  const YtHomeRow({required this.title, this.videos = const [], this.query});

  final String title;
  final List<YtVideo> videos;
  final String? query;
}
