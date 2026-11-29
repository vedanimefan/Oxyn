import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:webview_all/webview_all.dart';

import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/modules/preferences/ui/widgets/settings_ui_components.dart';
import 'package:oxyn/modules/youtube/data/yt_auth.dart';
import 'package:oxyn/modules/youtube/state/yt_auth_provider.dart';
import 'package:oxyn/modules/youtube/state/yt_providers.dart';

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
    final theme = Theme.of(context);
    final account = auth.value;

    return AppScaffold(
      title: 'YouTube account',
      body: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          if (auth.isLoading && account == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (account == null)
            _SignedOutCard(theme: theme, onSignIn: () => _signIn(context))
          else
            ..._signedIn(context, theme, account),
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

  List<Widget> _signedIn(
    BuildContext context,
    ThemeData theme,
    YtAccount account,
  ) {
    return [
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
                  foregroundImage: account.displayPicture != null
                      ? NetworkImage(account.displayPicture!)
                      : null,
                  child: const Icon(Icons.person_rounded, size: 30),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.displayName,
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
            title: 'Sync from YouTube',
            subtitle: _syncing
                ? 'Syncing from YouTube…'
                : 'Import subscriptions, liked videos and Watch Later',
            onTap: _syncing ? null : () => _sync(context),
          ),
          SettingsActionTile(
            icon: Icons.logout_rounded,
            title: 'Sign out of YouTube',
            subtitle: 'Removes the saved session from this device',
            isDestructive: true,
            onTap: () => _signOut(context),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
        child: Text(
          'Your personalised home feed uses this YouTube session. Sync pulls '
          'subscriptions, liked videos and Watch Later into Oxyn. Syncing is '
          'read-only and never changes your YouTube account.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    ];
  }

  Future<void> _signIn(BuildContext context) async {
    final account = await context.push<YtAccount>('/settings/youtube-login');
    if (account != null && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Signed in as ${account.name}')));
    }
  }

  Future<void> _sync(BuildContext context) async {
    setState(() => _syncing = true);
    try {
      final counts = await ref.read(ytAuthProvider.notifier).syncYouTube();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Synced ${counts.subscriptions} subscriptions, '
            '${counts.liked} likes and ${counts.watchLater} Watch Later '
            'videos',
          ),
        ),
      );
      ref.invalidate(ytHomeProvider);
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
        title: const Text('Sign out of YouTube?'),
        content: const Text(
          'The saved YouTube session is removed, so the personalised home '
          'feed and subscription sync stop working. Channels already synced '
          'stay in your local library.',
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
    try {
      await WebViewCookieManager().clearCookies();
    } catch (_) {
      // The keychain session is already gone; a stale WebView jar is harmless.
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Signed out of YouTube')));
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
            'Use your YouTube account',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Sign in with Google on YouTube’s own page. Oxyn then uses your '
            'real subscriptions and a home feed tailored to your account. '
            'There is no Google Cloud setup and no password ever reaches '
            'Oxyn.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onSignIn,
            icon: const Icon(Icons.login_rounded),
            label: const Text('Sign in with YouTube'),
          ),
          const SizedBox(height: 12),
          Text(
            'The sign-in session is stored in the platform keychain and sent '
            'only to YouTube. Sign out any time to remove it.',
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
