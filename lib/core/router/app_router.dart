import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:oxyn/core/router/scaffold_with_nav_bar.dart';
import 'package:oxyn/core/remote_config/ui/remote_config_editor_screen.dart';
import 'package:oxyn/modules/launch/ui/splash_screen.dart';
import 'package:oxyn/modules/preferences/ui/backup_settings_screen.dart';
import 'package:oxyn/modules/preferences/ui/cache_settings_screen.dart';
import 'package:oxyn/modules/preferences/ui/logs_screen.dart';
import 'package:oxyn/modules/preferences/ui/permissions_settings_screen.dart';
import 'package:oxyn/modules/preferences/ui/security_settings_screen.dart';
import 'package:oxyn/modules/preferences/ui/theme_settings_screen.dart';
import 'package:oxyn/modules/preferences/ui/ui_settings_screen.dart';
import 'package:oxyn/modules/preferences/ui/update_settings_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_about_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_account_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_advanced_settings_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_channel_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_downloads_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_feed_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_home_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_library_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_login_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_playlist_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_search_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_settings_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_shorts_screen.dart';
import 'package:oxyn/modules/youtube/ui/yt_watch_screen.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();
final _homeNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'home');
final _shortsNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'shorts');
final _searchNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'search');
final _libraryNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'library');

final startupUriProvider = Provider<Uri?>((ref) => null);

final routerProvider = Provider<GoRouter>((ref) {
  final startupUri = ref.watch(startupUriProvider);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: startupUri?.toString() ?? '/splash',
    debugLogDiagnostics: false,
    errorBuilder: (context, state) =>
        Scaffold(body: Center(child: Text('Route not found: ${state.uri}'))),
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ScaffoldWithNavBar(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            navigatorKey: _homeNavigatorKey,
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const YtHomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _shortsNavigatorKey,
            routes: [
              GoRoute(
                path: '/shorts',
                builder: (context, state) => const YtShortsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _searchNavigatorKey,
            routes: [
              GoRoute(
                path: '/search',
                builder: (context, state) => const YtSearchScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _libraryNavigatorKey,
            routes: [
              GoRoute(
                path: '/library',
                builder: (context, state) => const YtLibraryScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/watch/:videoId',
        builder: (context, state) => YtWatchScreen(
          videoId: state.pathParameters['videoId']!,
          startAtSeconds: int.tryParse(state.uri.queryParameters['t'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/channel/:channelId',
        builder: (context, state) =>
            YtChannelScreen(channelId: state.pathParameters['channelId']!),
      ),
      GoRoute(
        path: '/feed',
        builder: (context, state) => YtFeedScreen(
          query: state.uri.queryParameters['query'] ?? '',
          title: state.uri.queryParameters['title'] ?? 'Browse',
        ),
      ),
      GoRoute(
        path: '/playlist/:playlistId',
        builder: (context, state) => YtPlaylistScreen(
          key: ValueKey(state.pathParameters['playlistId']),
          id: state.pathParameters['playlistId']!,
        ),
      ),
      GoRoute(
        path: '/local-playlist/:playlistId',
        builder: (context, state) => YtPlaylistScreen(
          key: ValueKey(state.pathParameters['playlistId']),
          id: state.pathParameters['playlistId']!,
          isLocal: true,
        ),
      ),
      GoRoute(
        path: '/downloads',
        builder: (context, state) => const YtDownloadsScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const YtSettingsScreen(),
        routes: [
          GoRoute(
            path: 'account',
            builder: (context, state) => const YtAccountScreen(),
          ),
          GoRoute(
            path: 'youtube-login',
            builder: (context, state) => const YtLoginScreen(),
          ),
          GoRoute(
            path: 'theme',
            builder: (context, state) => const ThemeSettingsScreen(),
          ),
          GoRoute(
            path: 'ui',
            builder: (context, state) => const UiSettingsScreen(),
          ),
          GoRoute(
            path: 'advanced',
            builder: (context, state) => const YtAdvancedSettingsScreen(),
          ),
          GoRoute(
            path: 'about-oxyn',
            builder: (context, state) => const YtAboutScreen(),
          ),
          GoRoute(
            path: 'security',
            builder: (context, state) => const SecuritySettingsScreen(),
          ),
          GoRoute(
            path: 'cache',
            builder: (context, state) => const CacheSettingsScreen(),
          ),
          GoRoute(
            path: 'permissions',
            builder: (context, state) => const PermissionsSettingsScreen(),
          ),
          GoRoute(
            path: 'logs',
            builder: (context, state) => const LogsScreen(),
          ),
          GoRoute(
            path: 'updates',
            builder: (context, state) => const UpdateSettingsScreen(),
          ),
          GoRoute(
            path: 'backup',
            builder: (context, state) => const BackupSettingsScreen(),
          ),
          GoRoute(
            path: 'remote-config',
            builder: (context, state) => const RemoteConfigEditorScreen(),
          ),
        ],
      ),
    ],
  );
});
