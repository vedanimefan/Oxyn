import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/modules/preferences/ui/widgets/settings_ui_components.dart';

class YtAdvancedSettingsScreen extends ConsumerWidget {
  const YtAdvancedSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppScaffold(
      title: 'Advanced app settings',
      body: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          SettingsSection(
            title: 'Privacy & security',
            children: [
              SettingsNavTile(
                icon: Icons.lock_outline_rounded,
                title: 'App lock',
                subtitle: 'Protect Oxyn with a PIN and biometrics',
                onTap: () => context.push('/settings/security'),
              ),
              SettingsNavTile(
                icon: Icons.folder_outlined,
                title: 'Cache & storage',
                subtitle: 'Inspect and clear cached data',
                onTap: () => context.push('/settings/cache'),
              ),
              SettingsNavTile(
                icon: Icons.folder_shared_outlined,
                title: 'Permissions',
                subtitle: 'Storage and notification access',
                onTap: () => context.push('/settings/permissions'),
              ),
            ],
          ),
          SettingsSection(
            title: 'Diagnostics',
            children: [
              SettingsNavTile(
                icon: Icons.receipt_long_outlined,
                title: 'App logs',
                subtitle: 'Review runtime logs for troubleshooting',
                onTap: () => context.push('/settings/logs'),
              ),
              SettingsNavTile(
                icon: Icons.system_update_alt_rounded,
                title: 'Updates',
                subtitle: 'Check for a newer Oxyn build',
                onTap: () => context.push('/settings/updates'),
              ),
            ],
          ),
          SettingsSection(
            title: 'About',
            children: [
              SettingsNavTile(
                icon: Icons.info_outline_rounded,
                title: 'About Oxyn',
                subtitle: 'Made by Arct-Developments',
                onTap: () => context.push('/settings/about-oxyn'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
