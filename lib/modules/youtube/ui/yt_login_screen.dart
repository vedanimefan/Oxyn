import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_all/webview_all.dart';
import 'package:webview_all_android/webview_all_android.dart';

import 'package:oxyn/modules/youtube/data/yt_auth.dart';
import 'package:oxyn/modules/youtube/state/yt_auth_provider.dart';

/// Real YouTube sign-in: Google's own page loads in a WebView, the user signs
/// in with their account, and Oxyn captures the resulting youtube.com cookies.
/// No Google Cloud project or OAuth client is involved.
class YtLoginScreen extends ConsumerStatefulWidget {
  const YtLoginScreen({super.key});

  @override
  ConsumerState<YtLoginScreen> createState() => _YtLoginScreenState();
}

class _YtLoginScreenState extends ConsumerState<YtLoginScreen> {
  static const _loginUrl = 'https://m.youtube.com/';

  late final WebViewController _controller;
  Timer? _poll;
  bool _loading = true;
  int _progress = 0;
  bool _verifying = false;
  bool _capturing = false;
  bool _completed = false;
  String? _error;
  DateTime? _retryAfter;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController();
    unawaited(_start());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      await WebViewCookieManager().clearCookies();
    } catch (_) {
      // A stale webview jar is not fatal; verification still rejects it.
    }

    try {
      await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _controller.setBackgroundColor(const Color(0xFF0F0F0F));
      await _controller.setUserAgent(_loginUserAgent());
      await _enableThirdPartyCookies();
      await _controller.setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _loading = true;
                _progress = 0;
              });
            }
          },
          onProgress: (value) {
            if (mounted) setState(() => _progress = value);
          },
          onPageFinished: (url) {
            if (mounted) setState(() => _loading = false);
            unawaited(_maybeCapture(url));
          },
          onWebResourceError: (error) {
            if (!mounted || error.isForMainFrame != true) return;
            setState(() {
              _loading = false;
              _error =
                  'Could not open YouTube sign-in. Check your connection and '
                  'try again, or use the cookie option.';
            });
          },
        ),
      );
      await _controller.loadRequest(Uri.parse(_loginUrl));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'The in-app browser is unavailable on this device. Use the key '
            'button to paste a YouTube cookie instead.\n\n$error';
      });
    }

    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_pollForSession());
    });
  }

  String _loginUserAgent() {
    if (Platform.isAndroid) {
      return 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36';
    }
    if (Platform.isIOS) {
      return 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) '
          'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.6 '
          'Mobile/15E148 Safari/604.1';
    }
    return 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) '
        'Gecko/20100101 Firefox/140.0';
  }

  Future<void> _enableThirdPartyCookies() async {
    try {
      final manager = WebViewCookieManager();
      final platform = manager.platform;
      final controller = _controller.platform;
      if (platform is AndroidWebViewCookieManager &&
          controller is AndroidWebViewController) {
        await platform.setAcceptThirdPartyCookies(controller, true);
      }
    } catch (_) {
      // Third-party cookies are a convenience, not required for sign-in.
    }
  }

  Future<void> _pollForSession() async {
    if (_completed) return;
    try {
      final url = await _controller.currentUrl();
      await _maybeCapture(url);
    } catch (_) {}
  }

  Future<void> _maybeCapture(String? url) async {
    if (_completed || _capturing || url == null) return;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.host == 'accounts.google.com' ||
        !uri.host.endsWith('youtube.com')) {
      return;
    }
    final retryAfter = _retryAfter;
    if (retryAfter != null && DateTime.now().isBefore(retryAfter)) return;

    _capturing = true;
    try {
      final cookies = await _readYoutubeCookies();
      if (cookies == null) return;
      if (mounted) {
        setState(() {
          _verifying = true;
          _error = null;
        });
      }
      final account = await ref
          .read(ytAuthProvider.notifier)
          .signInWithCookies(cookies);
      if (!mounted) return;
      _completed = true;
      _poll?.cancel();
      Navigator.of(context).pop(account);
    } catch (error) {
      if (!mounted) return;
      _retryAfter = DateTime.now().add(const Duration(seconds: 8));
      setState(() {
        _verifying = false;
        _error = error.toString();
      });
    } finally {
      _capturing = false;
      if (mounted && !_completed) {
        setState(() => _verifying = false);
      }
    }
  }

  /// Reads the WebView cookie store, merges YouTube host cookies and returns a
  /// Cookie header only once a complete signed-in session is present.
  Future<String?> _readYoutubeCookies() async {
    final manager = WebViewCookieManager();
    final values = <String, String>{};
    for (final host in ['https://www.youtube.com', 'https://m.youtube.com']) {
      try {
        final cookies = await manager.getCookies(domain: Uri.parse(host));
        for (final cookie in cookies) {
          if (cookie.name.isEmpty || cookie.value.isEmpty) continue;
          values[cookie.name] = cookie.value;
        }
      } catch (_) {}
    }
    if (values.isEmpty) return null;
    final header = values.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join('; ');
    final session = YtCookieSession.parse(header);
    if (session == null || !session.isComplete) return null;
    return header;
  }

  Future<void> _pasteCookies() async {
    final cookies = await showDialog<String>(
      context: context,
      builder: (context) => const _PasteCookiesDialog(),
    );
    if (cookies == null || !mounted || _completed) return;

    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final account = await ref
          .read(ytAuthProvider.notifier)
          .signInWithCookies(cookies);
      if (!mounted) return;
      _completed = true;
      _poll?.cancel();
      Navigator.of(context).pop(account);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sign in to YouTube'),
        actions: [
          IconButton(
            tooltip: 'Use cookies instead',
            onPressed: _verifying ? null : _pasteCookies,
            icon: const Icon(Icons.key_rounded),
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                value: _progress > 0 ? _progress / 100 : null,
                minHeight: 2,
              ),
            ),
          if (_error != null)
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: Material(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(16),
                elevation: 6,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: theme.colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _error!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() => _error = null),
                        icon: Icon(
                          Icons.close_rounded,
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_verifying)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black54,
                child: Center(
                  child: Card(
                    elevation: 8,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 22,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text(
                            'Signing in to YouTube…',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Verifying your session privately on this device.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PasteCookiesDialog extends StatefulWidget {
  const _PasteCookiesDialog();

  @override
  State<_PasteCookiesDialog> createState() => _PasteCookiesDialogState();
}

class _PasteCookiesDialogState extends State<_PasteCookiesDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Use a YouTube cookie'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'If the in-app browser cannot sign in, paste the Cookie header '
            'from a signed-in youtube.com tab. It must include SAPISID and '
            'SID. The cookie is stored in the device keychain and sent only '
            'to YouTube.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            minLines: 4,
            maxLines: 8,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              hintText: 'SAPISID=…; SID=…; HSID=…',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final value = _controller.text.trim();
            if (value.isEmpty) return;
            Navigator.pop(context, value);
          },
          child: const Text('Sign in'),
        ),
      ],
    );
  }
}
