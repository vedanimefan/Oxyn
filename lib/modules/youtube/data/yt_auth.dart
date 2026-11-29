import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../models/yt_models.dart';

class YtAuthException implements Exception {
  YtAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

@immutable
class YtAccount {
  const YtAccount({
    required this.name,
    required this.email,
    this.picture,
    this.pageId = '',
    this.channelName = '',
    this.channelPicture,
  });

  final String name;
  final String email;
  final String? picture;

  /// Active brand channel. Empty means the login's main channel.
  final String pageId;
  final String channelName;
  final String? channelPicture;

  String get displayName => channelName.trim().isNotEmpty ? channelName : name;

  String? get displayPicture =>
      pageId.trim().isNotEmpty ? channelPicture : picture;

  YtAccount copyWith({
    String? name,
    String? email,
    String? picture,
    String? pageId,
    String? channelName,
    String? channelPicture,
  }) => YtAccount(
    name: name ?? this.name,
    email: email ?? this.email,
    picture: picture ?? this.picture,
    pageId: pageId ?? this.pageId,
    channelName: channelName ?? this.channelName,
    channelPicture: channelPicture ?? this.channelPicture,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'email': email,
    'picture': picture,
    'pageId': pageId,
    'channelName': channelName,
    'channelPicture': channelPicture,
  };

  factory YtAccount.fromJson(Map<String, dynamic> json) => YtAccount(
    name: (json['name'] as String?)?.trim().isNotEmpty == true
        ? json['name'] as String
        : 'YouTube account',
    email: json['email'] as String? ?? '',
    picture: json['picture'] as String?,
    pageId: json['pageId'] as String? ?? '',
    channelName: json['channelName'] as String? ?? '',
    channelPicture: json['channelPicture'] as String?,
  );
}

/// A channel the signed-in Google account can act as.
///
/// YouTube calls brand accounts "channels"; they share one cookie jar but are
/// selected per request with `X-Goog-PageId`.
@immutable
class YtAccountChannel {
  const YtAccountChannel({
    required this.pageId,
    required this.name,
    this.handle,
    this.picture,
  });

  final String pageId;
  final String name;
  final String? handle;
  final String? picture;

  bool get isMain => pageId.isEmpty;
}

/// A YouTube browser session, stored as the same cookie jar a browser sends.
///
/// Signing in happens in a WebView on YouTube's own page, so Oxyn never sees a
/// Google password and does not need an OAuth client. Requests to YouTube are
/// authenticated with the captured cookies plus the `SAPISIDHASH` header that
/// youtube.com itself uses.
@immutable
class YtCookieSession {
  const YtCookieSession(this.cookies);

  final Map<String, String> cookies;

  static const _authorizationOrigin = 'https://www.youtube.com';

  static const _ignored = {
    'path',
    'domain',
    'expires',
    'max-age',
    'secure',
    'httponly',
    'samesite',
  };

  static YtCookieSession? parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final cleaned = text
        .replaceFirst(RegExp(r'^cookie\s*:', caseSensitive: false), '')
        .replaceAll(RegExp(r'[\r\n]+'), ';');
    final values = <String, String>{};
    for (final part in cleaned.split(';')) {
      final pair = part.trim();
      final separator = pair.indexOf('=');
      if (separator <= 0) continue;
      final name = pair.substring(0, separator).trim();
      final value = pair.substring(separator + 1).trim();
      if (name.isEmpty || _ignored.contains(name.toLowerCase())) continue;
      if (!RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$").hasMatch(name)) {
        continue;
      }
      values[name] = value;
    }
    if (values.isEmpty) return null;
    return YtCookieSession(values);
  }

  String get header =>
      cookies.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');

  String? get sapisid =>
      _nonEmpty(cookies['SAPISID']) ??
      _nonEmpty(cookies['__Secure-3PAPISID']) ??
      _nonEmpty(cookies['APISID']);

  String? get sid =>
      _nonEmpty(cookies['SID']) ??
      _nonEmpty(cookies['__Secure-3PSID']) ??
      _nonEmpty(cookies['__Secure-1PSID']);

