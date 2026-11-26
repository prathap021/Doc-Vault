import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/supported_formats.dart';
import '../providers/viewer_providers.dart';

class LegacyFormatView extends ConsumerWidget {
  const LegacyFormatView({
    super.key,
    required this.filePath,
    required this.format,
    this.unlockedNotice,
  });

  final String filePath;
  final DocumentFormat format;
  final String? unlockedNotice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ext = format.extension.toUpperCase();
    final openerArg = (filePath: filePath, format: format);
    final openerState = ref.watch(legacyOpenerProvider(openerArg));
    final opening = openerState.isLoading;
    final errorText = openerState.hasError ? openerState.error.toString() : null;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    format.icon,
                    size: 56,
                    color: format.accentColor,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    AppStrings.legacyFormatTitle(ext),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    unlockedNotice ?? AppStrings.legacyFormatDescription(ext),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      errorText,
                      style: TextStyle(color: theme.colorScheme.error),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: opening
                        ? null
                        : () => ref
                            .read(legacyOpenerProvider(openerArg).notifier)
                            .openExternally(),
                    icon: opening
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.open_in_new_rounded),
                    label: Text(
                      opening
                          ? AppStrings.openingLabel
                          : AppStrings.openInSystemAppLabel,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
