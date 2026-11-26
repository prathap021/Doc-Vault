import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/history/presentation/screens/history_screen.dart';
import '../../features/home/domain/document_item.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/viewer/presentation/screens/document_viewer_screen.dart';
import '../constants/app_strings.dart';

abstract final class AppRoutes {
  static const homePath = '/';
  static const homeName = 'home';
  static const historyPath = '/history';
  static const historyName = 'history';
  static const viewerPath = '/viewer';
  static const viewerName = 'viewer';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.homePath,
    routes: [
      GoRoute(
        path: AppRoutes.homePath,
        name: AppRoutes.homeName,
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.historyPath,
        name: AppRoutes.historyName,
        builder: (context, state) => const HistoryScreen(),
      ),
      GoRoute(
        path: AppRoutes.viewerPath,
        name: AppRoutes.viewerName,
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
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.appTitle)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                AppStrings.documentNotProvidedError,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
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
