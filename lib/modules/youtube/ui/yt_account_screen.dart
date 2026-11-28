import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/modules/preferences/ui/widgets/settings_ui_components.dart';
import 'package:oxyn/modules/youtube/data/yt_auth.dart';
import 'package:oxyn/modules/youtube/state/yt_auth_provider.dart';

class YtAccountScreen extends ConsumerStatefulWidget {
  const YtAccountScreen({super.key});

  @override
  ConsumerState<YtAccountScreen> createState() => _YtAccountScreenState();
}

class _YtAccountScreenState extends ConsumerState<YtAccountScreen> {
  bool _syncing = false;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(ytAuthProvider);
    final configured = ref.read(ytAuthServiceProvider).configured;
    final theme = Theme.of(context);
    final account = auth.value;

    return AppScaffold(
      title: 'Google account',
      body: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          if (!configured)
            _SetupCard(theme: theme)
          else if (auth.isLoading && account == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (account == null)
            _SignedOutCard(theme: theme, onSignIn: () => _signIn(context))
          else ...[
            SettingsSection(
              title: 'Signed in',
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: theme.colorScheme.primaryContainer,
                        foregroundImage: account.picture != null
                            ? NetworkImage(account.picture!)
                            : null,
                        child: const Icon(Icons.person_rounded, size: 30),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              account.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (account.email.isNotEmpty)
                              Text(
                                account.email,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SettingsActionTile(
                  icon: Icons.sync_rounded,
                  title: 'Sync subscriptions',
                  subtitle: _syncing
                      ? 'Syncing from YouTube…'
                      : 'Import channels you subscribe to on YouTube',
                  onTap: _syncing ? null : () => _sync(context),
                ),
                SettingsActionTile(
                  icon: Icons.logout_rounded,
                  title: 'Sign out of Google',
                  subtitle: 'Removes the stored token from this device',
                  isDestructive: true,
                  onTap: () => _signOut(context),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: Text(
                'Your home feed uses this account. Watch later, liked videos '
                'and playlists stay local to Oxyn and are not changed on '
                'YouTube.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
          if (auth.hasError)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Text(
                auth.error.toString(),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _signIn(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _GoogleSignInDialog(),
    );
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Signed in to Google')));
    }
  }

  Future<void> _sync(BuildContext context) async {
    setState(() => _syncing = true);
    try {
      final count = await ref.read(ytAuthProvider.notifier).syncSubscriptions();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Synced $count YouTube subscriptions')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Sync failed: $error')));
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _signOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out of Google?'),
        content: const Text(
          'Personalised home and Google subscription sync stop working. '
          'Channels already synced stay in your local library.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(ytAuthProvider.notifier).signOut();
  }
}

class _SignedOutCard extends StatelessWidget {
  const _SignedOutCard({required this.theme, required this.onSignIn});

  final ThemeData theme;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.colorScheme.surfaceContainerHighest,
            ),
            child: const Icon(Icons.account_circle_rounded, size: 44),
          ),
          const SizedBox(height: 16),
          Text(
            'Personalise Oxyn',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Sign in with Google to use your YouTube subscriptions and a home '
            'feed tailored to your account. Oxyn only reads your '
            'subscriptions; it never posts, likes or changes anything on '
            'YouTube.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onSignIn,
            icon: const Icon(Icons.login_rounded),
            label: const Text('Sign in with Google'),
          ),
          const SizedBox(height: 12),
          Text(
            'Google may ask you to verify a code on another device. Access '
            'tokens are stored in the platform keychain.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SetupCard extends StatelessWidget {
  const _SetupCard({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.key_off_rounded,
            size: 40,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'Google sign-in is not configured',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Create an OAuth client of type “TVs and Limited Input devices” in '
            'the Google Cloud console, enable the YouTube Data API v3, then '
            'build Oxyn with:',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const SelectableText(
              '--dart-define=GOOGLE_OAUTH_CLIENT_ID=…\n'
              '--dart-define=GOOGLE_OAUTH_CLIENT_SECRET=…',
              style: TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Add your Google account as a test user while the OAuth consent '
            'screen is in testing mode.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _GoogleSignInDialog extends ConsumerStatefulWidget {
  const _GoogleSignInDialog();

  @override
  ConsumerState<_GoogleSignInDialog> createState() =>
      _GoogleSignInDialogState();
}

class _GoogleSignInDialogState extends ConsumerState<_GoogleSignInDialog> {
  YtDeviceCode? _code;
  String? _error;
  bool _starting = true;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final code = await ref.read(ytAuthProvider.notifier).beginDeviceSignIn();
      if (!mounted) return;
      setState(() {
        _code = code;
        _starting = false;
      });
      unawaited(_wait(code));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _wait(YtDeviceCode code) async {
    try {
      await ref.read(ytAuthProvider.notifier).completeDeviceSignIn(code);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = _code;
    return AlertDialog(
      title: const Text('Sign in with Google'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_starting)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (code != null) ...[
            const Text('Enter this code on Google’s device page:'),
            const SizedBox(height: 12),
            SelectableText(
              code.userCode,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: 4,
              ),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => launchUrl(
                Uri.parse(code.verificationUrl),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new_rounded),
              label: Text(code.verificationUrl),
            ),
            const SizedBox(height: 8),
            const Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Text('Waiting for approval…'),
              ],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: _start, child: const Text('Try again')),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
