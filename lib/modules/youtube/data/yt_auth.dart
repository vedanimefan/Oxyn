import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'package:oxyn/core/utils/env.dart';

class YtAuthException implements Exception {
  YtAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

@immutable
class YtAccount {
  const YtAccount({required this.name, required this.email, this.picture});

  final String name;
  final String email;
  final String? picture;

  Map<String, dynamic> toJson() => {
    'name': name,
    'email': email,
    'picture': picture,
  };

  factory YtAccount.fromJson(Map<String, dynamic> json) => YtAccount(
    name: (json['name'] as String?)?.trim().isNotEmpty == true
        ? json['name'] as String
        : 'Google account',
    email: json['email'] as String? ?? '',
    picture: json['picture'] as String?,
  );
}

class YtDeviceCode {
  const YtDeviceCode({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUrl,
    required this.expiresAt,
    required this.interval,
  });

  final String deviceCode;
  final String userCode;
  final String verificationUrl;
  final DateTime expiresAt;
  final Duration interval;
}

class _YtTokens {
  const _YtTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt.millisecondsSinceEpoch,
  };

  factory _YtTokens.fromJson(Map<String, dynamic> json) => _YtTokens(
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String,
    expiresAt: DateTime.fromMillisecondsSinceEpoch(
      (json['expiresAt'] as num?)?.toInt() ?? 0,
    ),
  );
}

