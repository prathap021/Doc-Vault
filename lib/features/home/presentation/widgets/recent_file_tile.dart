import 'package:flutter/material.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/file_size_formatter.dart';
import '../../../../core/utils/relative_time_formatter.dart';
import '../../domain/document_item.dart';
import 'format_badge.dart';

enum _TileAction { togglePin, remove }

class RecentFileTile extends StatelessWidget {
  const RecentFileTile({
    super.key,
    required this.item,
    required this.onTap,
    required this.onTogglePin,
    required this.onRemove,
    this.now,
  });

  final DocumentItem item;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onRemove;

  /// Reference time for the "last opened" label; defaults to now.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subtitle = AppStrings.tileSubtitle(
      item.format.label,
      formatFileSize(item.sizeBytes),
      formatRelativeTime(item.lastOpened, now: now),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Material(
        color: scheme.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          side: BorderSide(color: scheme.subtleBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
            child: Row(
              children: [
                FormatBadge(format: item.format),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          if (item.isPinned) ...[
                            const SizedBox(width: 6),
                            Tooltip(
                              message: AppStrings.pinnedTooltip,
                              child: Icon(
                                Icons.push_pin_rounded,
                                size: 14,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (item.hasOfflineCopy) ...[
                            const SizedBox(width: 6),
                            Tooltip(
                              message: AppStrings.offlineAvailableTooltip,
                              child: Icon(
                                Icons.offline_pin_rounded,
                                size: 15,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<_TileAction>(
                  tooltip: AppStrings.moreActionsTooltip,
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                  onSelected: (action) => switch (action) {
                    _TileAction.togglePin => onTogglePin(),
                    _TileAction.remove => onRemove(),
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _TileAction.togglePin,
                      child: _MenuRow(
                        icon: item.isPinned
                            ? Icons.push_pin_outlined
                            : Icons.push_pin_rounded,
                        label: item.isPinned
                            ? AppStrings.unpinAction
                            : AppStrings.pinAction,
                      ),
                    ),
                    const PopupMenuItem(
                      value: _TileAction.remove,
                      child: _MenuRow(
                        icon: Icons.remove_circle_outline_rounded,
                        label: AppStrings.removeFromRecentsAction,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 12),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}
