import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:oxyn/common/widgets/app_logo.dart';
import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/modules/preferences/ui/widgets/settings_ui_components.dart';

class YtAboutScreen extends ConsumerWidget {
  const YtAboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return AppScaffold(
      title: 'About Oxyn',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: [
          Center(
            child: Column(
              children: [
                const AppLogo(size: 96),
                const SizedBox(height: 14),
                Text(
                  'Oxyn',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'A beautiful YouTube client',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (context, snapshot) {
                    final info = snapshot.data;
                    return Text(
                      info == null
                          ? 'Version'
                          : 'Version ${info.version} (${info.buildNumber})',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          SettingsSection(
            title: 'Project',
            children: [
              SettingsActionTile(
                icon: Icons.code_rounded,
                title: 'Arct-Developments',
                subtitle: 'github.com/Arct-Development',
                trailing: const Icon(Icons.open_in_new_rounded, size: 16),
                onTap: () => launchUrl(
                  Uri.parse('https://github.com/Arct-Development'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              const SettingsActionTile(
                icon: Icons.verified_user_outlined,
                title: 'Privacy first',
                subtitle:
                    'No account required. History, likes and subscriptions stay on this device.',
              ),
              const SettingsActionTile(
                icon: Icons.ads_click_rounded,
                title: 'No ads or tracking',
                subtitle:
                    'Oxyn does not include advertising or analytics SDKs.',
              ),
            ],
          ),
          SettingsSection(
            title: 'Credits',
            subtitle:
                'Oxyn is built on open-source work and is not affiliated with YouTube.',
            children: const [
              SettingsActionTile(
                icon: Icons.favorite_outline_rounded,
                title: 'Oxyn',
                subtitle: 'Interface foundation and design system (GPL-3.0)',
              ),
              SettingsActionTile(
                icon: Icons.auto_awesome_rounded,
                title: 'Flow & KatMusic',
                subtitle:
                    'Feature inspiration, InnerTube approach and Discord Rich Presence',
              ),
              SettingsActionTile(
                icon: Icons.api_rounded,
                title: 'SponsorBlock, DeArrow and Return YouTube Dislike',
                subtitle: 'Community APIs used with respect for their projects',
              ),
            ],
          ),
          SettingsSection(
            title: 'Legal',
            children: [
              SettingsActionTile(
                icon: Icons.gavel_rounded,
                title: 'GNU General Public License v3.0',
                subtitle:
                    'Oxyn is free software. See the repository for the license.',
                onTap: () => launchUrl(
                  Uri.parse('https://www.gnu.org/licenses/gpl-3.0.html'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(10, 6, 10, 0),
                child: Text(
                  'Oxyn is an independent third-party client. YouTube is a '
                  'trademark of Google LLC. Oxyn does not host or proxy any '
                  'video content; playback is requested directly from YouTube.',
                  style: TextStyle(fontSize: 11.5, height: 1.45),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