/// Google OAuth device-code sign-in and token storage.
///
/// Users create an OAuth client of type "TVs and Limited Input devices" in the
/// Google Cloud console and pass its ID and secret as build defines. Tokens are
/// kept in the platform keychain, never in shared preferences.
class YtAuthService {
  YtAuthService({http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final http.Client _http;
  static const _storage = FlutterSecureStorage();
  static const _tokensKey = 'oxyn_google_tokens';
  static const _accountKey = 'oxyn_google_account';

  static const _scope =
      'openid email profile https://www.googleapis.com/auth/youtube.readonly';

  static const _deviceCodeUrl = 'https://oauth2.googleapis.com/device/code';
  static const _tokenUrl = 'https://oauth2.googleapis.com/token';
  static const _userInfoUrl =
      'https://openidconnect.googleapis.com/v1/userinfo';

  bool get configured =>
      Env.GOOGLE_OAUTH_CLIENT_ID.trim().isNotEmpty &&
      Env.GOOGLE_OAUTH_CLIENT_SECRET.trim().isNotEmpty;

  Future<YtAccount?> loadAccount() async {
    if (!configured) return null;
    final raw = await _storage.read(key: _accountKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return YtAccount.fromJson(decoded.cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  Future<YtDeviceCode> begin() async {
    _ensureConfigured();
    final response = await _http
        .post(
          Uri.parse(_deviceCodeUrl),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'client_id': Env.GOOGLE_OAUTH_CLIENT_ID, 'scope': _scope},
        )
        .timeout(const Duration(seconds: 20));
    final data = _decode(response, 'Could not start Google sign-in.');
    final deviceCode = data['device_code'] as String?;
    final userCode = data['user_code'] as String?;
    final verificationUrl =
        (data['verification_url'] ?? data['verification_uri']) as String?;
    if (deviceCode == null || userCode == null || verificationUrl == null) {
      throw YtAuthException('Google returned an incomplete sign-in response.');
    }
    final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 1800;
    final interval = (data['interval'] as num?)?.toInt() ?? 5;
    return YtDeviceCode(
      deviceCode: deviceCode,
      userCode: userCode,
      verificationUrl: verificationUrl,
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
      interval: Duration(seconds: interval.clamp(1, 60)),
    );
  }

  /// Polls Google until the user approves the code, it expires or is denied.
  Future<YtAccount> poll(YtDeviceCode code) async {
    _ensureConfigured();
    var interval = code.interval;
    var tokens = await _loadTokens();

    while (DateTime.now().isBefore(code.expiresAt)) {
      await Future<void>.delayed(interval);
      final response = await _http
          .post(
            Uri.parse(_tokenUrl),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {
              'client_id': Env.GOOGLE_OAUTH_CLIENT_ID,
              'client_secret': Env.GOOGLE_OAUTH_CLIENT_SECRET,
              'device_code': code.deviceCode,
              'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
            },
          )
          .timeout(const Duration(seconds: 20));
      final data = _decode(
        response,
        'Google sign-in failed.',
        allowErrors: true,
      );
      final error = data['error'] as String?;
      if (error == 'authorization_pending') continue;
      if (error == 'slow_down') {
        interval += const Duration(seconds: 5);
        continue;
      }
      if (error == 'access_denied') {
        throw YtAuthException('Google sign-in was cancelled.');
      }
      if (error == 'expired_token') {
        throw YtAuthException('The sign-in code expired. Try again.');
      }
      if (error != null) {
        throw YtAuthException(
          data['error_description']?.toString() ?? 'Google sign-in failed.',
        );
      }
      final accessToken = data['access_token'] as String?;
      if (accessToken == null) {
        throw YtAuthException('Google did not return an access token.');
      }
      final refreshToken =
          data['refresh_token'] as String? ?? tokens?.refreshToken;
      if (refreshToken == null) {
        throw YtAuthException(
          'Google did not return a refresh token. Remove Oxyn from your '
          'Google account permissions and try again.',
        );
      }
      final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;
      tokens = _YtTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
      );
      await _saveTokens(tokens);
      final account = await _accountFor(tokens.accessToken);
      await _storage.write(
        key: _accountKey,
        value: jsonEncode(account.toJson()),
      );
      return account;
    }
    throw YtAuthException('The sign-in code expired. Try again.');
  }

  Future<String?> accessToken() async {
    if (!configured) return null;
    final tokens = await _loadTokens();
    if (tokens == null) return null;
    if (tokens.expiresAt.isAfter(
      DateTime.now().add(const Duration(minutes: 1)),
    )) {
      return tokens.accessToken;
    }
    try {
      final response = await _http
          .post(
            Uri.parse(_tokenUrl),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {
              'client_id': Env.GOOGLE_OAUTH_CLIENT_ID,
              'client_secret': Env.GOOGLE_OAUTH_CLIENT_SECRET,
              'refresh_token': tokens.refreshToken,
              'grant_type': 'refresh_token',
            },
          )
          .timeout(const Duration(seconds: 20));
      final data = _decode(response, 'Could not refresh Google sign-in.');
      final accessToken = data['access_token'] as String?;
      if (accessToken == null) throw YtAuthException('No access token.');
      final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;
      final refreshed = _YtTokens(
        accessToken: accessToken,
        refreshToken: data['refresh_token'] as String? ?? tokens.refreshToken,
        expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
      );
      await _saveTokens(refreshed);
      return refreshed.accessToken;
    } catch (_) {
      await signOut();
      return null;
    }
  }

  Future<void> signOut() async {
    await _storage.delete(key: _tokensKey);
    await _storage.delete(key: _accountKey);
  }

  void dispose() => _http.close();

  Future<YtAccount> _accountFor(String accessToken) async {
    try {
      final response = await _http
          .get(
            Uri.parse(_userInfoUrl),
            headers: {'Authorization': 'Bearer $accessToken'},
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map) {
          final name = (data['name'] ?? data['given_name'])?.toString();
          final email = data['email']?.toString() ?? '';
          final picture = data['picture']?.toString();
          if (name != null && name.trim().isNotEmpty) {
            return YtAccount(name: name, email: email, picture: picture);
          }
        }
      }
    } catch (_) {}
    return const YtAccount(name: 'Google account', email: '');
  }

  Future<_YtTokens?> _loadTokens() async {
    final raw = await _storage.read(key: _tokensKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return _YtTokens.fromJson(decoded.cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveTokens(_YtTokens tokens) =>
      _storage.write(key: _tokensKey, value: jsonEncode(tokens.toJson()));

  Map<String, dynamic> _decode(
    http.Response response,
    String fallback, {
    bool allowErrors = false,
  }) {
    Map<String, dynamic>? data;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) data = decoded.cast<String, dynamic>();
    } catch (_) {}
    if (allowErrors) return data ?? {'error': fallback};
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw YtAuthException(
        data?['error_description']?.toString() ??
            data?['error']?.toString() ??
            fallback,
      );
    }
    if (data == null) throw YtAuthException(fallback);
    return data;
  }

  void _ensureConfigured() {
    if (!configured) {
      throw YtAuthException(
        'Google sign-in is not configured. Build Oxyn with '
        'GOOGLE_OAUTH_CLIENT_ID and GOOGLE_OAUTH_CLIENT_SECRET.',
      );
    }
  }
}