  /// A usable session needs both the signature cookie and an account cookie.
  bool get isComplete => sapisid != null && sid != null;

  /// `SAPISIDHASH <unix seconds>_<sha1(ts SP SAPISID SP origin)>`.
  ///
  /// This is the header the YouTube website sends on its own authenticated
  /// InnerTube calls. [at] is injectable so the signature can be tested.
  String? authorizationHeader({
    DateTime? at,
    String origin = _authorizationOrigin,
  }) {
    final key = sapisid;
    if (key == null) return null;
    final timestamp =
        (at ?? DateTime.now()).millisecondsSinceEpoch ~/
        Duration.millisecondsPerSecond;
    final digest = sha1
        .convert(utf8.encode('$timestamp $key $origin'))
        .toString();
    return 'SAPISIDHASH ${timestamp}_$digest';
  }

  static String? _nonEmpty(String? value) =>
      value == null || value.trim().isEmpty ? null : value;
}

/// YouTube session storage and authenticated InnerTube identity lookup.
///
/// Cookies live in the platform keychain/keystore, never in shared preferences,
/// and are only ever sent back to YouTube's own endpoints. Sign-out removes
/// them from the device.
class YtAuthService {
  YtAuthService({http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final http.Client _http;
  String _activePageId = '';
  static const _storage = FlutterSecureStorage();
  static const _sessionKey = 'oxyn_youtube_session';
  static const _accountKey = 'oxyn_youtube_account';
  static const _legacyTokensKey = 'oxyn_google_tokens';
  static const _legacyAccountKey = 'oxyn_google_account';

  static const _clientVersion = '2.20261123.08.00';
  static const _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) '
      'Gecko/20100101 Firefox/140.0';

  Future<YtAccount?> loadAccount() async {
    final session = await _loadSession();
    if (session == null || !session.isComplete) return null;
    final raw = await _storage.read(key: _accountKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final account = YtAccount.fromJson(decoded.cast<String, dynamic>());
      _activePageId = account.pageId;
      return account;
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasSession() async {
    final session = await _loadSession();
    return session?.isComplete == true;
  }

  Future<YtCookieSession?> _loadSession() async {
    final raw = await _storage.read(key: _sessionKey);
    if (raw == null) return null;
    // Current builds store the Cookie header directly. Accept the older JSON
    // map shape as well so an interrupted update cannot strand a session.
    if (raw.trimLeft().startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final cookies = decoded.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          );
          if (cookies.isNotEmpty) return YtCookieSession(cookies);
        }
      } catch (_) {}
    }
    return YtCookieSession.parse(raw);
  }

  Future<Map<String, String>?> sessionHeaders() async {
    final session = await _loadSession();
    if (session == null || !session.isComplete) return null;
    final headers = <String, String>{'Cookie': session.header};
    final authorization = session.authorizationHeader();
    if (authorization != null) {
      headers['Authorization'] = authorization;
    }
    if (_activePageId.trim().isNotEmpty) {
      headers['X-Goog-PageId'] = _activePageId;
    }
    return headers;
  }

  Future<YtAccount> signInWithCookies(String rawCookies) async {
    final session = YtCookieSession.parse(rawCookies);
    if (session == null || !session.isComplete) {
      throw YtAuthException(
        'That did not contain a complete YouTube session. Sign in first, '
        'then copy the Cookie header from youtube.com.',
      );
    }

    final account = await _fetchAccount(session);
    await _storage.write(key: _sessionKey, value: session.header);
    await _storage.write(key: _accountKey, value: jsonEncode(account.toJson()));
    _activePageId = '';
    await _storage.delete(key: _legacyTokensKey);
    await _storage.delete(key: _legacyAccountKey);
    return account;
  }

  Future<void> signOut() async {
    _activePageId = '';
    await _storage.delete(key: _sessionKey);
    await _storage.delete(key: _accountKey);
    await _storage.delete(key: _legacyTokensKey);
    await _storage.delete(key: _legacyAccountKey);
  }

