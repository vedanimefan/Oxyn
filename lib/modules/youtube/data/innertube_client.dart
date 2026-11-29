import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/yt_models.dart';

class YtException implements Exception {
  YtException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _YtClient {
  const _YtClient({
    required this.name,
    required this.version,
    required this.id,
    required this.userAgent,
    required this.context,
  });

  final String name;
  final String version;
  final String id;
  final String userAgent;
  final Map<String, dynamic> context;
}

const _webUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) '
    'Gecko/20100101 Firefox/140.0';

const _androidUserAgent =
    'com.google.android.youtube/21.03.38 (Linux; U; Android 14) gzip';

class InnerTubeClient {
  InnerTubeClient({
    http.Client? httpClient,
    this.region = 'US',
    this.language = 'en',
    this.authHeaders,
  }) : _http = httpClient ?? http.Client();

  final http.Client _http;
  final String region;
  final String language;

  /// Returns the user's YouTube browser session headers (`Cookie` and
  /// `SAPISIDHASH`) when signed in.
  final Future<Map<String, String>?> Function()? authHeaders;

  void dispose() => _http.close();

  static const _base = 'https://www.youtube.com/youtubei/v1';

  static const _webVersion = '2.20261123.08.00';
  static const _androidVersion = '21.03.38';

  Map<String, dynamic> _clientContext(_YtClient client, {String? visitorData}) {
    return {
      'context': {
        'client': {
          ...client.context,
          'hl': language,
          'gl': region,
          if (visitorData != null) 'visitorData': visitorData,
        },
      },
    };
  }

  _YtClient get _web => _YtClient(
    name: 'WEB',
    version: _webVersion,
    id: '1',
    userAgent: _webUserAgent,
    context: const {
      'clientName': 'WEB',
      'clientVersion': _webVersion,
      'platform': 'DESKTOP',
      'originalUrl': 'https://www.youtube.com',
    },
  );

