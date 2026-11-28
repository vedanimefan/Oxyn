import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/yt_models.dart';
import 'yt_auth.dart';

/// Minimal YouTube Data API v3 client for the signed-in user's subscriptions.
///
/// Browsing and playback stay on InnerTube; the Data API is only used where it
/// has a stable, documented OAuth endpoint.
class YtGoogleClient {
  YtGoogleClient({required this.accessToken, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final Future<String?> Function() accessToken;
  final http.Client _http;

  Future<List<YtChannel>> subscriptions() async {
    final token = await accessToken();
    if (token == null) {
      throw YtAuthException('Sign in with Google to sync subscriptions.');
    }

    final channels = <YtChannel>[];
    String? pageToken;
    do {
      final uri = Uri.https('www.googleapis.com', '/youtube/v3/subscriptions', {
        'part': 'snippet',
        'mine': 'true',
        'maxResults': '50',
        'order': 'alphabetical',
        if (pageToken != null) 'pageToken': pageToken,
      });
      final response = await _http
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 401) {
        throw YtAuthException('Google sign-in expired. Sign in again.');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw YtAuthException(
          'Could not load YouTube subscriptions (${response.statusCode}).',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) break;
      final items = decoded['items'];
      if (items is List) {
        for (final item in items.whereType<Map>()) {
          final snippet = item['snippet'];
          if (snippet is! Map) continue;
          final resource = snippet['resourceId'];
          final channelId = resource is Map ? resource['channelId'] : null;
          final title = snippet['title'];
          if (channelId is! String || title is! String) continue;
          channels.add(
            YtChannel(
              id: channelId,
              name: title,
              avatar: _bestThumbnail(snippet['thumbnails']),
              description: snippet['description'] as String?,
            ),
          );
        }
      }
      pageToken = decoded['nextPageToken'] as String?;
    } while (pageToken != null && channels.length < 1000);

    final seen = <String>{};
    return channels.where((channel) => seen.add(channel.id)).toList();
  }

  /// Signed-in home activity. This is the fallback when YouTube's web home
  /// feed does not accept the OAuth token.
  Future<List<YtVideo>> homeVideos() async {
    final token = await accessToken();
    if (token == null) return const [];
    final uri = Uri.https('www.googleapis.com', '/youtube/v3/activities', {
      'part': 'snippet,contentDetails',
      'mine': 'true',
      'home': 'true',
      'maxResults': '30',
    });
    final response = await _http
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) return const [];
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return const [];
    final items = decoded['items'];
    if (items is! List) return const [];

    final videos = <YtVideo>[];
    final seen = <String>{};
    for (final item in items.whereType<Map>()) {
      final snippet = item['snippet'];
      final details = item['contentDetails'];
      if (snippet is! Map || details is! Map) continue;
      final videoId =
          (details['videoId'] ??
                  (details['upload'] is Map
                      ? (details['upload'] as Map)['videoId']
                      : null) ??
                  (details['playlistItem'] is Map
                      ? ((details['playlistItem'] as Map)['resourceId'] is Map
                            ? ((details['playlistItem'] as Map)['resourceId']
                                  as Map)['videoId']
                            : null)
                      : null))
              ?.toString();
      final title = snippet['title'] as String?;
      if (videoId == null || title == null || !seen.add(videoId)) continue;
      videos.add(
        YtVideo(
          id: videoId,
          title: title,
          thumbnail: _bestThumbnail(snippet['thumbnails']),
          channelName: snippet['channelTitle'] as String?,
          channelId: snippet['channelId'] as String?,
          publishedText: snippet['publishedAt'] as String?,
        ),
      );
    }
    return videos;
  }

  String? _bestThumbnail(dynamic node) {
    if (node is! Map) return null;
    for (final key in ['high', 'medium', 'default']) {
      final entry = node[key];
      if (entry is Map && entry['url'] is String) {
        return entry['url'] as String;
      }
    }
    return null;
  }
}
