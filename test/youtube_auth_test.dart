import 'package:flutter_test/flutter_test.dart';
import 'package:oxyn/modules/youtube/data/yt_auth.dart';

void main() {
  group('YouTube cookie session', () {
    test('parses a browser Cookie header and ignores attributes', () {
      final session = YtCookieSession.parse(
        'Cookie: SAPISID=secret-value; SID=account-value; '
        'VISITOR_INFO1_LIVE=visitor;\nPREF=lang=en; Path=/; Secure; HttpOnly',
      );
      expect(session, isNotNull);
      expect(session!.cookies['SAPISID'], 'secret-value');
      expect(session.cookies['SID'], 'account-value');
      expect(session.cookies.containsKey('Path'), isFalse);
      expect(session.cookies.containsKey('HttpOnly'), isFalse);
      expect(session.sapisid, 'secret-value');
      expect(session.isComplete, isTrue);

      final restored = YtCookieSession.parse(session.header);
      expect(restored!.isComplete, isTrue);
      expect(restored.cookies['VISITOR_INFO1_LIVE'], 'visitor');
    });

    test('requires both a signature cookie and an account cookie', () {
      final sapisidOnly = YtCookieSession.parse('SAPISID=secret-value');
      expect(sapisidOnly!.isComplete, isFalse);
      final apisidOnly = YtCookieSession.parse('APISID=secret-value');
      expect(apisidOnly!.isComplete, isFalse);
      final complete = YtCookieSession.parse(
        '__Secure-3PAPISID=secret; __Secure-3PSID=account',
      );
      expect(complete!.isComplete, isTrue);
      expect(YtCookieSession.parse('   '), isNull);
    });

    test('builds the SAPISIDHASH header YouTube expects', () {
      final session = YtCookieSession.parse('SAPISID=abc123; SID=account');
      final header = session!.authorizationHeader(
        at: DateTime.fromMillisecondsSinceEpoch(1700000000000, isUtc: true),
      );
      expect(
        header,
        'SAPISIDHASH 1700000000_'
        '9e5071f149fc514366f78b22d1a169786d40ed32',
      );
    });

    test('rejects a pasted value without a usable session', () async {
      final service = YtAuthService();
      await expectLater(
        service.signInWithCookies('PREF=lang=en'),
        throwsA(isA<YtAuthException>()),
      );
      service.dispose();
    });
  });

  test('YouTube account round-trips through JSON', () {
    const account = YtAccount(
      name: 'Ada Lovelace',
      email: 'ada@example.test',
      picture: 'https://example.test/avatar.jpg',
    );
    final restored = YtAccount.fromJson(account.toJson());
    expect(restored.name, account.name);
    expect(restored.email, account.email);
    expect(restored.picture, account.picture);
  });

  test('missing profile name falls back safely', () {
    final account = YtAccount.fromJson({'email': 'test@example.test'});
    expect(account.name, 'YouTube account');
    expect(account.email, 'test@example.test');
  });

  test('active brand channel round-trips and drives the header identity', () {
    const account = YtAccount(
      name: 'Ada Lovelace',
      email: 'ada@example.test',
      pageId: '123456789012345',
      channelName: 'Ada Makes',
      channelPicture: 'https://example.test/channel.jpg',
    );
    expect(account.displayName, 'Ada Makes');
    expect(account.displayPicture, 'https://example.test/channel.jpg');

    final restored = YtAccount.fromJson(account.toJson());
    expect(restored.pageId, '123456789012345');
    expect(restored.displayName, 'Ada Makes');
  });

  test('parses brand channels from the account switcher payload', () {
    final channels = YtAuthService.parseAccountChannels({
      'actions': [
        {
          'getAccountSwitcherEndpoint': {
            'data': {
              'actions': [
                {
                  'accountItem': {
                    'accountName': {
                      'runs': [
                        {'text': 'Ada Makes'},
                      ],
                    },
                    'channelHandle': {
                      'runs': [
                        {'text': 'Ada Makes (@adamakes)'},
                      ],
                    },
                    'accountPhoto': {
                      'thumbnails': [
                        {'url': 'https://example.test/ada.jpg'},
                      ],
                    },
                    'supportedTokens': [
                      {
                        'pageIdToken': {'pageId': '123456789012345'},
                      },
                    ],
                  },
                },
              ],
            },
          },
        },
      ],
    });
    expect(channels, hasLength(1));
    expect(channels.single.pageId, '123456789012345');
    expect(channels.single.name, 'Ada Makes');
    expect(channels.single.handle, '@adamakes');
    expect(channels.single.picture, 'https://example.test/ada.jpg');
  });
}
