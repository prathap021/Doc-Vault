import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/supported_formats.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../home/presentation/providers/default_viewer_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final themeMode = ref.watch(themeModeProvider);
    final defaults = ref.watch(defaultAppsProvider).valueOrNull;

    final defaultSubtitle = defaults == null || !defaults.canDetect
        ? AppStrings.defaultSummaryUnknown
        : AppStrings.defaultSummary(
            defaults.defaultCategoryCount,
            defaults.categories.length,
          );

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppBar.large(title: Text(AppStrings.settingsTitle)),
          SliverList.list(
            children: [
              const SectionHeader(
                title: AppStrings.defaultAppSection,
                padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: defaults?.isAllDefault == true
                          ? scheme.tertiaryContainer
                          : scheme.primaryContainer,
                      foregroundColor: defaults?.isAllDefault == true
                          ? scheme.onTertiaryContainer
                          : scheme.onPrimaryContainer,
                      child: Icon(
                        defaults?.isAllDefault == true
                            ? Icons.verified_rounded
                            : Icons.open_in_new_rounded,
                      ),
                    ),
                    title: const Text(AppStrings.defaultAppTileTitle),
                    subtitle: Text(defaultSubtitle),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () =>
                        context.pushNamed<void>(AppRoutes.defaultAppsName),
                  ),
                ),
              ),
              const SectionHeader(
                title: AppStrings.appearanceSection,
                padding: EdgeInsets.fromLTRB(20, 24, 20, 8),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(Icons.brightness_auto_outlined),
                      label: Text(AppStrings.themeSystem),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_outlined),
                      label: Text(AppStrings.themeLight),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_outlined),
                      label: Text(AppStrings.themeDark),
                    ),
                  ],
                  selected: {themeMode},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) => ref
                      .read(themeModeProvider.notifier)
                      .setThemeMode(selection.first),
                ),
              ),
              const SectionHeader(
                title: AppStrings.supportedDocumentsSection,
                padding: EdgeInsets.fromLTRB(20, 24, 20, 8),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final category
                                in DocumentCategory.documentTypes)
                              Chip(
                                avatar: Icon(
                                  category.icon,
                                  size: 18,
                                  color: category.accentColor,
                                ),
                                label: Text(category.label),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Icon(
                              Icons.lock_open_rounded,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                AppStrings.supportedDocumentsSubtitle,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SectionHeader(
                title: AppStrings.aboutSection,
                padding: EdgeInsets.fromLTRB(20, 24, 20, 8),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 32),
                child: Card(
                  child: ListTile(
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: Icon(Icons.shield_outlined),
                    title: Text(AppStrings.appTitle),
                    subtitle: Text(AppStrings.aboutDescription),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