  /// Persists the channel selected in the Home header. Cookies are shared, so
  /// only the page id and display identity change.
  Future<YtAccount> setActiveChannel(
    YtAccount account,
    YtAccountChannel channel,
  ) async {
    final next = YtAccount(
      name: account.name,
      email: account.email,
      picture: account.picture,
      pageId: channel.pageId,
      channelName: channel.name,
      channelPicture: channel.picture,
    );
    await _storage.write(key: _accountKey, value: jsonEncode(next.toJson()));
    _activePageId = channel.pageId;
    return next;
  }

  /// Main channel plus every brand channel available to this login.
  Future<List<YtAccountChannel>> accountChannels(YtAccount account) async {
    final main = YtAccountChannel(
      pageId: '',
      name: account.name,
      picture: account.picture,
    );
    final session = await _loadSession();
    if (session == null || !session.isComplete) return [main];

    for (final origin in const [
      'https://www.youtube.com',
      'https://music.youtube.com',
    ]) {
      try {
        final brands = await _fetchAccountChannels(origin, session);
        if (brands.isEmpty) continue;
        final seen = <String>{''};
        return [main, ...brands.where((channel) => seen.add(channel.pageId))];
      } catch (_) {
        // Try the other YouTube host; the switcher is present on both.
      }
    }
    return [main];
  }