  _YtClient get _android => _YtClient(
    name: 'ANDROID',
    version: _androidVersion,
    id: '3',
    userAgent: _androidUserAgent,
    context: const {
      'clientName': 'ANDROID',
      'clientVersion': _androidVersion,
      'osName': 'Android',
      'osVersion': '14',
      'deviceMake': 'Google',
      'deviceModel': 'Pixel 6 Pro',
      'androidSdkVersion': '34',
      'buildId': 'TQ2A.230505.002',
      'packageName': 'com.google.android.youtube',
    },
  );

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    _YtClient? client,
    bool consent = true,
  }) async {
    final target = client ?? _web;
    final uri = Uri.parse('$_base/$path?prettyPrint=false');
    final session = await authHeaders?.call();
    final sessionCookie = session?['Cookie'];
    final cookie = <String>[
      if (consent && !(sessionCookie?.contains('SOCS=') ?? false)) 'SOCS=CAE=',
      if (sessionCookie != null && sessionCookie.isNotEmpty) sessionCookie,
    ].join('; ');
    final authorization = session?['Authorization'];
    final pageId = session?['X-Goog-PageId'];
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'User-Agent': target.userAgent,
      'X-YouTube-Client-Name': target.id,
      'X-YouTube-Client-Version': target.version,
      'X-Origin': 'https://www.youtube.com',
      'Referer': 'https://www.youtube.com/',
      'Accept': 'application/json',
      if (cookie.isNotEmpty) 'Cookie': cookie,
      if (authorization != null) 'Authorization': authorization,
      if (authorization != null) 'X-Goog-AuthUser': '0',
      if (pageId != null && pageId.isNotEmpty) 'X-Goog-PageId': pageId,
    };
    final response = await _http
        .post(uri, headers: headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw YtException(
        'YouTube request failed (${response.statusCode}). '
        '${utf8.decode(response.bodyBytes, allowMalformed: true)}',
      );
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw YtException('Unexpected response from YouTube.');
    }
    if (decoded['error'] is Map) {
      final message = (decoded['error'] as Map)['message']?.toString();
      throw YtException(message ?? 'YouTube returned an error.');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> searchRaw({
    String? query,
    String? continuation,
    String? params,
  }) {
    final client = _web;
    return _post('search', {
      ..._clientContext(client),
      if (query != null) 'query': query,
      if (params != null) 'params': params,
      if (continuation != null) 'continuation': continuation,
    }, client: client);
  }

  Future<YtSearchPage> search(
    String query, {
    YtSearchFilter filter = YtSearchFilter.all,
    String? continuation,
  }) async {
    final data = await searchRaw(
      query: continuation == null ? query : null,
      continuation: continuation,
      params: continuation == null ? _searchParams(filter) : null,
    );
    final items = <Object>[];
    final seen = <String>{};
    _collectItems(data, items, seen);
    return YtSearchPage(items: items, continuation: _findContinuation(data));
  }

  Future<List<String>> suggestions(String query) async {
    if (query.trim().isEmpty) return const [];
    final uri = Uri.https('suggestqueries.google.com', '/complete/search', {
      'client': 'firefox',
      'ds': 'yt',
      'hl': language,
      'gl': region,
      'q': query,
    });
    try {
      final response = await _http
          .get(uri, headers: {'User-Agent': _webUserAgent})
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return const [];
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is List && decoded.length > 1 && decoded[1] is List) {
        return (decoded[1] as List)
            .whereType<String>()
            .where((value) => value.trim().isNotEmpty)
            .take(10)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  String? _searchParams(YtSearchFilter filter) {
    switch (filter) {
      case YtSearchFilter.all:
        return null;
      case YtSearchFilter.videos:
        return 'EgIQAQ%3D%3D';
      case YtSearchFilter.channels:
        return 'EgIQAg%3D%3D';
      case YtSearchFilter.playlists:
        return 'EgIQAw%3D%3D';
      case YtSearchFilter.shorts:
        return 'EgIQCQ%3D%3D';
    }
  }

  void _collectItems(
    Map<String, dynamic> data,
    List<Object> items,
    Set<String> seen, {
    bool includeChannels = true,
  }) {
    for (final entry in _walkMaps(data)) {
      if (entry['videoRenderer'] is Map) {
        final video = YtVideo.fromVideoRenderer(entry['videoRenderer'] as Map);
        if (video != null && seen.add('v:${video.id}')) items.add(video);
      } else if (entry['compactVideoRenderer'] is Map) {
        final video = YtVideo.fromCompactVideoRenderer(
          entry['compactVideoRenderer'] as Map,
        );
        if (video != null && seen.add('v:${video.id}')) items.add(video);
      } else if (entry['lockupViewModel'] is Map) {
        final lockup = entry['lockupViewModel'] as Map;
        final playlist = YtPlaylist.fromLockup(lockup);
        if (playlist != null) {
          if (seen.add('p:${playlist.id}')) {
            items.add(playlist);
          }
          continue;
        }
        final video = YtVideo.fromLockup(lockup);
        if (video != null && seen.add('v:${video.id}')) items.add(video);
      } else if (entry['shortsLockupViewModel'] is Map) {
        final video = YtVideo.fromShortsLockup(
          entry['shortsLockupViewModel'] as Map,
        );
        if (video != null && seen.add('v:${video.id}')) items.add(video);
      } else if (entry['reelItemRenderer'] is Map) {
        final video = _reelToVideo(entry['reelItemRenderer'] as Map);
        if (video != null && seen.add('v:${video.id}')) items.add(video);
      } else if (includeChannels && entry['channelRenderer'] is Map) {
        final channel = YtChannel.fromChannelRenderer(
          entry['channelRenderer'] as Map,
        );
        if (channel != null && seen.add('c:${channel.id}')) items.add(channel);
      } else if (includeChannels && entry['gridChannelRenderer'] is Map) {
        final channel = YtChannel.fromChannelRenderer(
          entry['gridChannelRenderer'] as Map,
        );
        if (channel != null && seen.add('c:${channel.id}')) items.add(channel);
      } else if (entry['playlistRenderer'] is Map) {
        final playlist = YtPlaylist.fromPlaylistRenderer(
          entry['playlistRenderer'] as Map,
        );
        if (playlist != null && seen.add('p:${playlist.id}')) {
          items.add(playlist);
        }
      }
    }
  }

  YtVideo? _reelToVideo(Map renderer) {
    final id = renderer['videoId'];
    final title = ytText(renderer['headline']);
    if (id is! String || title == null) return null;
    return YtVideo(
      id: id,
      title: title,
      thumbnail: ytBestThumbnail(renderer['thumbnail']),
      viewsText: ytCleanCount(ytText(renderer['viewCountText'])),
      isShort: true,
    );
  }

  Iterable<Map> _walkMaps(dynamic node) sync* {
    if (node is Map) {
      yield node;
      for (final value in node.values) {
        yield* _walkMaps(value);
      }
    } else if (node is List) {
      for (final value in node) {
        yield* _walkMaps(value);
      }
    }
  }

  String? _findContinuation(Map<String, dynamic> data) {
    String? token;
    for (final map in _walkMaps(data)) {
      final renderer = map['continuationItemRenderer'];
      if (renderer is Map) {
        final endpoint = renderer['continuationEndpoint'];
        if (endpoint is Map) {
          final command = endpoint['continuationCommand'];
          if (command is Map && command['token'] is String) {
            token = command['token'] as String;
          }
        }
      }
    }
    return token;
  }

  Future<YtSearchPage> searchContinuation(String token) async {
    final data = await searchRaw(continuation: token);
    final items = <Object>[];
    _collectItems(data, items, <String>{});
    return YtSearchPage(items: items, continuation: _findContinuation(data));
  }

  /// Signed-in home feed from YouTube. Returns an empty list when the request
  /// cannot be personalised so callers can fall back to curated topics.
  Future<List<YtHomeRow>> personalizedHome() async {
    final data = await _post('browse', {
      ..._clientContext(_web),
      'browseId': 'FEwhat_to_watch',
    });
    final rows = <YtHomeRow>[];
    final seen = <String>{};
    final seenTitles = <String>{};

    for (final map in _walkMaps(data)) {
      final shelf = map['shelfRenderer'] ?? map['richShelfRenderer'];
      if (shelf is! Map) continue;
      final title = ytText(shelf['title']) ?? 'Recommended';
      if (seenTitles.contains(title)) continue;
      final items = <Object>[];
      _collectItems(
        Map<String, dynamic>.from(shelf),
        items,
        seen,
        includeChannels: false,
      );
      final videos = items
          .whereType<YtVideo>()
          .where((video) => !video.isShort)
          .take(16)
          .toList();
      if (videos.isEmpty) continue;
      seenTitles.add(title);
      rows.add(YtHomeRow(title: title, videos: videos));
    }

    if (rows.isEmpty) {
      final items = <Object>[];
      _collectItems(data, items, seen, includeChannels: false);
      final videos = items.whereType<YtVideo>().take(24).toList();
      if (videos.isNotEmpty) {
        rows.add(YtHomeRow(title: 'Recommended for you', videos: videos));
      }
    }
    return rows.take(10).toList();
  }

  /// Channels the signed-in account subscribes to, read from YouTube's own
  /// guide. The guide is the cookie-friendly equivalent of the Data API
  /// `subscriptions.list` endpoint and needs no Google Cloud project.
  Future<List<YtChannel>> subscriptions() async {
    if (await authHeaders?.call() == null) {
      throw YtException('Sign in with your YouTube account first.');
    }
    final data = await _post('guide', {..._clientContext(_web)});
    final channels = <YtChannel>[];
    final seen = <String>{};
    for (final map in _walkMaps(data)) {
      for (final key in ['guideEntryRenderer', 'guideEntryData']) {
        final entry = map[key];
        if (entry is! Map) continue;
        final entryData = entry['guideEntryData'];
        final source = entryData is Map ? entryData : entry;
        final navigation =
            source['navigationEndpoint'] ?? entry['navigationEndpoint'];
        final browse = navigation is Map ? navigation['browseEndpoint'] : null;
        var channelId = browse is Map ? browse['browseId']?.toString() : null;
        channelId ??= source['guideEntryId']?.toString();
        if (channelId == null ||
            !channelId.startsWith('UC') ||
            channelId.length < 20 ||
            !seen.add(channelId)) {
          continue;
        }
        final title =
            ytText(source['formattedTitle']) ??
            ytText(source['title']) ??
            ytText(entry['formattedTitle']);
        if (title == null || title.trim().isEmpty) continue;
        channels.add(
          YtChannel(
            id: channelId,
            name: title.trim(),
            avatar:
                ytBestThumbnail(source['thumbnail']) ??
                ytBestThumbnail(entry['thumbnail']),
          ),
        );
      }
    }
    return channels;
  }

  Future<List<YtVideo>> homeVideos(String query) async {
    final page = await search(query);
    return page.items.whereType<YtVideo>().toList();
  }

  Future<List<YtVideo>> shorts({String query = 'shorts'}) async {
    final data = await searchRaw(query: query, params: 'EgIQCQ%3D%3D');
    final items = <Object>[];
    _collectItems(data, items, <String>{});
    return items.whereType<YtVideo>().where((video) => video.isShort).toList();
  }

  Future<YtPlaylistPage> playlist(
    String playlistId, {
    String? continuation,
  }) async {
    final data = await _post('browse', {
      ..._clientContext(_web),
      if (continuation == null) 'browseId': 'VL$playlistId',
      if (continuation != null) 'continuation': continuation,
    });
    String? title;
    String? channelName;
    String? thumbnail;
    String? count;
    for (final map in _walkMaps(data)) {
      final header = map['playlistHeaderRenderer'];
      if (header is Map) {
        title ??= ytText(header['title']);
        channelName ??= ytText(header['ownerText']);
        count ??= ytText(header['numVideosText']);
      }
      final pageHeaderRenderer = map['pageHeaderRenderer'];
      if (pageHeaderRenderer is Map) {
        title ??= ytText(pageHeaderRenderer['pageTitle']);
      }
      final pageHeader = map['pageHeaderViewModel'];
      if (pageHeader is Map) {
        title ??= ytText(pageHeader['title']);
        final metadata = pageHeader['metadata'];
        if (metadata is Map) {
          final rows =
              (metadata['contentMetadataViewModel'] as Map?)?['metadataRows'];
          if (rows is List) {
            for (final row in rows) {
              if (row is! Map) continue;
              for (final part in (row['metadataParts'] as List? ?? const [])) {
                if (part is! Map) continue;
                final text = ytCleanCount(ytText(part['text']));
                if (text == null) continue;
                if (text.contains('video')) {
                  count ??= text;
                } else {
                  channelName ??= text;
                }
              }
            }
          }
        }
      }
    }
    final videos = <YtVideo>[];
    final seen = <String>{};
    for (final map in _walkMaps(data)) {
      if (map['playlistVideoRenderer'] is Map) {
        final renderer = map['playlistVideoRenderer'] as Map;
        final id = renderer['videoId'];
        final videoTitle = ytText(renderer['title']);
        if (id is! String || videoTitle == null) continue;
        if (!seen.add(id)) continue;
        videos.add(
          YtVideo(
            id: id,
            title: videoTitle,
            thumbnail: ytBestThumbnail(renderer['thumbnail']),
            channelName: ytText(renderer['shortBylineText']),
            duration: ytParseDuration(ytText(renderer['lengthText'])),
          ),
        );
      } else if (map['lockupViewModel'] is Map) {
        final video = YtVideo.fromLockup(map['lockupViewModel'] as Map);
        if (video != null && seen.add(video.id)) videos.add(video);
      }
    }
    thumbnail ??= videos.isNotEmpty ? videos.first.thumbnail : null;
    return YtPlaylistPage(
      id: playlistId,
      title: title ?? 'Playlist',
      channelName: channelName,
      thumbnail: thumbnail,
      videoCountText: count,
      videos: videos,
      continuation: _findContinuation(data),
    );
  }

  Future<YtChannelPage> channel(
    String channelId, {
    String? continuation,
  }) async {
    final data = await _post('browse', {
      ..._clientContext(_web),
      if (continuation == null) 'browseId': channelId,
      if (continuation != null) 'continuation': continuation,
    });
    final channel = _parseChannelHeader(data, channelId);
    final videos = <YtVideo>[];
    final shorts = <YtVideo>[];
    final playlists = <YtPlaylist>[];
    final seen = <String>{};
    for (final map in _walkMaps(data)) {
      if (map['lockupViewModel'] is Map) {
        final lockup = map['lockupViewModel'] as Map;
        final playlist = YtPlaylist.fromLockup(lockup);
        if (playlist != null) {
          if (seen.add('p:${playlist.id}')) playlists.add(playlist);
          continue;
        }
        final video = YtVideo.fromLockup(lockup);
        if (video != null && seen.add('v:${video.id}')) videos.add(video);
      } else if (map['shortsLockupViewModel'] is Map) {
        final video = YtVideo.fromShortsLockup(
          map['shortsLockupViewModel'] as Map,
        );
        if (video != null && seen.add('s:${video.id}')) shorts.add(video);
      } else if (map['videoRenderer'] is Map) {
        final video = YtVideo.fromVideoRenderer(map['videoRenderer'] as Map);
        if (video != null && seen.add('v:${video.id}')) videos.add(video);
      }
    }
    if (channel == null) {
      throw YtException('This channel is unavailable.');
    }
    return YtChannelPage(
      channel: channel,
      videos: videos,
      shorts: shorts,
      playlists: playlists,
      continuation: _findContinuation(data),
    );
  }

  YtChannel? _parseChannelHeader(Map<String, dynamic> data, String channelId) {
    for (final map in _walkMaps(data)) {
      final pageHeader = map['pageHeaderViewModel'];
      if (pageHeader is Map) {
        final title = ytText(pageHeader['title']);
        if (title == null) continue;
        String? avatar;
        String? banner;
        final image = pageHeader['image'];
        if (image is Map) {
          avatar = ytBestThumbnail(
            image['decoratedAvatarViewModel'] is Map
                ? ((image['decoratedAvatarViewModel'] as Map)['avatar'] is Map
                      ? ((image['decoratedAvatarViewModel'] as Map)['avatar']
                            as Map)['avatarViewModel']
                      : null)
                : null,
          );
        }
        final imageBanner = pageHeader['banner'];
        if (imageBanner is Map) {
          banner = ytBestThumbnail(
            imageBanner['imageBannerViewModel'] is Map
                ? (imageBanner['imageBannerViewModel'] as Map)['image']
                : imageBanner,
          );
        }
        var subscribers = ytText(pageHeader['metadata']);
        if (subscribers == null) {
          final metadata = pageHeader['metadata'];
          if (metadata is Map) {
            final rows =
                (metadata['contentMetadataViewModel'] as Map?)?['metadataRows'];
            if (rows is List) {
              final values = <String>[];
              for (final row in rows) {
                if (row is! Map) continue;
                for (final part
                    in (row['metadataParts'] as List? ?? const [])) {
                  if (part is! Map) continue;
                  final text = ytText(part['text']);
                  if (text != null) values.add(text);
                }
              }
              if (values.isNotEmpty) {
                subscribers = values.firstWhere(
                  (value) => value.contains('subscriber'),
                  orElse: () => values.join(' • '),
                );
              }
            }
          }
        }
        final description = ytText(pageHeader['description']);
        return YtChannel(
          id: channelId,
          name: title,
          avatar: avatar,
          banner: banner,
          subscribersText: subscribers,
          description: description,
        );
      }
      final c4 = map['c4TabbedHeaderRenderer'];
      if (c4 is Map) {
        final title = ytText(c4['title']);
        if (title == null) continue;
        return YtChannel(
          id: channelId,
          name: title,
          avatar: ytBestThumbnail(c4['avatar']),
          banner: ytBestThumbnail(c4['banner']),
          subscribersText: ytCleanCount(ytText(c4['subscriberCountText'])),
        );
      }
      final channelMetadata = map['channelMetadataRenderer'];
      if (channelMetadata is Map) {
        final title = ytText(channelMetadata['title']);
        if (title == null) continue;
        return YtChannel(
          id: channelId,
          name: title,
          avatar: ytBestThumbnail(channelMetadata['avatar']),
          description: ytText(channelMetadata['description']),
        );
      }
    }
    return null;
  }

  Future<YtWatchPage> watch(String videoId) async {
    final results = await Future.wait([
      _post('next', {..._clientContext(_web), 'videoId': videoId}),
      player(videoId),
    ]);
    final next = results[0] as Map<String, dynamic>;
    final playback = results[1] as YtPlaybackData;

    final watchContents =
        ((next['contents'] is Map
                ? (next['contents'] as Map)['twoColumnWatchNextResults']
                : null)
            as Map?);
    final resultMap =
        (watchContents?['results'] is Map
                ? (watchContents?['results'] as Map)['results']
                : null)
            as Map?;
    final contents = (resultMap?['contents'] as List?) ?? const [];

    Map? primary;
    Map? secondary;
    Map? owner;
    for (final entry in contents) {
      if (entry is! Map) continue;
      if (entry['videoPrimaryInfoRenderer'] is Map) {
        primary = entry['videoPrimaryInfoRenderer'] as Map;
      }
      if (entry['videoSecondaryInfoRenderer'] is Map) {
        secondary = entry['videoSecondaryInfoRenderer'] as Map;
        final ownerNode = secondary['owner'];
        if (ownerNode is Map && ownerNode['videoOwnerRenderer'] is Map) {
          owner = ownerNode['videoOwnerRenderer'] as Map;
        }
      }
    }

    String? channelName;
    String? channelId;
    String? channelAvatar;
    String? subscriberText;
    if (owner != null) {
      channelName = ytText(owner['title']);
      channelAvatar = ytBestThumbnail(owner['thumbnail']);
      subscriberText = ytCleanCount(ytText(owner['subscriberCountText']));
      final navigation = owner['navigationEndpoint'];
      if (navigation is Map && navigation['browseEndpoint'] is Map) {
        channelId =
            (navigation['browseEndpoint'] as Map)['browseId'] as String?;
      }
    }

    final title =
        ytText(primary?['title']) ?? playback.title ?? 'Untitled video';
    final viewsText = ytCleanCount(
      ytText(
        (primary?['viewCount'] is Map
                    ? (primary!['viewCount'] as Map)['videoViewCountRenderer']
                    : null)
                is Map
            ? ((primary!['viewCount'] as Map)['videoViewCountRenderer']
                  as Map)['viewCount']
            : null,
      ),
    );
    final publishedText = ytCleanCount(
      ytText(primary?['dateText']) ?? ytText(primary?['relativeDateText']),
    );
    final description =
        ytText(secondary?['attributedDescription']) ??
        ytText(secondary?['description']) ??
        playback.shortDescription;

    final related = <YtVideo>[];
    final seen = <String>{videoId};
    final secondaryResults = watchContents?['secondaryResults'];
    if (secondaryResults is Map &&
        secondaryResults['secondaryResults'] is Map) {
      final resultsList =
          (secondaryResults['secondaryResults'] as Map)['results'];
      if (resultsList is List) {
        for (final entry in resultsList) {
          if (entry is! Map) continue;
          YtVideo? video;
          if (entry['lockupViewModel'] is Map) {
            video = YtVideo.fromLockup(entry['lockupViewModel'] as Map);
          } else if (entry['compactVideoRenderer'] is Map) {
            video = YtVideo.fromCompactVideoRenderer(
              entry['compactVideoRenderer'] as Map,
            );
          }
          if (video != null && seen.add(video.id)) related.add(video);
        }
      }
    }

    final chapters = <YtChapter>[...playback.chapters];

    final comments = <YtComment>[];
    final commentsContinuation = _commentsContinuation(next);

    final video = YtVideo(
      id: videoId,
      title: title,
      thumbnail: ytThumbnailFor(videoId),
      channelId: channelId ?? playback.channelId,
      channelName: channelName ?? playback.author,
      channelAvatar: channelAvatar,
      duration: playback.lengthSeconds != null
          ? Duration(seconds: playback.lengthSeconds!)
          : null,
      viewsText: viewsText,
      publishedText: publishedText,
      description: description,
      isLive: playback.isLive,
    );

    return YtWatchPage(
      video: video,
      playback: playback,
      channel: channelName != null
          ? YtChannel(
              id: channelId ?? '',
              name: channelName,
              avatar: channelAvatar,
              subscribersText: subscriberText,
            )
          : null,
      related: related,
      chapters: chapters,
      captions: playback.captions,
      description: description,
      publishedText: publishedText,
      viewCount: playback.viewCount,
      comments: comments,
      commentsContinuation: commentsContinuation,
    );
  }

  Future<YtPlaybackData> player(String videoId) async {
    final client = _android;
    final data = await _post('player', {
      ..._clientContext(client),
      'videoId': videoId,
      'contentCheckOk': true,
      'racyCheckOk': true,
    }, client: client);

    final status = data['playabilityStatus'];
    if (status is Map && status['status'] != null && status['status'] != 'OK') {
      final reason = status['reason']?.toString();
      throw YtException(
        reason?.isNotEmpty == true
            ? reason!
            : 'This video is not playable right now.',
      );
    }

    final streaming = data['streamingData'];
    final streams = <YtStreamOption>[];
    if (streaming is Map) {
      for (final key in ['formats', 'adaptiveFormats']) {
        final formats = streaming[key];
        if (formats is! List) continue;
        for (final format in formats) {
          if (format is! Map) continue;
          final url = format['url'];
          final itag = ytInteger(format['itag']);
          final mime = format['mimeType']?.toString() ?? '';
          if (url is! String || url.isEmpty || itag == null) continue;
          streams.add(
            YtStreamOption(
              url: url,
              itag: itag,
              mimeType: mime,
              qualityLabel: format['qualityLabel']?.toString(),
              isAudio: mime.startsWith('audio'),
              bitrate: ytInteger(format['bitrate']),
              contentLength: ytInteger(format['contentLength']),
            ),
          );
        }
      }
    }

    final details = data['videoDetails'];
    final captions = <YtCaption>[];
    final captionsNode = data['captions'];
    if (captionsNode is Map) {
      final tracklist = captionsNode['playerCaptionsTracklistRenderer'];
      if (tracklist is Map && tracklist['captionTracks'] is List) {
        for (final track in tracklist['captionTracks'] as List) {
          if (track is! Map) continue;
          final baseUrl = track['baseUrl'];
          if (baseUrl is! String) continue;
          captions.add(
            YtCaption(
              name:
                  ytText(track['name']) ??
                  track['languageCode']?.toString() ??
                  'Subtitles',
              languageCode: track['languageCode']?.toString() ?? 'en',
              url: baseUrl.contains('fmt=') ? baseUrl : '$baseUrl&fmt=vtt',
              isAutoGenerated: track['kind'] == 'asr',
            ),
          );
        }
      }
    }

    final chapters = <YtChapter>[];
    for (final map in _walkMaps(data['playerOverlays'] ?? const {})) {
      if (map['chapterRenderer'] is Map) {
        final chapter = map['chapterRenderer'] as Map;
        final title = ytText(chapter['title']);
        final startMs = ytInteger(chapter['timeRangeStartMillis']);
        if (title != null && startMs != null) {
          chapters.add(
            YtChapter(
              title: title,
              start: Duration(milliseconds: startMs),
            ),
          );
        }
      }
    }

    return YtPlaybackData(
      videoId: videoId,
      streams: streams,
      title: details is Map ? details['title']?.toString() : null,
      author: details is Map ? details['author']?.toString() : null,
      channelId: details is Map ? details['channelId']?.toString() : null,
      lengthSeconds: details is Map
          ? ytInteger(details['lengthSeconds'])
          : null,
      viewCount: details is Map ? ytInteger(details['viewCount']) : null,
      shortDescription: details is Map
          ? details['shortDescription']?.toString()
          : null,
      isLive: details is Map && details['isLiveContent'] == true,
      captions: captions,
      chapters: chapters,
    );
  }

  String? _commentsContinuation(Map<String, dynamic> next) {
    for (final map in _walkMaps(next)) {
      final panel = map['engagementPanelSectionListRenderer'];
      if (panel is! Map) continue;
      if (panel['panelIdentifier']?.toString() !=
          'engagement-panel-comments-section') {
        continue;
      }
      for (final inner in _walkMaps(panel)) {
        final renderer = inner['continuationItemRenderer'];
        if (renderer is Map) {
          final endpoint = renderer['continuationEndpoint'];
          if (endpoint is Map) {
            final command = endpoint['continuationCommand'];
            if (command is Map && command['token'] is String) {
              return command['token'] as String;
            }
          }
        }
      }
    }
    return null;
  }

  Future<YtCommentsPage> comments(
    String videoId, {
    String? continuation,
  }) async {
    String? token = continuation;
    String? totalText;
    if (token == null) {
      final next = await _post('next', {
        ..._clientContext(_web),
        'videoId': videoId,
      });
      totalText = _commentsCount(next);
      token = _commentsContinuation(next);
      if (token == null) return YtCommentsPage(totalText: totalText);
    }
    final data = await _post('next', {
      ..._clientContext(_web),
      'continuation': token,
    });
    final payloads = <String, Map>{};
    for (final map in _walkMaps(
      data['frameworkUpdates'] ?? const <String, dynamic>{},
    )) {
      final payload = map['payload'];
      if (payload is! Map) continue;
      final entity = payload['commentEntityPayload'];
      if (entity is! Map) continue;
      final properties = entity['properties'];
      final id = properties is Map ? properties['commentId'] : null;
      if (id is String) payloads[id] = entity;
      if (entity['key'] is String) payloads[entity['key'] as String] = entity;
      if (map['entityKey'] is String) {
        payloads[map['entityKey'] as String] = entity;
      }
    }

    final comments = <YtComment>[];
    final seen = <String>{};
    for (final map in _walkMaps(data)) {
      if (map['commentRenderer'] is Map) {
        final comment = _parseComment(map['commentRenderer'] as Map);
        if (comment != null && seen.add(comment.id)) comments.add(comment);
      } else if (map['commentViewModel'] is Map) {
        final viewModel = map['commentViewModel'] as Map;
        Map? payload;
        for (final key in ['commentId', 'commentKey', 'sharedKey']) {
          final value = viewModel[key];
          if (value is String && payloads.containsKey(value)) {
            payload = payloads[value];
            break;
          }
        }
        final comment = _parseCommentViewModel(viewModel, payload: payload);
        if (comment != null && seen.add(comment.id)) comments.add(comment);
      }
    }
    return YtCommentsPage(
      comments: comments,
      continuation: _findContinuation(data),
      totalText: totalText ?? _commentsCount(data),
    );
  }

  String? _commentsCount(Map<String, dynamic> data) {
    for (final map in _walkMaps(data)) {
      final header = map['commentsHeaderRenderer'];
      if (header is Map) {
        final count = ytCleanCount(ytText(header['countText']));
        if (count != null && count.isNotEmpty) return count;
      }
      final entry = map['commentsEntryPointHeaderRenderer'];
      if (entry is Map) {
        final count = ytCleanCount(ytText(entry['commentCount']));
        if (count != null && count.isNotEmpty) return count;
      }
    }
    return null;
  }

  YtComment? _parseComment(Map renderer) {
    final author = ytText(renderer['authorText']);
    final text = ytText(renderer['contentText']);
    if (author == null || text == null) return null;
    final id =
        renderer['commentId']?.toString() ??
        '${author.hashCode}-${text.hashCode}';
    final likes = ytCleanCount(ytText(renderer['voteCount']));
    final replies = ytCleanCount(ytText(renderer['replyCount']));
    return YtComment(
      id: id,
      author: author,
      text: text,
      authorAvatar: ytBestThumbnail(renderer['authorThumbnail']),
      publishedText: ytCleanCount(ytText(renderer['publishedTimeText'])),
      likeCount: likes,
      replyCount: replies,
    );
  }

  YtComment? _parseCommentViewModel(Map viewModel, {Map? payload}) {
    final comment = viewModel['comment'];
    if (comment is Map) {
      payload ??= comment['commentEntityPayload'];
    }
    if (payload is! Map) return null;
    final properties = payload['properties'];
    if (properties is! Map) return null;
    final text = ytText(properties['content']);
    final authorNode = payload['author'];
    final author =
        ytText(properties['authorButtonA11y']) ??
        ytText(authorNode is Map ? authorNode['displayName'] : null);
    if (text == null || author == null) return null;
    final toolbar = comment is Map ? comment['toolbar'] : payload['toolbar'];
    String? likes;
    if (toolbar is Map) {
      likes = ytCleanCount(
        ytText(toolbar['likeCountNotliked']) ??
            ytText(toolbar['likeCountLiked']) ??
            ytText(toolbar['likeCountA11y']),
      );
    }
    final replies = toolbar is Map
        ? ytCleanCount(ytText(toolbar['replyCount']))
        : null;
    return YtComment(
      id: viewModel['commentId']?.toString() ?? '$author-${text.hashCode}',
      author: author.replaceAll(RegExp(r',?\s*verified$'), '').trim(),
      text: text,
      authorAvatar: authorNode is Map
          ? ytBestThumbnail(
              authorNode['avatarThumbnailUrl'] is String
                  ? {
                      'thumbnails': [
                        {'url': authorNode['avatarThumbnailUrl']},
                      ],
                    }
                  : null,
            )
          : null,
      publishedText: ytCleanCount(ytText(properties['publishedTime'])),
      likeCount: likes,
      replyCount: replies,
    );
  }

  Future<int?> likeCount(String videoId) async {
    try {
      final response = await _http
          .get(
            Uri.parse(
              'https://returnyoutubedislikeapi.com/votes?videoId=$videoId',
            ),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is Map) return ytInteger(decoded['likes']);
    } catch (_) {}
    return null;
  }

  Future<({int? likes, int? dislikes})> ryd(String videoId) async {
    try {
      final response = await _http
          .get(
            Uri.parse(
              'https://returnyoutubedislikeapi.com/votes?videoId=$videoId',
            ),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return (likes: null, dislikes: null);
      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        return (
          likes: ytInteger(decoded['likes']),
          dislikes: ytInteger(decoded['dislikes']),
        );
      }
    } catch (_) {}
    return (likes: null, dislikes: null);
  }

  Future<List<YtSponsorSegment>> sponsorSegments(String videoId) async {
    const categories =
        '["sponsor","selfpromo","interaction","intro","outro","preview",'
        '"music_offtopic","filler"]';
    try {
      final uri = Uri.https('sponsor.ajay.app', '/api/skipSegments', {
        'videoID': videoId,
        'categories': categories,
      });
      final response = await _http
          .get(uri)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return const [];
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const [];
      final segments = <YtSponsorSegment>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        final segment = entry['segment'];
        if (segment is! List || segment.length < 2) continue;
        final start = (segment[0] as num?)?.toDouble();
        final end = (segment[1] as num?)?.toDouble();
        if (start == null || end == null || end <= start) continue;
        segments.add(
          YtSponsorSegment(
            start: Duration(milliseconds: (start * 1000).round()),
            end: Duration(milliseconds: (end * 1000).round()),
            category: entry['category']?.toString() ?? 'sponsor',
          ),
        );
      }
      segments.sort((a, b) => a.start.compareTo(b.start));
      return segments;
    } catch (_) {
      return const [];
    }
  }

  Future<({String? title, String? thumbnail})> deArrow(String videoId) async {
    try {
      final uri = Uri.https('sponsor.ajay.app', '/api/branding', {
        'videoID': videoId,
      });
      final response = await _http
          .get(uri)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return (title: null, thumbnail: null);
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return (title: null, thumbnail: null);
      final titles = decoded['titles'];
      String? title;
      if (titles is List && titles.isNotEmpty) {
        final first = titles.first;
        if (first is Map && first['title'] is String) {
          title = first['title'] as String;
        }
      }
      String? thumbnail;
      final thumbnails = decoded['thumbnails'];
      if (thumbnails is List && thumbnails.isNotEmpty) {
        final first = thumbnails.first;
        if (first is Map && first['timestamp'] is num) {
          final timestamp = (first['timestamp'] as num).toDouble();
          thumbnail = Uri.https(
            'dearrow-thumb.ajay.app',
            '/api/v1/getThumbnail',
            {'videoID': videoId, 'time': timestamp.toString()},
          ).toString();
        }
      }
      return (title: title, thumbnail: thumbnail);
    } catch (_) {
      return (title: null, thumbnail: null);
    }
  }
}

@immutable
class YtCommentsPage {
  const YtCommentsPage({
    this.comments = const [],
    this.continuation,
    this.totalText,
  });

  final List<YtComment> comments;
  final String? continuation;
  final String? totalText;
}
