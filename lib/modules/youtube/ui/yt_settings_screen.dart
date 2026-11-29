import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:oxyn/common/state/ui_prefs_provider.dart';
import 'package:oxyn/common/widgets/app_scaffold.dart';
import 'package:oxyn/modules/preferences/ui/widgets/settings_ui_components.dart';
import 'package:oxyn/modules/youtube/data/yt_store.dart';
import 'package:oxyn/modules/youtube/state/yt_auth_provider.dart';

class YtSettingsScreen extends ConsumerWidget {
  const YtSettingsScreen({super.key});

  static const _regions = <String, String>{
    'US': 'United States',
    'GB': 'United Kingdom',
    'IN': 'India',
    'CA': 'Canada',
    'AU': 'Australia',
    'DE': 'Germany',
    'FR': 'France',
    'JP': 'Japan',
    'KR': 'South Korea',
    'BR': 'Brazil',
    'MX': 'Mexico',
    'ES': 'Spain',
    'IT': 'Italy',
    'NL': 'Netherlands',
    'SE': 'Sweden',
    'ID': 'Indonesia',
    'PH': 'Philippines',
    'NG': 'Nigeria',
    'ZA': 'South Africa',
    'AE': 'United Arab Emirates',
    'TR': 'Türkiye',
    'PL': 'Poland',
    'PK': 'Pakistan',
    'BD': 'Bangladesh',
    'VN': 'Vietnam',
    'TH': 'Thailand',
  };