  Future<List<YtAccountChannel>> _fetchAccountChannels(
    String origin,
    YtCookieSession session,
  ) async {
    final authorization = session.authorizationHeader(origin: origin);
    if (authorization == null) return const [];
    final response = await _http
        .get(
          Uri.parse('$origin/getAccountSwitcherEndpoint'),
          headers: {
            'User-Agent': _userAgent,
            'X-YouTube-Client-Name': '1',
            'X-YouTube-Client-Version': _clientVersion,
            'X-Origin': origin,
            'Referer': '$origin/',
            'X-Goog-AuthUser': '0',
            'Cookie': session.header,
            'Authorization': authorization,
          },
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return const [];
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    final start = text.indexOf('{');
    if (start < 0) return const [];
    final decoded = jsonDecode(text.substring(start));
    if (decoded is! Map) return const [];
    final root = decoded['data'] is Map
        ? (decoded['data'] as Map).cast<String, dynamic>()
        : decoded.cast<String, dynamic>();
    return parseAccountChannels(root);
  }

  /// Extracts brand-channel rows from `getAccountSwitcherEndpoint`.
  /// Visible for tests so the nested response shape stays covered.
  @visibleForTesting
  static List<YtAccountChannel> parseAccountChannels(Map root) {
    final channels = <YtAccountChannel>[];
    final seen = <String>{};
    for (final map in _walkStatic(root)) {
      final item = map['accountItem'];
      if (item is! Map) continue;
      final pageId = _pageIdOf(item);
      if (pageId == null || pageId.isEmpty || !seen.add(pageId)) continue;
      final name = ytText(item['accountName'])?.trim();
      if (name == null || name.isEmpty) continue;
      channels.add(
        YtAccountChannel(
          pageId: pageId,
          name: name,
          handle: _handleOf(item),
          picture: ytBestThumbnail(item['accountPhoto']),
        ),
      );
    }
    return channels;
  }

  static String? _pageIdOf(Map item) {
    final direct = item['pageId']?.toString();
    if (direct != null && direct.trim().isNotEmpty) return direct.trim();
    final tokens = item['supportedTokens'];
    if (tokens is List) {
      for (final token in tokens) {
        if (token is! Map) continue;
        final pageToken = token['pageIdToken'];
        if (pageToken is Map) {
          final pageId = pageToken['pageId']?.toString().trim();
          if (pageId != null && pageId.isNotEmpty) return pageId;
        }
        final pageId = token['pageId']?.toString().trim();
        if (pageId != null && pageId.isNotEmpty) return pageId;
      }
    }
    return null;
  }

  static String? _handleOf(Map item) {
    final raw = item['channelHandle'];
    if (raw == null) return null;
    final match = RegExp(r'@[\w.\-·]{1,39}');
    final hit = match.firstMatch(jsonEncode(raw));
    return hit?.group(0);
  }

  static Iterable<Map> _walkStatic(dynamic node) sync* {
    if (node is Map) {
      yield node;
      for (final value in node.values) {
        yield* _walkStatic(value);
      }
    } else if (node is List) {
      for (final value in node) {
        yield* _walkStatic(value);
      }
    }
  }

  void dispose() => _http.close();

  /// Authenticated `account/account_menu` call: proves the cookies are
  /// accepted and returns the channel name, Google email and avatar.
  Future<YtAccount> _fetchAccount(YtCookieSession session) async {
    final authorization = session.authorizationHeader();
    if (authorization == null) {
      throw YtAuthException(
        'The YouTube session is missing its sign-in cookie.',
      );
    }
    final uri = Uri.https(
      'www.youtube.com',
      '/youtubei/v1/account/account_menu',
      {'prettyPrint': 'false'},
    );
    final http.Response response;
    try {
      response = await _http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': _userAgent,
              'X-YouTube-Client-Name': '1',
              'X-YouTube-Client-Version': _clientVersion,
              'X-Origin': 'https://www.youtube.com',
              'Referer': 'https://www.youtube.com/',
              'X-Goog-AuthUser': '0',
              'Cookie': session.header,
              'Authorization': authorization,
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB',
                  'clientVersion': _clientVersion,
                  'platform': 'DESKTOP',
                  'hl': 'en',
                  'gl': 'US',
                },
              },
            }),
          )
          .timeout(const Duration(seconds: 20));
    } catch (error) {
      throw YtAuthException(
        'Could not reach YouTube to verify sign-in: $error',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw YtAuthException(
        'YouTube rejected that session. Sign in again and try once more.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw YtAuthException(
        'YouTube could not verify the session (${response.statusCode}).',
      );
    }

    Map<String, dynamic>? data;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map) data = decoded.cast<String, dynamic>();
    } catch (_) {}
    if (data == null) {
      throw YtAuthException('YouTube returned an unreadable sign-in response.');
    }
    if (_loggedIn(data) == false) {
      throw YtAuthException('The YouTube session is no longer signed in.');
    }

    final header = _accountHeader(data);
    if (header == null && _loggedIn(data) != true) {
      throw YtAuthException(
        'YouTube did not accept that session. Sign in again and retry.',
      );
    }
    final name = header == null ? null : ytText(header['accountName']);
    final email = header == null ? null : ytText(header['email']);
    final picture = header == null
        ? null
        : ytBestThumbnail(header['accountPhoto']);
    return YtAccount(
      name: name?.trim().isNotEmpty == true ? name!.trim() : 'YouTube account',
      email: email?.trim() ?? '',
      picture: picture,
    );
  }

  Map? _accountHeader(Map<String, dynamic> data) {
    Map? fallback;
    for (final map in _walkMaps(data)) {
      final active = map['activeAccountHeaderRenderer'];
      if (active is Map) return active;
      final header = map['accountHeader'];
      if (header is Map && _hasName(header)) {
        fallback ??= header;
      }
      final item = map['accountItemRenderer'];
      if (item is Map && item['isSelected'] == true && _hasName(item)) {
        fallback ??= item;
      }
    }
    if (fallback != null) return fallback;
    for (final map in _walkMaps(data)) {
      final item = map['accountItemRenderer'];
      if (item is Map && _hasName(item)) return item;
    }
    return null;
  }

  bool _hasName(Map node) =>
      ytText(node['accountName'])?.trim().isNotEmpty == true;

  bool? _loggedIn(Map<String, dynamic> data) {
    final context = data['responseContext'];
    if (context is! Map) return null;
    final services = context['serviceTrackingParams'];
    if (services is! List) return null;
    for (final service in services) {
      if (service is! Map) continue;
      final params = service['params'];
      if (params is! List) continue;
      for (final param in params) {
        if (param is! Map || param['key'] != 'logged_in') continue;
        if (param['value'] == '1') return true;
        if (param['value'] == '0') return false;
      }
    }
    return null;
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
}
