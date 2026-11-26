import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/supported_formats.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/utils/relative_time_formatter.dart';
import '../../../../core/widgets/section_header.dart';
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

  Future<void> _confirmClearAll() async {
    final confirmed = await showConfirmDialog(
      context,
      title: AppStrings.clearRecentConfirmTitle,
      message: AppStrings.clearRecentConfirmMessage,
      confirmLabel: AppStrings.clearAction,
    );
    if (confirmed) {
      await ref.read(recentFilesProvider.notifier).clearAll();
    }
  }

  /// Flattens items into date-section headers followed by their tiles.
  List<Object> _groupByPeriod(List<DocumentItem> items) {
    final now = DateTime.now();
    final rows = <Object>[];
    HistoryPeriod? current;
    for (final item in items) {
      final period = HistoryPeriod.of(item.lastOpened, now: now);
      if (period != current) {
        rows.add(period);
        current = period;
      }
      rows.add(item);
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final historyItems = ref.watch(filteredHistoryFilesProvider);
    final stats = ref.watch(historyStatsProvider);
    final selectedCategory = ref.watch(historyCategoryFilterProvider);
    final offlineOnly = ref.watch(historyOfflineOnlyProvider);
    final searchQuery = ref.watch(historySearchQueryProvider);
    final theme = Theme.of(context);
    final rows = _groupByPeriod(historyItems);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            title: const Text(AppStrings.historyTitle),
            actions: [
              if (stats.total > 0)
                IconButton(
                  tooltip: AppStrings.clearHistoryTooltip,
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: _confirmClearAll,
                ),
              const SizedBox(width: 8),
            ],
          ),
          if (stats.total > 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  AppStrings.historySummary(stats.total, stats.offlineCount),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SearchBar(
                controller: _searchController,
                hintText: AppStrings.historySearchHint,
                leading: const Icon(Icons.search_rounded),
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
          ),
          SliverToBoxAdapter(
            child: _HistoryFilterStrip(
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
          ),
          if (historyItems.isEmpty)
            SliverToBoxAdapter(
              child: _HistoryEmptyState(hasAnyHistory: stats.total > 0),
            )
          else
            SliverList.builder(
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final row = rows[index];
                if (row is HistoryPeriod) {
                  return SectionHeader(
                    title: row.label,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                  );
                }
                final item = row as DocumentItem;
                return RecentFileTile(
                  item: item,
                  onTap: () => _openDocument(item),
                  onTogglePin: () {
                    ref.read(recentFilesProvider.notifier).togglePin(item.path);
                  },
                  onRemove: () {
                    ref.read(recentFilesProvider.notifier).remove(item.path);
                  },
                );
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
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

  static final _filters = <(String, DocumentCategory?)>[
    (AppStrings.filterAll, null),
    for (final category in DocumentCategory.documentTypes)
      (category.label, category),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 60,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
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
    return EmptyStateView(
      icon: hasAnyHistory ? Icons.search_off_rounded : Icons.history_rounded,
      title: hasAnyHistory
          ? AppStrings.historyNoMatchesTitle
          : AppStrings.historyEmptyTitle,
      subtitle: hasAnyHistory
          ? AppStrings.historyNoMatchesSubtitle
          : AppStrings.historyEmptySubtitle,
    );
  }
}
