import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/supported_formats.dart';
import '../../../../core/services/default_document_handler_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../home/presentation/providers/default_viewer_provider.dart';
import '../../../home/presentation/widgets/format_badge.dart';

/// Shows which app opens each document type and walks the user through
/// making Doc Vault the default.
///
/// * Android: per-type status; "Set" opens the system "Open with" sheet
///   (pick Doc Vault, then "Always"), or the current default app's settings
///   when another app must be cleared first.
/// * iOS / macOS / Windows: the OS gives apps no say, so manual steps are
///   shown instead.
class DefaultAppsScreen extends ConsumerWidget {
  const DefaultAppsScreen({super.key});

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<SetDefaultOutcome> Function() action, {
    String? otherAppName,
  }) async {
    final outcome = await action();
    if (!context.mounted) return;
    final message = switch (outcome) {
      SetDefaultOutcome.chooserShown => AppStrings.defaultChooserShown,
      SetDefaultOutcome.otherAppSettingsOpened => otherAppName != null
          ? AppStrings.defaultOtherAppSettingsOpened(otherAppName)
          : AppStrings.defaultOtherAppSettingsOpenedGeneric,
      SetDefaultOutcome.applied => AppStrings.defaultApplied,
      SetDefaultOutcome.alreadyDefault => AppStrings.defaultAlreadySet,
      SetDefaultOutcome.manual => AppStrings.setAsDefaultManualInstructions,
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: Duration(
            seconds: outcome == SetDefaultOutcome.otherAppSettingsOpened ? 8 : 4,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncStatus = ref.watch(defaultAppsProvider);
    final status = asyncStatus.valueOrNull;
    final notifier = ref.read(defaultAppsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.defaultAppsTitle)),
      body: status == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: notifier.refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  _Hero(status: status),
                  const SizedBox(height: 16),
                  if (status.canDetect) ...[
                    if (!status.isAllDefault)
                      FilledButton.icon(
                        onPressed: () => _run(
                          context,
                          ref,
                          notifier.setDefaultForAll,
                          otherAppName: status.categories
                              .map((c) => c.otherAppName)
                              .whereType<String>()
                              .firstOrNull,
                        ),
                        icon: const Icon(Icons.done_all_rounded),
                        label: const Text(AppStrings.setAllAsDefaultAction),
                      ),
                    const SizedBox(height: 16),
                    for (final category in status.categories)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _CategoryStatusTile(
                          status: category,
                          onSet: () => _run(
                            context,
                            ref,
                            () => notifier.setDefaultFor(category.category),
                            otherAppName: category.otherAppName,
                          ),
                        ),
                      ),
                  ] else
                    _ManualSteps(
                      onOpenSettings: defaultTargetPlatform ==
                              TargetPlatform.android
                          ? () => ref
                              .read(defaultDocumentHandlerServiceProvider)
                              .openDefaultAppSettings()
                          : null,
                    ),
                ],
              ),
            ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.status});

  final DefaultAppsState status;

  String get _body {
    if (!status.canDetect) return AppStrings.defaultAppsManualBody;
    return defaultTargetPlatform == TargetPlatform.linux
        ? AppStrings.defaultAppsLinuxBody
        : AppStrings.defaultAppsAndroidBody;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = status.categories.length;
    final done = status.defaultCategoryCount;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: status.isAllDefault
                    ? scheme.tertiaryContainer
                    : scheme.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                status.isAllDefault
                    ? Icons.verified_rounded
                    : Icons.open_in_new_rounded,
                color: status.isAllDefault
                    ? scheme.onTertiaryContainer
                    : scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              status.isAllDefault
                  ? AppStrings.defaultAllSetLabel
                  : AppStrings.defaultAppsHeadline,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              _body,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            if (status.canDetect) ...[
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : done / total,
                  minHeight: 8,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppStrings.defaultProgressLabel(done, total),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryStatusTile extends StatelessWidget {
  const _CategoryStatusTile({required this.status, required this.onSet});

  final CategoryDefaultStatus status;
  final VoidCallback onSet;

  String get _subtitle {
    if (status.isDefault) return AppStrings.defaultStatusThisApp;
    if (status.isUnknown) return AppStrings.defaultStatusUnknown;
    if (status.hasOtherApp) {
      return AppStrings.defaultStatusOtherApp(
        status.otherAppName ?? 'another app',
      );
    }
    if (status.isPartial) {
      return AppStrings.defaultStatusPartial(status.defaultCount, status.total);
    }
    return AppStrings.defaultStatusNotSet;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final category = status.category;

    return Material(
      color: scheme.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        side: BorderSide(color: scheme.subtleBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Row(
          children: [
            TypeIconTile(icon: category.icon, color: category.accentColor),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(category.label, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    _subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: status.isDefault
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (status.isDefault)
              Icon(Icons.check_circle_rounded, color: scheme.primary)
            else
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(72, 40),
                ),
                onPressed: onSet,
                child: Text(
                  status.isPartial
                      ? AppStrings.continueAction
                      : AppStrings.setDefaultAction,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ManualSteps extends StatelessWidget {
  const _ManualSteps({this.onOpenSettings});

  final VoidCallback? onOpenSettings;

  List<String> get _steps => switch (defaultTargetPlatform) {
        TargetPlatform.iOS => AppStrings.manualStepsIos,
        TargetPlatform.macOS => AppStrings.manualStepsMac,
        TargetPlatform.windows => AppStrings.manualStepsWindows,
        _ => AppStrings.manualStepsGeneric,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final steps = _steps;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppStrings.manualStepsTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 14),
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer,
                      child: Text(
                        '${i + 1}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(steps[i], style: theme.textTheme.bodyMedium),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in DocumentCategory.documentTypes)
                  Chip(
                    avatar: Icon(category.icon,
                        size: 18, color: category.accentColor),
                    label: Text(category.label),
                  ),
              ],
            ),
            if (onOpenSettings != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onOpenSettings,
                icon: const Icon(Icons.settings_outlined),
                label: const Text(AppStrings.openSystemSettingsAction),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
