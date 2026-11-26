import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/supported_formats.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/services/default_document_handler_service.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../domain/document_item.dart';
import '../providers/default_viewer_provider.dart';
import '../providers/home_providers.dart';
import '../widgets/recent_file_tile.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final DefaultDocumentHandlerService _handlerService;
  bool _startupChecked = false;

  @override
  void initState() {
    super.initState();
    _handlerService = ref.read(defaultDocumentHandlerServiceProvider);
    _handlerService.listenForIncomingDocuments(
      (path) {
        unawaited(_openIncomingFilePath(path));
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_handleStartupTasks());
    });
  }

  @override
  void dispose() {
    _handlerService.clearListener();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleStartupTasks() async {
    if (_startupChecked || !mounted) return;
    _startupChecked = true;

    final initialPath = await ref
        .read(defaultDocumentHandlerServiceProvider)
        .getInitialDocumentPath();
    if (!mounted) return;

    if (initialPath != null && initialPath.isNotEmpty) {
      await _openIncomingFilePath(initialPath);
      return;
    }

    if (ref.read(defaultViewerPromptProvider).shouldShowInstallPrompt) {
      await _showSetAsDefaultDialog();
    }
  }

  Future<void> _openIncomingFilePath(String filePath) async {
    final item = await ref
        .read(recentFilesProvider.notifier)
        .registerAndPreparePath(filePath);
    if (item == null || !mounted) return;
    await context.pushNamed<void>(AppRoutes.viewerName, extra: item);
  }

  Future<void> _showSetAsDefaultDialog() async {
    if (!mounted) return;
    final wantsDefault = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          icon: const Icon(Icons.open_in_browser_rounded, size: 32),
          title: const Text(AppStrings.setAsDefaultDialogTitle),
          content: const Text(AppStrings.setAsDefaultDialogMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(AppStrings.notNowAction),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(AppStrings.setAsDefaultAction),
            ),
          ],
        );
      },
    );

    if (!mounted) return;
    if (wantsDefault == true) {
      final openedSettings = await ref
          .read(defaultViewerPromptProvider.notifier)
          .requestSetAsDefault();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: Duration(seconds: openedSettings ? 4 : 6),
          content: Text(
            openedSettings
                ? AppStrings.setAsDefaultSettingsOpened
                : AppStrings.setAsDefaultManualInstructions,
          ),
        ),
      );
    } else {
      await ref.read(defaultViewerPromptProvider.notifier).dismissPrompt();
    }
  }

  Future<void> _openPicker() async {
    final item =
        await ref.read(recentFilesProvider.notifier).pickAndRegisterFile();
    if (item == null || !mounted) return;
    await context.pushNamed<void>(AppRoutes.viewerName, extra: item);
  }

  Future<void> _navigateToViewer(DocumentItem item) async {
    final prepared = await ref
        .read(recentFilesProvider.notifier)
        .prepareDocumentForOpening(item);
    if (!mounted) return;

    if (prepared == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.fileNotFoundMessage(item.path)),
          action: SnackBarAction(
            label: AppStrings.removeAction,
            onPressed: () {
              ref.read(recentFilesProvider.notifier).remove(item.path);
            },
          ),
        ),
      );
      return;
    }

    await context.pushNamed<void>(AppRoutes.viewerName, extra: prepared);
  }

  @override
  Widget build(BuildContext context) {
    final files = ref.watch(filteredRecentFilesProvider);
    final selectedCategory = ref.watch(selectedCategoryFilterProvider);
    final searchQuery = ref.watch(homeSearchQueryProvider);
    final hasRecents = ref.watch(recentFilesProvider).isNotEmpty;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                AppAssets.docVaultLogo,
                width: 28,
                height: 28,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              AppStrings.appTitle,
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: AppStrings.setAsDefaultTooltip,
            icon: const Icon(Icons.open_in_browser_rounded),
            onPressed: () {
              unawaited(_showSetAsDefaultDialog());
            },
          ),
          IconButton(
            tooltip: AppStrings.historyTooltip,
            icon: const Icon(Icons.history_rounded),
            onPressed: () => context.pushNamed<void>(AppRoutes.historyName),
          ),
          IconButton(
            tooltip: isDark
                ? AppStrings.switchToLightModeTooltip
                : AppStrings.switchToDarkModeTooltip,
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            ),
            onPressed: () {
              ref.read(themeModeProvider.notifier).toggleBrightness(brightness);
            },
          ),
          if (hasRecents)
            IconButton(
              tooltip: AppStrings.clearRecentTooltip,
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () {
                ref.read(recentFilesProvider.notifier).clearAll();
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openPicker,
        icon: const Icon(Icons.folder_open_rounded),
        label: const Text(AppStrings.openFileLabel),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SearchBar(
              controller: _searchController,
              hintText: AppStrings.homeSearchHint,
              leading: const Icon(Icons.search_rounded),
              elevation: const WidgetStatePropertyAll(0),
              trailing: [
                if (searchQuery.isNotEmpty)
                  IconButton(
                    tooltip: AppStrings.clearSearchTooltip,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _searchController.clear();
                      ref.read(homeSearchQueryProvider.notifier).setQuery('');
                    },
                  ),
              ],
              onChanged: (value) {
                ref.read(homeSearchQueryProvider.notifier).setQuery(value);
              },
            ),
          ),
          _CategoryFilterStrip(
            selected: selectedCategory,
            onSelected: (category) {
              ref
                  .read(selectedCategoryFilterProvider.notifier)
                  .setCategory(category);
            },
          ),
          Expanded(
            child: files.isEmpty
                ? _EmptyState(onOpenPressed: _openPicker)
                : ListView.builder(
                    padding: const EdgeInsets.only(top: 6, bottom: 96),
                    itemCount: files.length,
                    itemBuilder: (context, index) {
                      final item = files[index];
                      return RecentFileTile(
                        item: item,
                        onTap: () => _navigateToViewer(item),
                        onTogglePin: () {
                          ref
                              .read(recentFilesProvider.notifier)
                              .togglePin(item.path);
                        },
                        onRemove: () {
                          ref
                              .read(recentFilesProvider.notifier)
                              .remove(item.path);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _CategoryFilterStrip extends StatelessWidget {
  const _CategoryFilterStrip({
    required this.selected,
    required this.onSelected,
  });

  final DocumentCategory? selected;
  final ValueChanged<DocumentCategory?> onSelected;

  static const _filters = <(String, DocumentCategory?)>[
    (AppStrings.filterAll, null),
    (AppStrings.filterPdf, DocumentCategory.pdf),
    (AppStrings.filterWord, DocumentCategory.word),
    (AppStrings.filterExcelCsv, DocumentCategory.spreadsheet),
    (AppStrings.filterSlides, DocumentCategory.presentation),
    (AppStrings.filterImages, DocumentCategory.image),
    (AppStrings.filterText, DocumentCategory.plainText),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (label, category) = _filters[index];
          return FilterChip(
            label: Text(label),
            selected: selected == category,
            onSelected: (_) => onSelected(category),
          );
        },
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onOpenPressed});

  final VoidCallback onOpenPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Image.asset(
                  AppAssets.docVaultLogo,
                  width: 88,
                  height: 88,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                AppStrings.emptyStateTitle,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppStrings.emptyStateSubtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onOpenPressed,
                icon: const Icon(Icons.folder_open_rounded),
                label: const Text(AppStrings.browseDeviceFilesLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
