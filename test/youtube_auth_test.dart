import 'package:flutter_test/flutter_test.dart';
import 'package:oxyn/modules/youtube/data/yt_auth.dart';

void main() {
  test('Google account round-trips through JSON', () {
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
    expect(account.name, 'Google account');
    expect(account.email, 'test@example.test');
  });

  test('unconfigured client reports configuration instead of signing in', () {
    final service = YtAuthService();
    expect(service.configured, isFalse);
    expect(() => service.begin(), throwsA(isA<YtAuthException>()));
    service.dispose();
  });
}
