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
}
