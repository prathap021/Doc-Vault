import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/supported_formats.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/section_header.dart';
import '../../domain/document_item.dart';
import '../providers/default_viewer_provider.dart';
import '../providers/home_providers.dart';
import '../widgets/format_badge.dart';
import '../widgets/recent_file_tile.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  void _selectCategory(DocumentCategory? category) {
    final current = ref.read(selectedCategoryFilterProvider);
    ref
        .read(selectedCategoryFilterProvider.notifier)
        .setCategory(current == category ? null : category);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final documents = ref.watch(documentFilesProvider);
    final files = ref.watch(filteredRecentFilesProvider);
    final counts = ref.watch(documentCountsProvider);
    final selectedCategory = ref.watch(selectedCategoryFilterProvider);
    final searchQuery = ref.watch(homeSearchQueryProvider);
    final offlineCount = documents.where((d) => d.hasOfflineCopy).length;
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openPicker,
        icon: const Icon(Icons.add_rounded),
        label: const Text(AppStrings.openFileLabel),
      ),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            toolbarHeight: 64,
            titleSpacing: 20,
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    AppAssets.docVaultLogo,
                    width: 32,
                    height: 32,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(AppStrings.appTitle),
              ],
            ),
            actions: [
              IconButton(
                tooltip: isDark
                    ? AppStrings.switchToLightModeTooltip
                    : AppStrings.switchToDarkModeTooltip,
                icon: Icon(
                  isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                ),
                onPressed: () {
                  ref
                      .read(themeModeProvider.notifier)
                      .toggleBrightness(brightness);
                },
              ),
              const SizedBox(width: 8),
            ],
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.homeHeadline,
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.homeSummary(documents.length, offlineCount),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SearchBar(
                controller: _searchController,
                hintText: AppStrings.homeSearchHint,
                leading: const Icon(Icons.search_rounded),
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
          ),
          const SliverToBoxAdapter(child: _DefaultAppBanner()),
          const SliverToBoxAdapter(
            child: SectionHeader(title: AppStrings.documentTypesSection),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 240,
                mainAxisExtent: 76,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
              delegate: SliverChildListDelegate([
                _DocumentTypeCard(
                  icon: Icons.folder_copy_rounded,
                  color: theme.colorScheme.primary,
                  label: AppStrings.categoryAll,
                  count: documents.length,
                  selected: selectedCategory == null,
                  onTap: () => ref
                      .read(selectedCategoryFilterProvider.notifier)
                      .setCategory(null),
                ),
                for (final category in DocumentCategory.documentTypes)
                  _DocumentTypeCard(
                    icon: category.icon,
                    color: category.accentColor,
                    label: category.label,
                    count: counts[category] ?? 0,
                    selected: selectedCategory == category,
                    onTap: () => _selectCategory(category),
                  ),
              ]),
            ),
          ),
          SliverToBoxAdapter(
            child: SectionHeader(
              title: AppStrings.recentSection,
              trailing: documents.isEmpty
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () =>
                              context.goNamed(AppRoutes.historyName),
                          child: const Text(AppStrings.viewAllAction),
                        ),
                        IconButton(
                          tooltip: AppStrings.clearRecentTooltip,
                          icon: const Icon(Icons.delete_sweep_outlined),
                          onPressed: _confirmClearAll,
                        ),
                      ],
                    ),
            ),
          ),
          if (files.isEmpty)
            SliverToBoxAdapter(
              child: _buildEmptyState(
                hasDocuments: documents.isNotEmpty,
                category: selectedCategory,
                hasQuery: searchQuery.trim().isNotEmpty,
              ),
            )
          else
            SliverList.builder(
              itemCount: files.length,
              itemBuilder: (context, index) {
                final item = files[index];
                return RecentFileTile(
                  item: item,
                  onTap: () => _navigateToViewer(item),
                  onTogglePin: () {
                    ref.read(recentFilesProvider.notifier).togglePin(item.path);
                  },
                  onRemove: () {
                    ref.read(recentFilesProvider.notifier).remove(item.path);
                  },
                );
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 104)),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required bool hasDocuments,
    required DocumentCategory? category,
    required bool hasQuery,
  }) {
    if (!hasDocuments) {
      return EmptyStateView(
        icon: Icons.description_outlined,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Image.asset(
            AppAssets.docVaultLogo,
            width: 88,
            height: 88,
            fit: BoxFit.cover,
          ),
        ),
        title: AppStrings.emptyStateTitle,
        subtitle: AppStrings.emptyStateSubtitle,
        action: FilledButton.icon(
          onPressed: _openPicker,
          icon: const Icon(Icons.folder_open_rounded),
          label: const Text(AppStrings.browseDeviceFilesLabel),
        ),
      );
    }
    if (hasQuery) {
      return const EmptyStateView(
        icon: Icons.search_off_rounded,
        title: AppStrings.noSearchResultsTitle,
        subtitle: AppStrings.noSearchResultsSubtitle,
      );
    }
    return EmptyStateView(
      icon: category?.icon ?? Icons.description_outlined,
      title: AppStrings.emptyCategoryTitle(category?.label ?? ''),
      subtitle: AppStrings.emptyCategorySubtitle,
    );
  }
}

class _DocumentTypeCard extends StatelessWidget {
  const _DocumentTypeCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? color.withValues(alpha: isDark ? 0.2 : 0.1)
            : scheme.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          side: BorderSide(
            color: selected ? color.withValues(alpha: 0.7) : scheme.subtleBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                TypeIconTile(icon: icon, color: color, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        AppStrings.documentCountLabel(count),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Invites the user to finish default-app setup. Only shown where the
/// platform can tell whether Doc Vault is the default (Android, Linux).
class _DefaultAppBanner extends ConsumerWidget {
  const _DefaultAppBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(defaultAppsProvider).valueOrNull;
    final dismissed = ref.watch(
      defaultViewerPromptProvider.select((s) => s.isBannerDismissed),
    );
    if (status == null || !status.canDetect || status.isAllDefault || dismissed) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final total = status.categories.length;
    // Fixed brand blue (not scheme.primary, which turns pale in dark mode)
    // keeps white text readable in both themes.
    const start = AppTheme.seedColor;
    final end = Color.lerp(AppTheme.seedColor, Colors.black, 0.4)!;
    const onHero = Colors.white;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [start, end],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: onHero.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.auto_awesome_rounded, color: onHero),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.defaultBannerTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: onHero,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppStrings.defaultBannerSubtitle(
                            status.defaultCategoryCount,
                            total,
                          ),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: onHero.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: onHero),
                    onPressed: () => ref
                        .read(defaultViewerPromptProvider.notifier)
                        .dismissBanner(),
                    child: const Text(AppStrings.dismissAction),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: onHero,
                      foregroundColor: AppTheme.seedColor,
                    ),
                    onPressed: () =>
                        context.pushNamed<void>(AppRoutes.defaultAppsName),
                    child: const Text(AppStrings.setUpAction),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