  static const _languages = <String, String>{
    'en': 'English',
    'hi': 'हिन्दी',
    'es': 'Español',
    'fr': 'Français',
    'de': 'Deutsch',
    'pt': 'Português',
    'ja': '日本語',
    'ko': '한국어',
    'ar': 'العربية',
    'ru': 'Русский',
    'id': 'Bahasa Indonesia',
    'tr': 'Türkçe',
    'it': 'Italiano',
    'nl': 'Nederlands',
    'pl': 'Polski',
    'vi': 'Tiếng Việt',
    'th': 'ไทย',
    'bn': 'বাংলা',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(ytPrefsProvider);
    final notifier = ref.read(ytPrefsProvider.notifier);
    final uiPrefs = ref.watch(uiPrefsProvider);
    final account = ref.watch(ytAuthProvider).value;
    final theme = Theme.of(context);

    return AppScaffold(
      title: 'Settings',
      body: ListView(
        padding: const EdgeInsets.only(bottom: 130),
        children: [
          SettingsSection(
            title: 'YouTube account',
            subtitle: account == null
                ? 'Use your own account for real subscriptions and home'
                : 'Signed in as ${account.name}',
            children: [
              SettingsNavTile(
                icon: Icons.account_circle_outlined,
                title: account == null ? 'Sign in with YouTube' : 'Account',
                subtitle: account == null
                    ? 'Sign in on YouTube’s own page — no Cloud setup'
                    : account.email.isNotEmpty
                    ? account.email
                    : 'Manage subscription sync',
                onTap: () => context.push('/settings/account'),
              ),
            ],
          ),
          SettingsSection(
            title: 'Appearance',
            children: [
              SettingsSwitchTile(
                icon: Icons.blur_on_rounded,
                title: 'Liquid glass',
                subtitle:
                    'Refractive glass surfaces for navigation and controls',
                value: uiPrefs.liquidGlass,
                onChanged: (value) =>
                    ref.read(uiPrefsProvider.notifier).setLiquidGlass(value),
              ),
              SettingsNavTile(
                icon: Icons.palette_outlined,
                title: 'Theme & colours',
                subtitle:
                    'Theme presets, dynamic colour, AMOLED, fonts and wallpaper',
                onTap: () => context.push('/settings/theme'),
              ),
              SettingsNavTile(
                icon: Icons.dashboard_customize_outlined,
                title: 'Layout & navigation',
                subtitle:
                    'Card styles, navigation bar, glass, scale and roundness',
                onTap: () => context.push('/settings/ui'),
              ),
            ],
          ),
          SettingsSection(
            title: 'Playback',
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Default quality',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Auto'),
                          selected: prefs.qualityHeight == 0,
                          onSelected: (_) => notifier.setQualityHeight(0),
                        ),
                        ChoiceChip(
                          label: const Text('360p'),
                          selected: prefs.qualityHeight == 360,
                          onSelected: (_) => notifier.setQualityHeight(360),
                        ),
                        ChoiceChip(
                          label: const Text('720p'),
                          selected: prefs.qualityHeight == 720,
                          onSelected: (_) => notifier.setQualityHeight(720),
                        ),
                        ChoiceChip(
                          label: const Text('1080p'),
                          selected: prefs.qualityHeight == 1080,
                          onSelected: (_) => notifier.setQualityHeight(1080),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'YouTube only exposes muxed audio+video streams up to '
                      '360p for most videos. Oxyn picks the closest available '
                      'stream automatically.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              SettingsActionTile(
                icon: Icons.download_for_offline_outlined,
                title: 'Download quality',
                subtitle: switch (prefs.downloadHeight) {
                  360 => '360p · single file',
                  720 => '720p HD · adaptive audio',
                  1080 => '1080p HD · adaptive audio',
                  _ => 'Automatic · best available',
                },
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _choose(
                  context,
                  title: 'Download quality',
                  values: const {
                    '0': 'Automatic (best available)',
                    '360': '360p (single file)',
                    '720': '720p HD',
                    '1080': '1080p HD',
                  },
                  selected: '${prefs.downloadHeight}',
                  onSelected: (value) =>
                      notifier.setDownloadHeight(int.tryParse(value) ?? 0),
                ),
              ),
              SettingsSwitchTile(
                icon: Icons.play_circle_outline_rounded,
                title: 'Autoplay next video',
                subtitle: 'Continue with a related video when one ends',
                value: prefs.autoplayNext,
                onChanged: (_) => notifier.toggleAutoplayNext(),
              ),
              SettingsSwitchTile(
                icon: Icons.restore_rounded,
                title: 'Resume playback',
                subtitle: 'Start where you left off in watched videos',
                value: prefs.resumePlayback,
                onChanged: (_) => notifier.toggleResumePlayback(),
              ),
              SettingsSwitchTile(
                icon: Icons.smart_display_outlined,
                title: 'Shorts autoplay',
                subtitle: 'Swipe to the next Short automatically',
                value: prefs.shortsAutoplay,
                onChanged: (_) => notifier.toggleShortsAutoplay(),
              ),
              SettingsSwitchTile(
                icon: Icons.comment_outlined,
                title: 'Show comments',
                subtitle: 'Load comments under videos',
                value: prefs.showComments,
                onChanged: (_) => notifier.toggleShowComments(),
              ),
              SettingsSwitchTile(
                icon: Icons.fast_forward_rounded,
                title: 'SponsorBlock',
                subtitle: 'Skip sponsors, intros, outros and filler',
                value: prefs.sponsorBlock,
                onChanged: (_) => notifier.toggleSponsorBlock(),
              ),
              SettingsActionTile(
                icon: Icons.tune_rounded,
                title: 'SponsorBlock categories',
                subtitle:
                    '${prefs.sponsorCategories.length} categories enabled',
                onTap: () => _showCategories(context, ref),
              ),
              SettingsSwitchTile(
                icon: Icons.auto_awesome_outlined,
                title: 'DeArrow',
                subtitle:
                    'Use community titles and thumbnails that avoid clickbait',
                value: prefs.deArrow,
                onChanged: (_) => notifier.toggleDeArrow(),
              ),
              SettingsSwitchTile(
                icon: Icons.thumb_down_outlined,
                title: 'Return YouTube Dislike',
                subtitle: 'Show the estimated dislike count',
                value: prefs.returnDislikes,
                onChanged: (_) => notifier.toggleReturnDislikes(),
              ),
              SettingsSwitchTile(
                icon: Icons.discord,
                title: 'Discord Rich Presence',
                subtitle:
                    'Show the video you are watching (requires '
                    'DISCORD_APPLICATION_ID at build time)',
                value: prefs.discordPresence,
                onChanged: (_) => notifier.toggleDiscordPresence(),
              ),
            ],
          ),
          SettingsSection(
            title: 'Content',
            children: [
              SettingsActionTile(
                icon: Icons.public_rounded,
                title: 'Region',
                subtitle: _regions[prefs.region] ?? prefs.region,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _choose(
                  context,
                  title: 'Region',
                  values: _regions,
                  selected: prefs.region,
                  onSelected: notifier.setRegion,
                ),
              ),
              SettingsActionTile(
                icon: Icons.translate_rounded,
                title: 'Language',
                subtitle: _languages[prefs.language] ?? prefs.language,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _choose(
                  context,
                  title: 'Language',
                  values: _languages,
                  selected: prefs.language,
                  onSelected: notifier.setLanguage,
                ),
              ),
              SettingsActionTile(
                icon: Icons.explore_rounded,
                title: 'Browse topics',
                subtitle: 'Music, Gaming, Movies, Technology and more',
                onTap: () => context.go('/home'),
              ),
            ],
          ),
          SettingsSection(
            title: 'Local data',
            subtitle: 'Everything Oxyn keeps stays on this device.',
            children: [
              SettingsNavTile(
                icon: Icons.download_rounded,
                title: 'Downloads',
                subtitle: 'Videos saved for offline playback',
                onTap: () => context.push('/downloads'),
              ),
              SettingsActionTile(
                icon: Icons.upload_file_rounded,
                title: 'Export Oxyn data',
                subtitle: 'History, likes, subscriptions and playlists',
                onTap: () => _export(context, ref),
              ),
              SettingsActionTile(
                icon: Icons.download_rounded,
                title: 'Import Oxyn data',
                subtitle: 'Restore a JSON backup',
                onTap: () => _import(context, ref),
              ),
              SettingsActionTile(
                icon: Icons.delete_sweep_outlined,
                title: 'Clear watch history',
                isDestructive: true,
                onTap: () => _confirmClear(
                  context,
                  ref,
                  title: 'Clear watch history?',
                  action: () =>
                      ref.read(ytLibraryProvider.notifier).clearHistory(),
                ),
              ),
              SettingsActionTile(
                icon: Icons.bookmark_remove_outlined,
                title: 'Clear Watch later',
                isDestructive: true,
                onTap: () => _confirmClear(
                  context,
                  ref,
                  title: 'Clear Watch later?',
                  action: () {
                    final notifier = ref.read(ytLibraryProvider.notifier);
                    for (final video
                        in ref.read(ytLibraryProvider).watchLater) {
                      notifier.toggleWatchLater(video);
                    }
                  },
                ),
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
              SettingsNavTile(
                icon: Icons.settings_applications_outlined,
                title: 'Advanced app settings',
                subtitle: 'Backup, security, updates and diagnostics',
                onTap: () => context.push('/settings/advanced'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showCategories(BuildContext context, WidgetRef ref) async {
    const categories = <String, String>{
      'sponsor': 'Sponsor',
      'selfpromo': 'Self promotion',
      'interaction': 'Interaction reminder',
      'intro': 'Intro',
      'outro': 'Outro',
      'preview': 'Preview / recap',
      'music_offtopic': 'Non-music section',
      'filler': 'Filler',
    };
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (context) {
        return Consumer(
          builder: (context, ref, _) {
            final enabled = ref.watch(
              ytPrefsProvider.select((p) => p.sponsorCategories),
            );
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: const Text(
                      'SponsorBlock categories',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  for (final entry in categories.entries)
                    CheckboxListTile(
                      value: enabled.contains(entry.key),
                      title: Text(entry.value),
                      onChanged: (value) => ref
                          .read(ytPrefsProvider.notifier)
                          .setSponsorCategory(entry.key, value == true),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _choose(
    BuildContext context, {
    required String title,
    required Map<String, String> values,
    required String selected,
    required ValueChanged<String> onSelected,
  }) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            ListTile(
              title: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            ...values.entries.map(
              (entry) => ListTile(
                title: Text(entry.value),
                subtitle: Text(entry.key),
                trailing: entry.key == selected
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(context, entry.key),
              ),
            ),
          ],
        ),
      ),
    );
    if (choice != null) onSelected(choice);
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final data = jsonEncode(ref.read(ytLibraryProvider.notifier).exportData());
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final fileName = 'oxyn_backup_$stamp.json';
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsString(data, flush: true);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: 'Oxyn backup'),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Export failed: $error')));
    }
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      final bytes = result?.files.first.bytes;
      if (bytes == null) return;
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map) {
        throw const FormatException('Invalid Oxyn backup file.');
      }
      await ref
          .read(ytLibraryProvider.notifier)
          .importData(decoded.cast<String, dynamic>());
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Oxyn data restored')));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Import failed: $error')));
    }
  }

  Future<void> _confirmClear(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required VoidCallback action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) action();
  }
}
