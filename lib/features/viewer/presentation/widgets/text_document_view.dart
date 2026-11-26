import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_strings.dart';
import '../providers/viewer_providers.dart';

class TextDocumentView extends ConsumerWidget {
  const TextDocumentView({super.key, required this.filePath});

  final String filePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final docAsync = ref.watch(textDocumentProvider(filePath));
    final viewerState = ref.watch(textViewerControllerProvider(filePath));
    final settings = viewerState.settings;

    return docAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(AppStrings.failedToReadText(error)),
        ),
      ),
      data: (doc) {
        final query = viewerState.searchQuery.trim().toLowerCase();
        final visibleIndices = <int>[];
        for (var i = 0; i < doc.lines.length; i++) {
          if (query.isEmpty || doc.lines[i].toLowerCase().contains(query)) {
            visibleIndices.add(i);
          }
        }

        return Column(
          children: [
            if (doc.truncated)
              MaterialBanner(
                content: const Text(AppStrings.largeFilePreviewBanner),
                actions: [
                  TextButton(
                    onPressed: () {},
                    child: Text(AppStrings.linesCountLabel(doc.lines.length)),
                  ),
                ],
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: AppStrings.filterLinesHint,
                        prefixIcon: const Icon(Icons.search_rounded),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onChanged: (value) => ref
                          .read(textViewerControllerProvider(filePath).notifier)
                          .setSearchQuery(value),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: AppStrings.toggleLineNumbersTooltip,
                    icon: Icon(
                      settings.showLineNumbers
                          ? Icons.format_list_numbered_rounded
                          : Icons.notes_rounded,
                    ),
                    onPressed: () => ref
                        .read(textViewerControllerProvider(filePath).notifier)
                        .toggleLineNumbers(),
                  ),
                  IconButton(
                    tooltip: AppStrings.toggleMonospaceTooltip,
                    icon: Icon(
                      settings.useMonospace
                          ? Icons.code_rounded
                          : Icons.text_fields_rounded,
                    ),
                    onPressed: () => ref
                        .read(textViewerControllerProvider(filePath).notifier)
                        .toggleMonospace(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SelectionArea(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  itemCount: visibleIndices.length,
                  itemBuilder: (context, index) {
                    final lineIdx = visibleIndices[index];
                    final lineText = doc.lines[lineIdx];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (settings.showLineNumbers)
                            SizedBox(
                              width: 48,
                              child: Text(
                                '${lineIdx + 1}',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: settings.fontSize - 2,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          Expanded(
                            child: Text(
                              lineText.isEmpty ? ' ' : lineText,
                              style: TextStyle(
                                fontFamily: settings.useMonospace
                                    ? 'monospace'
                                    : null,
                                fontSize: settings.fontSize,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
