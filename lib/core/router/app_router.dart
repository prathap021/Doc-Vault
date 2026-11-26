import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/history/presentation/screens/history_screen.dart';
import '../../features/home/domain/document_item.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/settings/presentation/screens/default_apps_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/viewer/presentation/screens/document_viewer_screen.dart';
import '../constants/app_strings.dart';
import 'app_shell.dart';

abstract final class AppRoutes {
  static const homePath = '/';
  static const homeName = 'home';
  static const historyPath = '/history';
  static const historyName = 'history';
  static const settingsPath = '/settings';
  static const settingsName = 'settings';
  static const defaultAppsPath = '/default-apps';
  static const defaultAppsName = 'defaultApps';
  static const viewerPath = '/viewer';
  static const viewerName = 'viewer';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  // Created per router so tests that build several apps never share a key.
  final rootNavigatorKey = GlobalKey<NavigatorState>();

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.homePath,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.homePath,
                name: AppRoutes.homeName,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.historyPath,
                name: AppRoutes.historyName,
                builder: (context, state) => const HistoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settingsPath,
                name: AppRoutes.settingsName,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      // Full-screen routes cover the navigation bar.
      GoRoute(
        path: AppRoutes.defaultAppsPath,
        name: AppRoutes.defaultAppsName,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const DefaultAppsScreen(),
      ),
      GoRoute(
        path: AppRoutes.viewerPath,
        name: AppRoutes.viewerName,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final extra = state.extra;
          if (extra is DocumentItem) {
            return DocumentViewerScreen(document: extra);
          }
          return const _MissingDocumentScreen();
        },
      ),
    ],
    errorBuilder: (context, state) => const _MissingDocumentScreen(),
  );

  ref.onDispose(router.dispose);
  return router;
});

class _MissingDocumentScreen extends StatelessWidget {
  const _MissingDocumentScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.appTitle)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.find_in_page_outlined,
                size: 56,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                AppStrings.documentNotProvidedError,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => context.goNamed(AppRoutes.homeName),
                child: const Text(AppStrings.appTitle),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
