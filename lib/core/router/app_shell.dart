import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/home/presentation/providers/default_viewer_provider.dart';
import '../../features/home/presentation/providers/home_providers.dart';
import '../../features/settings/presentation/widgets/set_default_prompt_sheet.dart';
import '../constants/app_strings.dart';
import '../services/default_document_handler_service.dart';
import 'app_router.dart';

/// Root layout for the tabbed sections. Also owns app-wide integration work
/// that must not depend on which tab is visible.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const wideLayoutBreakpoint = 840.0;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  late final DefaultDocumentHandlerService _handlerService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _handlerService = ref.read(defaultDocumentHandlerServiceProvider);
    _handlerService.listenForIncomingDocuments((path) {
      unawaited(_openIncomingFilePath(path));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_handleStartupTasks());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _handlerService.clearListener();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning from the system "Open with" sheet or a settings page is the
    // only signal that a default app may have changed.
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(defaultAppsProvider.notifier).refresh());
    }
  }

  Future<void> _handleStartupTasks() async {
    if (!mounted || !ref.read(appStartupHandledProvider.notifier).claim()) {
      return;
    }

    final initialPath = documentPathFromLaunchArguments(
          ref.read(launchArgumentsProvider),
        ) ??
        await _handlerService.getInitialDocumentPath();
    if (!mounted) return;
    if (initialPath != null && initialPath.isNotEmpty) {
      await _openIncomingFilePath(initialPath);
      return;
    }

    if (!ref.read(defaultViewerPromptProvider).shouldShowInstallPrompt) return;

    // Skip the prompt entirely when Doc Vault already opens everything.
    final status = await ref
        .read(defaultAppsProvider.future)
        .timeout(const Duration(seconds: 2), onTimeout: () {
      return const DefaultAppsState([]);
    }).catchError((_) => const DefaultAppsState([]));
    if (!mounted) return;
    if (status.isAllDefault) {
      await ref.read(defaultViewerPromptProvider.notifier).dismissPrompt();
      return;
    }

    final wantsDefault = await showSetDefaultPromptSheet(context);
    if (!mounted) return;
    await ref.read(defaultViewerPromptProvider.notifier).dismissPrompt();
    if (!mounted) return;
    if (wantsDefault == true) {
      await context.pushNamed<void>(AppRoutes.defaultAppsName);
    }
  }

  Future<void> _openIncomingFilePath(String filePath) async {
    final item = await ref
        .read(recentFilesProvider.notifier)
        .registerAndPreparePath(filePath);
    if (item == null || !mounted) return;
    await context.pushNamed<void>(AppRoutes.viewerName, extra: item);
  }

  void _onDestinationSelected(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  static const _destinations = [
    (Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, AppStrings.navHome),
    (Icons.history_outlined, Icons.history_rounded, AppStrings.navHistory),
    (Icons.settings_outlined, Icons.settings_rounded, AppStrings.navSettings),
  ];

  @override
  Widget build(BuildContext context) {
    final selected = widget.navigationShell.currentIndex;
    final isWide =
        MediaQuery.sizeOf(context).width >= AppShell.wideLayoutBreakpoint;

    if (isWide) {
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              NavigationRail(
                selectedIndex: selected,
                onDestinationSelected: _onDestinationSelected,
                groupAlignment: -0.85,
                destinations: [
                  for (final (icon, selectedIcon, label) in _destinations)
                    NavigationRailDestination(
                      icon: Icon(icon),
                      selectedIcon: Icon(selectedIcon),
                      label: Text(label),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: widget.navigationShell),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: widget.navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: _onDestinationSelected,
        destinations: [
          for (final (icon, selectedIcon, label) in _destinations)
            NavigationDestination(
              icon: Icon(icon),
              selectedIcon: Icon(selectedIcon),
              label: label,
            ),
        ],
      ),
    );
  }
}
