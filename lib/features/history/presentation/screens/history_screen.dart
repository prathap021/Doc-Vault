import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/supported_formats.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../home/domain/document_item.dart';
import '../../../home/presentation/providers/home_providers.dart';
import '../../../home/presentation/widgets/recent_file_tile.dart';
import '../providers/history_providers.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openDocument(DocumentItem item) async {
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
    final historyItems = ref.watch(filteredHistoryFilesProvider);
    final stats = ref.watch(historyStatsProvider);
    final selectedCategory = ref.watch(historyCategoryFilterProvider);
    final offlineOnly = ref.watch(historyOfflineOnlyProvider);
    final searchQuery = ref.watch(historySearchQueryProvider);
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          AppStrings.historyTitle,
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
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
          if (stats.total > 0)
            IconButton(
              tooltip: AppStrings.clearHistoryTooltip,
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () {
                ref.read(recentFilesProvider.notifier).clearAll();
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SearchBar(
              controller: _searchController,
              hintText: AppStrings.historySearchHint,
              leading: const Icon(Icons.search_rounded),
              elevation: const WidgetStatePropertyAll(0),
              trailing: [
                if (searchQuery.isNotEmpty)
                  IconButton(
                    tooltip: AppStrings.clearSearchTooltip,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _searchController.clear();
                      ref.read(historySearchQueryProvider.notifier).clear();
                    },
                  ),
              ],
              onChanged: (value) {
                ref.read(historySearchQueryProvider.notifier).setQuery(value);
              },
            ),
          ),
          _HistoryFilterStrip(
            selectedCategory: selectedCategory,
            offlineOnly: offlineOnly,
            onToggleOffline: () {
              ref.read(historyOfflineOnlyProvider.notifier).toggle();
            },
            onSelectCategory: (category) {
              ref
                  .read(historyCategoryFilterProvider.notifier)
                  .setCategory(category);
            },
          ),
          if (stats.total > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  AppStrings.historySummary(stats.total, stats.offlineCount),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          Expanded(
            child: historyItems.isEmpty
                ? _HistoryEmptyState(
                    hasAnyHistory: stats.total > 0,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(top: 4, bottom: 24),
                    itemCount: historyItems.length,
                    itemBuilder: (context, index) {
                      final item = historyItems[index];
                      return RecentFileTile(
                        item: item,
                        onTap: () => _openDocument(item),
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

class _HistoryFilterStrip extends StatelessWidget {
  const _HistoryFilterStrip({
    required this.selectedCategory,
    required this.offlineOnly,
    required this.onToggleOffline,
    required this.onSelectCategory,
  });

  final DocumentCategory? selectedCategory;
  final bool offlineOnly;
  final VoidCallback onToggleOffline;
  final ValueChanged<DocumentCategory?> onSelectCategory;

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
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          FilterChip(
            avatar: const Icon(Icons.offline_pin_outlined, size: 16),
            label: const Text(AppStrings.filterOffline),
            selected: offlineOnly,
            onSelected: (_) => onToggleOffline(),
          ),
          const SizedBox(width: 8),
          for (var i = 0; i < _filters.length; i++) ...[
            FilterChip(
              label: Text(_filters[i].$1),
              selected: selectedCategory == _filters[i].$2,
              onSelected: (_) => onSelectCategory(_filters[i].$2),
            ),
            if (i < _filters.length - 1) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _HistoryEmptyState extends StatelessWidget {
  const _HistoryEmptyState({required this.hasAnyHistory});

  final bool hasAnyHistory;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasAnyHistory ? Icons.search_off_rounded : Icons.history_rounded,
                size: 52,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                hasAnyHistory
                    ? AppStrings.historyNoMatchesTitle
                    : AppStrings.historyEmptyTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                hasAnyHistory
                    ? AppStrings.historyNoMatchesSubtitle
                    : AppStrings.historyEmptySubtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
